# Ridgeway（越岭）架构说明

Ridgeway（项目代号 Ridgeway，中文名越岭）分为两层：

1. **SoftEtherCore**：不依赖 SwiftUI，可在测试中独立运行。
2. **SoftEtherMac**：SwiftUI 界面、AppKit 集成和状态管理。

## 核心模块

| 文件 | 职责 |
|---|---|
| `VPNProfile.swift` | 连接数据模型、校验、账户名生成、兼容旧版本解码 |
| `ConnectionStatus.swift` | 连接状态、状态机、后端可用性 |
| `ProfileStore.swift` | Application Support 下的 JSON 存储（0600） |
| `KeychainStore.swift` | 登录密码的 Keychain 读写 |
| `CSV.swift` | `vpncmd /CSV` 输出解析 |
| `VPNStatusParser.swift` | 连接状态表解析、流量单位转换 |
| `ProcessRunner.swift` | 异步执行子进程、超时、stdout/stderr 收集 |
| `VPNCmdCommandBuilder.swift` | 生成并安全引用 `vpncmd` 命令 |
| `SoftEtherBackend.swift` | 账户 / 网卡 / 连接 / 状态的后端封装 |
| `Pack.swift` | SoftEther PACK 二进制格式 |
| `SoftEtherCrypto.swift` | SHA-0、HashedPassword、SecurePassword、NTLM |
| `SoftEtherPasswordService.swift` | 原生密码修改 RPC（TLS + HTTP + PACK） |
| `ProfileTransfer.swift` | 导入导出、PBKDF2、AES-256-GCM |
| `TrafficStatistics.swift` | 每配置累计上传 / 下载总量、会话记录与 `traffic.json` 持久化 |
| `VPNConfigImporter.swift` | 解析 Windows SoftEther VPN Client `.vpn` 文本配置（Cfg 格式、`$XX` 转义、哈希密码、证书指纹） |

## 连接后端

现代 macOS（无 TAP kext）默认使用随应用打包的 **secon** 用户态引擎：

```text
Ridgeway.app/Contents/Resources/backend/secon
  → secon daemon --config <private>/config.toml --socket <private>/secon.sock
  → utun + userspace L2/DHCP
```

`secon` 是 arm64 原生二进制，使用 `utun`、用户态以太网模拟、DHCP 客户端和
路由/DNS 配置，因此不需要 TAP 内核扩展。首次连接通过 `osascript` 请求一次管理员
授权，把引擎安装到 `/Library/Application Support/SoftEtherMac/secon` 并注册
LaunchDaemon `com.softethermac.secon`（`RunAtLoad` + `KeepAlive`）；之后连接、重启
应用或系统都复用该服务，无需再次输入密码。应用更新引擎版本后，下一次连接会请求
一次管理员授权替换后台二进制。App 通过 `secon` CLI 和 `SECON_SOCKET` 访问守护
进程的 Unix socket HTTP/JSON API。

路由默认采用分流模式：App 生成的配置中 `default_gateway = false`、`dns = false`，
secon 会请求并解析 DHCP option 121/249（以及 option 33）中的静态路由，仅把这些
路由安装到 utun。若路由表中已存在指向其他接口的同目标路由（例如其他 VPN 客户端），
直接保留而不修改或删除。编辑连接中的“全局模式”和“使用 VPN DNS”才会启用默认
路由接管与 VPN DNS。

官方 SoftEther 兼容后端仍保留。应用包同时包含由 SoftEtherVPN 5.02 源码原生编译的
`vpncmd`、`vpnclient`、`libcedar.dylib`、`libmayaqua.dylib` 和 `hamcore.se2`。
在旧版 macOS 上可通过环境变量 `SOFTETHERMAC_ENGINE=vpncmd` 切回官方后端：

```text
vpncmd /client localhost /CSV /CMD AccountList
vpncmd /client localhost /IN:/tmp/.../commands.txt
vpncmd /client localhost /CSV /CMD AccountStatusGet "MacClient-xxxxxxxx"
```

`/IN` 脚本示例：

```text
AccountSet "MacClient-xxxxxxxx" /SERVER:"vpn.example.com:443" /HUB:"VPN"
AccountUsernameSet "MacClient-xxxxxxxx" /USERNAME:"alice"
AccountNicSet "MacClient-xxxxxxxx" /NICNAME:"VPN"
AccountPasswordSet "MacClient-xxxxxxxx" /PASSWORD:"..." /TYPE:standard
AccountConnect "MacClient-xxxxxxxx"
exit
```

为什么使用临时脚本而不是 `/PASSWORD:` 命令行参数？

- 进程列表可能被其他本机用户读取；密码不应出现在 `argv` 中。
- 临时目录权限 0700，文件权限 0600，命令结束后删除。
- 命令输出不写入日志，避免回显密码。

应用使用固定的 `MacClient-<uuid前8位>` 账户名，避免覆盖用户手工创建的账户。

## 原生密码修改 RPC

SoftEther 的密码修改流程来自官方源码：

