# Ridgeway（越岭）/ secon 安全审计报告

日期：2026-12-16
范围：`Ridgeway`（越岭，Swift 应用）与随包 `secon`（Go 引擎，版本 `0.2.3-security`）
性质：针对代码与配置的定向安全审计，不是正式渗透测试或全量协议审计。

## 结论

未发现可直接导致“未授权远程执行”的高危问题；但审计发现并修复了几个正式使用前应处理的风险，
主要是首次连接自动信任证书、root 后台服务安装源可被用户目录篡改，以及恶意服务器可触发的
内存/崩溃 DoS。修复后仍存在需要流程或产品层面处理的风险：明文密码配置文件、root daemon 的
权限模型、ad-hoc 签名与未公证分发、第三方协议实现的完整可信度，以及服务器可通过 DHCP 推送任意
分流路由。

## 已修复问题

| 编号 | 严重度 | 问题 | 修复 |
|---|---|---|---|
| F-01 | 高 | 首次连接静默 TOFU：自动固定服务器证书并继续发送密码，首次连接可被中间人劫持。 | 首次连接改为弹出证书指纹确认页；只有用户点击“信任并连接”后才保存指纹并发起连接；读取证书失败直接中止；`SeconBackend.connect` 强制要求已有证书指纹。 |
| F-02 | 高 | root LaunchDaemon 安装源/临时文件位于用户可写目录，存在同用户进程篡改后借管理员授权安装为 root 的风险。 | 安装源只取 app bundle 内二进制（或显式开发环境变量）；不再从 PATH/`/Applications` 自动发现；取消用户目录下的临时 plist，改为在管理员脚本内用 base64 直接写入 `/Library/LaunchDaemons`；安装文件 root:wheel、目录 0700。 |
| F-03 | 中 | secon 解析服务器 Welcome 的 `timeout` 时允许极小值（如 1ms），会触发 `rand.Int64N(0)` panic，恶意服务器可令 root daemon 崩溃。 | `parseWelcome` 把超时限制在 5 秒到 24 小时；`keepAliveLoop` 再做防御性下限。 |
| F-04 | 中 | 握手阶段 PACK/HTTP 响应允许最大 512MB，单元素数据 384MB，恶意服务器可造成内存耗尽。 | 握手响应限制 8MB，单元素限制 8MB。 |
| F-05 | 中 | `config.Save` 使用固定 `config.toml.tmp` 临时文件名，用户目录中的同名符号链接可被 root daemon 跟随写入，造成任意 root 文件覆盖/破坏。 | 改用 `os.CreateTemp`（随机、O_EXCL、0600）写入并 fsync 后 rename；保留已有文件所有者，避免 root 写入后用户无法更新。 |
| F-06 | 低 | 配置文件不校验 `cert_sha256` 格式。 | 非空 pin 必须是 64 位十六进制。 |
| F-07 | 低 | daemon API HTTP server 未设置 header/idle 超时。 | 增加 `ReadHeaderTimeout`、`IdleTimeout`、`MaxHeaderBytes`。 |
| F-08 | 低 | 导入配置文件无大小限制，可能造成内存压力。 | 导入上限 10MB。 |
| F-09 | 低 | 应用数据目录对同机其他用户可遍历，keychain 可随备份/跨设备恢复。 | secon 用户数据目录改为 0700；keychain 改为 `AfterFirstUnlockThisDeviceOnly`。 |

## 残余风险与正式环境建议

1. **明文密码配置（中）**：`config.toml` 需要被 root daemon 读取，因此仍包含 VPN 明文密码（0600，目录 0700）。
   建议开启 FileVault，限制 Time Machine/云备份范围，避免把 `~/Library/Application Support/SoftEtherMac` 纳入共享备份；
   长期建议改造为 daemon 通过受控 IPC 按需接收凭据而不是持久化明文。
2. **root daemon 权限模型（中）**：`secon daemon` 以 root 运行以操作 `utun`/路由；虽然 socket 位于 0700 目录，
   但应用同用户进程仍可控制服务。正式发布建议评估最小权限 helper、专用服务用户/组，或使用 Apple 推荐的
   privileged helper 模型，并减少 API 能力。
3. **DHCP 推送路由（中，默认行为）**：服务器可通过 option 121/249/33 推送任意非默认 IPv4 网段，
   这会使这些网段的流量经过该 VPN。请只连接可信服务器并核对证书指纹；后续可增加“仅允许指定网段”的策略或推送确认。
4. **签名与分发（高流程风险）**：当前 app 为 ad-hoc 签名、未公证。正式环境必须使用 Developer ID 签名、
   启用 Hardened Runtime、公证并通过签名更新渠道分发；否则应用包完整性无法作为信任依据。
5. **第三方实现可信度（残余）**：secon 是独立实现的 SoftEther 兼容客户端，本次审计覆盖了传输、握手、
   PACK 边界、配置/API、路由和 daemon 服务安装，但未做完整密码学审查、长期 fuzzing 或外部审计。
   源码来自镜像仓库，生产发布前应从官方仓库核对 commit 并保留校验和。
6. **`insecure_skip_verify`**：secon 配置仍支持该开关；SoftEtherMac 不生成它，但手工编辑配置可开启。
   不建议在正式环境启用。
7. **SOCKS 模式监听配置（配置相关）**：如手工配置 `socks.listen` 为非回环地址且不设账号密码，会暴露代理。
   SoftEtherMac 只使用 NIC 模式，不使用该功能。

## 验证

- Go：`go test ./internal/...` 全部通过。
- Swift：39 个测试通过。
- 产物：`SoftEtherMac/dist/Ridgeway.app`，内置 `secon 0.2.4-vpnimport`（含本次安全修复）。
- secon 源码补丁：`SoftEtherMac/docs/secon-patches.patch`。
