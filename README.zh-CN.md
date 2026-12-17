# Ridgeway（越岭）

**Ridgeway — SoftEther VPN Client for macOS**  
*Beyond Boundaries. 越山海，连万物。*

[English](README.md)

Ridgeway（中文名 **越岭**）是一个原生 macOS SoftEther VPN 协议客户端，使用 SwiftUI
编写，基于 [SoftEtherVPN](https://github.com/SoftEtherVPN/SoftEtherVPN) 开源协议和
客户端组件。

它把 SoftEther VPN Client 的连接管理、账户配置、密码修改、流量统计和配置迁移整合到
一个 macOS 原生应用中。

![Ridgeway 主界面](SoftEtherMac/docs/images/zh-Hans/main.png)

## 功能

- **连接配置**：服务器、端口、虚拟 Hub、用户名、密码、认证方式、虚拟网卡。
- **内置 Apple Silicon 引擎**：用户态 `utun` 引擎（`secon`），包含用户态 L2/DHCP；
  同时打包官方 arm64 `vpncmd`/`vpnclient` 作为兼容后端。
- **默认分流**：只安装服务器通过 DHCP 推送的路由（RFC 3442 option 121/249 以及
  option 33），保留原有默认路由、DNS 和其他 VPN 客户端使用的路由；可在连接配置中
  开启全局路由 / VPN DNS。
- **流量统计**：顶部卡片实时显示上传 / 下载速率；详情页显示每个连接的累计上传 /
  下载总量，并保存最近 100 次会话记录到 `traffic.json`。
- **修改服务器密码**：直接实现 SoftEther `ChangePassword` RPC，无需管理后台、后端
  服务或服务器管理员权限。
- **服务器证书固定**：首次连接显示 SHA-256 指纹确认（TOFU）；发送密码前再次校验
  指纹。
- **导入 / 导出**：`.seclient` JSON 配置，支持明文或口令加密（PBKDF2-HMAC-SHA256
  + AES-256-GCM）；支持导入 Windows SoftEther VPN Client 导出的 `.vpn` 文本配置，
  包括哈希密码和证书指纹。
- **macOS 原生体验**：SwiftUI 三栏布局、Keychain 集成、菜单栏快捷连接 / 断开、
  浅色 / 深色 / 跟随系统外观、简体中文 / 繁體中文 / English / 日本語。
- **关闭到菜单栏**：关闭主窗口后可隐藏 Dock 图标并继续在菜单栏运行（可在设置中
  关闭）。
- **日志脱敏**：操作日志不记录密码、密钥或完整证书内容。

## 截图

截图均使用虚构的演示数据，可在仓库根目录通过 `cd SoftEtherMac && make screenshots`
重新生成。

| 编辑连接 | 修改密码 |
|---|---|
| ![编辑连接](SoftEtherMac/docs/images/zh-Hans/editor.png) | ![修改密码](SoftEtherMac/docs/images/zh-Hans/password.png) |

| 导出配置 | 首次启动 |
|---|---|
| ![导出配置](SoftEtherMac/docs/images/zh-Hans/export.png) | ![首次启动](SoftEtherMac/docs/images/zh-Hans/welcome.png) |

## 环境要求

- macOS 14 或更高版本
- Swift 6.0+ 与 macOS SDK
- Xcode 或 Command Line Tools
- Apple Silicon（内置用户态连接引擎为 arm64）

## 构建

```bash
cd SoftEtherMac
make build          # 或 ./scripts/build-app.sh
open "dist/Ridgeway.app"
```

产物：`SoftEtherMac/dist/Ridgeway.app`。

应用包已包含全部运行所需组件，无需另外下载或安装 SoftEther：

```text
Ridgeway.app/Contents/Resources/backend/
├── secon                         # Apple Silicon arm64 用户态 SoftEther 兼容引擎
├── secon-LICENSE.txt
├── secon-NOTICE.txt
└── softether/
    ├── vpncmd                    # 官方 SoftEther 5.02，原生 arm64
    ├── vpnclient                 # 官方 SoftEther 5.02，原生 arm64
    ├── libcedar.dylib
    ├── libmayaqua.dylib
    └── hamcore.se2
```

`secon` 是 Apache-2.0 的用户态 SoftEther 兼容实现，使用 macOS `utun` 和用户态
L2/DHCP 模拟，不依赖旧版 TAP kext。`vpncmd`/`vpnclient` 由
[SoftEtherVPN](https://github.com/SoftEtherVPN/SoftEtherVPN) 5.02 源码以 arm64
原生编译并随应用打包。

### 只有 Command Line Tools 时

完整 Xcode 自带 SwiftUI 属性包装器宏插件（`SwiftUIMacros`）。本机如果只安装了
Command Line Tools，`scripts/build-app.sh` 会自动使用 `MacOSX26.5.sdk` 构建
（该 SDK 中的 `@State` 仍以普通 property wrapper 提供），因此无需 Xcode 也可以
构建。使用完整 Xcode 时，脚本会自动使用默认 SDK。

## 格式化与 Lint

Swift 代码风格定义在 `SoftEtherMac/.swift-format`（4 空格缩进、120 列宽）。在
`SoftEtherMac` 目录运行：

```bash
make format         # xcrun swift-format format --configuration .swift-format -i ...
make lint           # xcrun swift-format lint --configuration .swift-format ...
```

## 测试

```bash
cd SoftEtherMac
make test
```

当前测试共 47 个用例，分布在 13 个 Swift Testing 测试套件中，覆盖：

- SHA-0 / HashedPassword / SecurePassword / NTLM 哈希的已知向量；
- SoftEther PACK 编码、解码及截断输入；
- CSV 与连接状态解析；
- 配置导入导出（明文、加密、错误口令）；
- `vpncmd` 命令生成与安全引用；
- 进程执行、超时和退出码处理；
- 使用模拟 `vpncmd` 的完整连接流程；
- `secon` 状态解析、TOML 配置生成与转义；
- 使用自签名 TLS 模拟服务器验证密码修改 RPC 的握手、证书固定和错误码；
- 流量累计与会话历史持久化；
- Windows `.vpn` 文本配置导入（哈希密码、证书指纹、转义）。

`Tests/MockSoftEtherServer.py` 用于验证 TLS 密码修改协议。

## 使用

### 1. 新建连接

点击侧边栏 `+` 或按 `⌘N`，填写：

- **连接名称**（仅本地显示）
- **服务器地址 / 端口**（默认 443）
- **虚拟 Hub**（默认 `VPN`）
- **用户名 / 密码**
- **虚拟网卡名称**（默认 `VPN`，由 SoftEther Client 后端创建）

密码默认保存到 **macOS 钥匙串**，不会写入 `profiles.json`。

### 2. 连接

应用默认使用 **内置 arm64 用户态引擎**：

- 通过 `utun` 创建系统隧道，无需 TAP 驱动或第三方内核扩展；
- 在用户态实现 L2 帧模拟、DHCP、IPv4 路由和 DNS 配置；
- 默认按分流模式工作：仅安装服务器通过 DHCP 推送的静态路由（RFC 3442），
  保留原有默认路由、DNS 以及其他 VPN 客户端使用的路由；
- 若部分 SoftEther Hub 的 DHCP 不返回 Router 选项（option 3），自动使用 DHCP
  Server Identifier 或子网首个可用地址作为网关；
- 首次连接会请求一次 macOS 管理员授权，安装负责 `utun` 和路由配置的 launchd
  后台服务；
- 之后连接、重启应用或重启电脑都复用同一后台服务，无需再次输入管理员密码；
- 断开时自动清理已安装的路由。

连接时应用会自动：

1. 读取服务器证书并固定 SHA-256 指纹（首次连接 TOFU，需用户确认）；
2. 将连接配置和密码写入权限为 `0600` 的私有配置；
3. 首次连接请求一次管理员授权安装 launchd 后台服务；
4. 建立 SoftEther 会话、`utun` 接口、DHCP 地址、路由（默认分流）和 DNS；
5. 轮询状态并显示地址、网关、DNS、流量和连接时长。

如需使用旧版后端，可设置 `SOFTETHERMAC_ENGINE=vpncmd` 启动应用，或在
**设置 → 连接引擎** 中切换：

- **内置 arm64（推荐）**：`secon` 用户态引擎，适用于 Apple Silicon + 现代 macOS。
- **官方 vpncmd（旧版 macOS）**：使用随包提供的原生 arm64 `vpncmd`/`vpnclient`；
  仍需要 TAP 驱动。

> **兼容性说明**：`vpncmd`/`vpnclient` 已随应用提供原生 arm64 版本，但官方
> `vpnclient` 仍依赖 TAP kext，在较新 macOS 上创建虚拟网卡会失败。因此现代 macOS
> 默认使用内置用户态引擎，而不是官方 `vpnclient`。修改密码不依赖任何后端。

### 如果“启动连接服务”超时

首次连接需要允许 macOS 管理员授权。授权被取消时不会启动，应用会显示日志位置：

```text
~/Library/Application Support/SoftEtherMac/secon/daemon.log
```

如果系统授权窗口没有出现，可以在终端手动启动一次（请替换为实际应用路径）：

```bash
sudo "/Applications/Ridgeway.app/Contents/Resources/backend/secon" daemon \
  --config "$HOME/Library/Application Support/SoftEtherMac/secon/config.toml" \
  --socket "$HOME/Library/Application Support/SoftEtherMac/secon/secon.sock"
```

应用检测到 socket 后会自动复用该服务。

### 3. 修改服务器密码

在连接详情页点击 **修改服务器密码…**：

1. 输入旧密码和新密码；
2. 首次连接会显示服务器证书 SHA-256 指纹，核对后确认；
3. 应用直接使用 SoftEther 协议提交密码修改请求；
4. 成功后同步 Keychain 和内置连接引擎中的本地密码。

该流程对应 SoftEther 源码 `src/Cedar/Protocol.c` 中的 `ChangePassword`，不经过
SoftEther 管理后台，也不需要服务器管理员权限（除非服务器策略
`deny_change_user_password` 或用户策略禁止修改）。

### 4. 导入 / 导出

`.seclient` 导出格式：

- **不含密码**：明文 JSON，适合共享连接参数；导入后首次连接时询问密码。
- **包含密码**：使用口令加密（PBKDF2-HMAC-SHA256 210,000 次 + AES-256-GCM），
  口令至少 8 个字符；没有口令无法恢复密码。

文件扩展名为 `.seclient`，本质是带版本信息的 JSON：

```json
{
  "format": "com.softether.mac.client.profiles",
  "version": 1,
  "containsPasswords": false,
  "profiles": [
    { "profile": { "name": "Office", "host": "vpn.example.com", "...": "..." } }
  ]
}
```

加密文件包含 `kdf`、`iterations`、`salt`、`cipher` 和 `payload` 字段。

也支持导入 Windows SoftEther VPN Client Manager 导出的 `.vpn` 连接配置文件：

- 服务器地址、端口、虚拟 Hub、用户名、虚拟网卡名称；
- `.vpn` 中保存的服务器证书指纹（自动固定）；
- 哈希密码凭据（可在不还原明文密码的情况下直接连接）；
- `StartupAccount` 映射为“启动时自动连接”；
- Windows 专属的代理设置、证书认证 / 智能卡认证、多连接 / QoS 等选项暂不支持；
  导入时会在日志中提示代理设置被忽略。

流量历史保存在应用数据目录中与 `profiles.json` 同级的 `traffic.json`（权限
`0600`），记录每个连接的累计上传 / 下载字节数、连接次数和最近 100 次会话。

## 项目结构

```text
.
├── LICENSE
├── NOTICE
├── README.md                    # English（默认）
├── README.zh-CN.md              # 简体中文
└── SoftEtherMac/
    ├── Sources/SoftEtherCore/   # 平台无关核心：模型、Keychain、vpncmd、协议、导入导出
    ├── Sources/SoftEtherMac/    # SwiftUI macOS 应用
    ├── Resources/backend/       # 内置 arm64 secon 引擎 + 官方 vpncmd/vpnclient
    ├── Tests/                   # Swift Testing + Python 模拟服务器
    ├── scripts/                 # 构建、测试、图标和 Demo 脚本
    ├── docs/                    # 架构、安全审计、截图、secon 补丁
    ├── Package.swift
    ├── Makefile
    └── .swift-format
```

`upstream-softether/` 是本地只读参考源码，不随 Git 仓库提交。

更多实现细节见 [架构说明](SoftEtherMac/docs/ARCHITECTURE.md) 和
[安全审计报告](SoftEtherMac/docs/SECURITY_AUDIT.md)。

## 安全设计

- 登录密码只写入 macOS 钥匙串以及导出时的加密容器。
- 后台服务使用的引擎配置在连接所需字段中包含明文密码，文件权限 `0600`、目录为私有
  Application Support 目录；不会写入日志。
- 调用 `vpncmd` 时密码通过临时 `0600` 的 `/IN` 脚本传递，不出现在进程参数中；
  使用后立即删除。
- 首次连接弹出服务器证书 SHA-256 指纹确认页，未确认前不发送密码；指纹不一致会中止并
  提示可能的中间人攻击。
- `probeCertificate` 仅用于信任引导；真正发送密码前会再次比较指纹。
- 安全审计与残余风险见 [安全审计报告](SoftEtherMac/docs/SECURITY_AUDIT.md)。
- 操作日志不记录密码、密钥或完整证书内容。
- 导出密码必须设置口令；加密使用随机 salt + AES-GCM 认证加密。

## 已知限制

- 首次连接需要一次管理员授权安装 launchd 后台服务；授权被取消时无法建立隧道，可再次
  连接重试。
- 应用更新内置连接引擎版本后，下一次连接会请求一次管理员授权替换后台服务二进制。
- 内置引擎目前只实现 IPv4 和 DHCP；固定 IP、手动自定义路由和 IPv6 尚未开放到界面
  （分流规则来自服务器 DHCP 推送，全局模式需在编辑连接中手动开启）。
- 官方 `vpnclient` 兼容后端仍依赖 TAP kext，仅适合旧版 macOS；现代 macOS 使用内置
  引擎。
- 当前版本管理本机连接；远程 SoftEther VPN Client 服务尚未提供密码输入。
- 仅支持密码 / 匿名认证。
- 连接和修改密码时均固定服务器证书 SHA-256 指纹（首次 TOFU）。
- 应用为 ad-hoc 签名；分发到其他 Mac 时需要自行签名 / 公证。

## 许可

Ridgeway 采用 **Apache License 2.0**。这与 SoftEther VPN 上游项目以及内置
`secon` 引擎使用的许可证一致。随包的 `vpncmd`/`vpnclient` 来自 SoftEther VPN 5.02
（Apache-2.0），密码修改协议实现参考了 SoftEther VPN 的 Apache-2.0 源码。

详见 [LICENSE](LICENSE)、[NOTICE](NOTICE) 以及
[secon NOTICE](SoftEtherMac/Resources/backend/secon-NOTICE.txt)。

Ridgeway 与 SoftEther VPN Project、SoftEther Corporation 或 University of Tsukuba
不存在关联、认可或赞助关系。