- `src/Cedar/Protocol.c`：`ChangePassword` / `ChangePasswordAccept`
- `src/Cedar/Sam.c`：`SecurePassword`
- `src/Cedar/Account.c`：`HashPassword`
- `src/Mayaqua/Pack.c`：PACK 格式
- `src/Mayaqua/HTTP.c`：HTTP 封装

### 握手

```text
TCP + TLS（固定或 TOFU 服务器证书）
  |
  +--> POST /vpnsvc/connect.cgi
  |    Content-Type: application/octet-stream
  |    Body: VPNCONNECT
  |
  <--+ HTTP 200 + PACK { hello, version, build, random[20] }
  |
  +--> POST /vpnsvc/vpn.cgi
       PACK {
         client_str, client_ver, client_build,
         method = "password",
         hubname, username,
         secure_old_password[20],
         new_password[20],
         new_password_ntlm[16],
         pencore = random padding
       }
  |
  <--+ HTTP 200 + PACK { error }
```

### 密码计算

```text
hashed_old = SHA0(old_password_utf8 || uppercase_ascii(username_utf8))
secure_old = SHA0(hashed_old || server_random)
hashed_new = SHA0(new_password_utf8 || uppercase_ascii(username_utf8))
ntlm_new   = MD4(每个密码字节放入 UTF-16LE 低字节)
```

注意 SoftEther 使用的是 **SHA-0**（没有对消息扩展做循环左移），不是 SHA-1；
`SoftEtherCrypto` 中的实现与上游 `Internal_Sha0` 一致。

### PACK 格式

所有整数为 32 位大端：

```text
uint32 elementCount
for each element:
  string name       // uint32 len+1，后接 len 字节，无 NUL
  uint32 type       // 0=int, 1=data, 2=str, 3=utf8 unistr, 4=int64
  uint32 valueCount
  value...
```

`data` 为 `uint32 size + bytes`；`str` 为 `uint32 len + bytes`；
`unistr` 为 `uint32 lenWithNUL + UTF-8 bytes + NUL`。

### 错误码

| 错误码 | 含义 |
|---|---|
| 69 | 旧密码错误或用户不存在 |
| 52 / 12 | 策略禁止修改 / 权限不足 |
| 8 | 虚拟 Hub 不存在 |
| 68 | 用户不是密码认证 |

## 证书信任

修改密码前必须完成证书固定：

1. TLS 连接后读取服务器证书链的叶子证书；
2. 计算 DER 编码的 SHA-256；
3. 与 `VPNProfile.serverCertificateSHA256` 比对；
4. 未固定时，客户端在发送密码前中止并返回指纹，由界面让用户核对；
5. 指纹不一致时永不发送密码。

第一版仅支持单指纹固定，不做系统 CA 链验证。这与 SoftEther 客户端“注册服务器
个别证书”的模型一致。

内置 secon 引擎使用同一 SHA-256 指纹作为 `cert_sha256` 配置；连接前若配置尚未
固定证书，应用会先读取服务器证书并写入指纹，再建立会话。

## 导入导出格式

明文：

```json
{
  "format": "com.softether.mac.client.profiles",
  "version": 1,
  "exportedAt": "2026-12-14T...",
  "containsPasswords": false,
  "profiles": [{ "profile": { ... }, "password": null }]
}
```

加密：

```json
{
  "format": "com.softether.mac.client.profiles",
  "version": 1,
  "encrypted": true,
  "kdf": "PBKDF2-HMAC-SHA256",
  "iterations": 210000,
  "salt": "base64",
  "cipher": "AES-256-GCM",
  "payload": "base64(nonce + ciphertext + tag)"
}
```

导入时先读取 `encrypted` 头部；如果加密则要求口令并在内存中解密，随后合并配置。

## 线程与状态

- `AppModel` 标记为 `@MainActor`，所有 UI 状态只在该 actor 修改。
- `SoftEtherBackend` 是 actor；子进程调用在后台执行。
- `SeconBackend` 是 actor；负责生成 0600 的私有 TOML、启动 root 守护进程并通过
  `secon status/connect/disconnect` 控制连接。
- 连接任务保存在 `connectTasks`，断开时取消；任务取消后会清理后端账户连接。
- 每 2 秒轮询活动连接状态；仅在有连接时访问 `vpncmd`。
- 每次状态轮询把后端会话计数器的增量累加到 `TrafficTracker`，持久化到
  `traffic.json`（0600）；计数器回退或断开时归档一次会话记录。
- `TrafficRateMeter` 用相邻两次轮询的计数器差值除以时间间隔得到实时上传 / 下载
  速率，顶部连接卡片显示速率，累计总量仍显示在流量统计卡片。

## 测试策略

- 纯逻辑：哈希、PACK、CSV、状态解析、命令构造、导入导出。
- 进程：临时 shell 脚本验证 stdout/stderr、退出码、超时。
- 后端：临时伪造 `vpncmd`，记录参数与 `/IN` 脚本，验证密码不进入 argv。
- 协议：Python TLS 模拟服务器验证 connect.cgi、hello、密码 PACK、证书固定与错误码。
