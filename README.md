# Ridgeway

**Ridgeway — SoftEther VPN Client for macOS**  
*Beyond Boundaries. 越山海，连万物。*

[简体中文](README.zh-CN.md)

Ridgeway (Chinese name: **越岭**) is a native macOS client for the SoftEther VPN
protocol, written in SwiftUI and built on the
[SoftEtherVPN](https://github.com/SoftEtherVPN/SoftEtherVPN) open-source protocol
and client components.

It brings SoftEther VPN Client connection management, profile handling, password
changes, traffic accounting and profile migration into a native macOS app.

![Ridgeway main window](SoftEtherMac/docs/images/en/main.png)

## Features

- **Connection profiles**: server, port, virtual Hub, username, password,
  authentication method and virtual network adapter.
- **Built-in Apple Silicon engine**: userspace `utun` engine (`secon`) with
  userspace L2/DHCP, plus official arm64 `vpncmd`/`vpnclient` as a legacy
  compatible backend.
- **Split routing by default**: installs only the routes pushed by the server via
  DHCP (RFC 3442 options 121/249 and option 33), keeping the existing default
  route, DNS settings and other VPN clients untouched. Global routing and VPN DNS
  can be enabled per profile.
- **Traffic accounting**: live upload/download rates, cumulative upload/download
  totals per profile and a 100-session history persisted in `traffic.json`.
- **Server password change**: native SoftEther `ChangePassword` RPC, without the
  administrator console, the backend service or administrator privileges.
- **Certificate pinning**: SHA-256 fingerprint confirmation on first connection
  (TOFU) and verification before passwords are sent.
- **Import / export**: `.seclient` JSON files, plain or passphrase-encrypted
  (PBKDF2-HMAC-SHA256 + AES-256-GCM), plus Windows SoftEther VPN Client `.vpn`
  text profiles including hashed passwords and fingerprint import.
- **Native macOS experience**: SwiftUI three-column layout, Keychain integration,
  menu bar quick connect/disconnect, light / dark / system appearance,
  简体中文 / 繁體中文 / English / 日本語.
- **Close to menu bar**: closing the main window can hide the Dock icon while the
  app stays available from the menu bar (configurable in Settings).
- **Redacted logging**: operation logs never include passwords, keys or complete
  certificates.

## Screenshots

All screenshots use fictional demo data and can be regenerated from the
repository root with `cd SoftEtherMac && make screenshots`.

| Edit profile | Change password |
|---|---|
| ![Edit profile](SoftEtherMac/docs/images/en/editor.png) | ![Change password](SoftEtherMac/docs/images/en/password.png) |

| Export profiles | First launch |
|---|---|
| ![Export profiles](SoftEtherMac/docs/images/en/export.png) | ![Welcome](SoftEtherMac/docs/images/en/welcome.png) |

## Requirements

- macOS 14 or later
- Swift 6.0+ and the macOS SDK
- Xcode or Command Line Tools
- Apple Silicon for the bundled userspace connection engine

## Build

```bash
cd SoftEtherMac
make build          # or ./scripts/build-app.sh
open "dist/Ridgeway.app"
```

Output: `SoftEtherMac/dist/Ridgeway.app`.

The app bundle contains everything needed at runtime; no separate SoftEther
installation or download is required:

```text
Ridgeway.app/Contents/Resources/backend/
├── secon                         # Apple Silicon arm64 userspace SoftEther-compatible engine
├── secon-LICENSE.txt
├── secon-NOTICE.txt
└── softether/
    ├── vpncmd                    # Official SoftEther 5.02, native arm64
    ├── vpnclient                 # Official SoftEther 5.02, native arm64
    ├── libcedar.dylib
    ├── libmayaqua.dylib
    └── hamcore.se2
```

`secon` is a userspace SoftEther-compatible implementation using macOS `utun`
and userspace L2/DHCP emulation instead of the legacy TAP kext. The bundled
`vpncmd`/`vpnclient` are built from the SoftEther VPN 5.02 source tree for arm64.

### Building with Command Line Tools only

Full Xcode includes the `SwiftUIMacros` SwiftUI property-wrapper macro plugin. If
only Command Line Tools are installed, `scripts/build-app.sh` automatically uses
`MacOSX26.5.sdk` (where `@State` is available as a regular property wrapper), so
Xcode is not required. When full Xcode is available, the default SDK is used.

## Formatting and linting

The Swift style is defined in `SoftEtherMac/.swift-format` (4-space
indentation, 120-column line length). Run formatting and linting from
`SoftEtherMac`:

```bash
make format         # xcrun swift-format format --configuration .swift-format -i ...
make lint           # xcrun swift-format lint --configuration .swift-format ...
```

## Tests

```bash
cd SoftEtherMac
make test
```

The suite currently covers 47 tests across 13 Swift Testing suites, including:

- known vectors for SHA-0 / HashedPassword / SecurePassword / NTLM hashes;
- SoftEther PACK encoding/decoding and truncated inputs;
- CSV and connection-status parsing;
- profile import/export (plain, encrypted and wrong passphrase);
- safe `vpncmd` command construction and shell quoting;
- process execution, timeout and exit-code handling;
- a complete connection flow using a mock `vpncmd`;
- `secon` status parsing, TOML configuration generation and escaping;
- password-change RPC handshake, certificate pinning and error mapping against a
  self-signed TLS mock server;
- traffic totals and session history persistence;
- `.vpn` text profile import (hashed passwords, fingerprints, escaping).

`Tests/MockSoftEtherServer.py` is used to exercise the TLS password-change
protocol.

## Usage

### 1. Create a connection

Click `+` in the sidebar or press `⌘N`, then fill in:

- **Connection name** (local display only)
- **Server address / port** (default 443)
- **Virtual Hub** (default `VPN`)
- **Username / password**
- **Virtual network adapter name** (default `VPN`, created by the SoftEther
  Client backend)

Passwords are stored in the **macOS Keychain** by default and are not written to
`profiles.json`.

### 2. Connect

The app uses the built-in arm64 userspace engine by default:

- creates a system tunnel through `utun` without a TAP driver or third-party
  kernel extension;
- implements L2 frame emulation, DHCP, IPv4 routing and DNS configuration in
  userspace;
- operates in split-tunnel mode by default: only static routes pushed by the
  server through DHCP (RFC 3442) are installed, preserving the default route, DNS
  and other VPN clients' routes;
- falls back to the DHCP Server Identifier or the first usable subnet address as
  the gateway when a SoftEther Hub does not return DHCP option 3;
- asks for macOS administrator authorization once on first connection to install
  the launchd background service that manages `utun` and routes;
- reuses the same background service across later connections, app restarts and
  reboots, without asking for the administrator password again;
- removes installed routes when disconnecting.

The app automatically:

1. reads the server certificate and pins its SHA-256 fingerprint (TOFU with
   explicit confirmation on first connection);
2. writes the connection configuration and password to a private file with mode
   `0600`;
3. requests administrator authorization once to install the launchd service;
4. establishes the SoftEther session, `utun` interface, DHCP address, routes
   (split tunnel by default) and DNS;
5. polls status and displays the address, gateway, DNS, traffic and connection
   duration.

To use the legacy backend, launch the app with `SOFTETHERMAC_ENGINE=vpncmd`, or
switch in **Settings → Connection engine**:

- **Built-in arm64 (recommended)**: `secon` userspace engine for Apple Silicon
  and modern macOS.
- **Official vpncmd (legacy macOS)**: bundled native arm64
  `vpncmd`/`vpnclient`; still requires a TAP driver.

> **Compatibility note**: `vpncmd`/`vpnclient` are bundled as native arm64
> binaries, but the official `vpnclient` still depends on the TAP kext, which
> fails on recent macOS versions. Modern macOS therefore uses the built-in
> userspace engine by default. Password changes do not depend on any backend.

### If "Start Service" times out

The first connection needs macOS administrator authorization. If authorization is
cancelled, the service is not started; the app shows the log path:

```text
~/Library/Application Support/SoftEtherMac/secon/daemon.log
```

If the authorization dialog does not appear, start the service manually once
(replace the path with the actual app location):

```bash
sudo "/Applications/Ridgeway.app/Contents/Resources/backend/secon" daemon \
  --config "$HOME/Library/Application Support/SoftEtherMac/secon/config.toml" \
  --socket "$HOME/Library/Application Support/SoftEtherMac/secon/secon.sock"
```

The app detects the socket and reuses the service automatically.

### 3. Change the server password

On the connection detail page, click **Change Server Password…**:

1. enter the old and new passwords;
2. confirm the server certificate SHA-256 fingerprint on first connection;
3. the app sends a SoftEther `ChangePassword` request directly;
4. on success, the local Keychain entry and the engine configuration are updated.

This implements `ChangePassword` from SoftEther's `src/Cedar/Protocol.c`; it does
not go through the SoftEther management console and does not require server
administrator privileges (unless the server policy `deny_change_user_password`
or a user policy forbids it).

### 4. Import / export

`.seclient` export formats:

- **Without passwords**: plain JSON, suitable for sharing connection parameters;
  the password is requested on first connection after import.
- **With passwords**: encrypted with a passphrase (PBKDF2-HMAC-SHA256, 210,000
  iterations + AES-256-GCM); the passphrase must be at least 8 characters.
  Passwords cannot be recovered without the passphrase.

The extension is `.seclient`; the file is versioned JSON:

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

Encrypted files contain `kdf`, `iterations`, `salt`, `cipher` and `payload`
fields.

Windows SoftEther VPN Client Manager `.vpn` files are also supported:

- server address, port, virtual Hub, username and virtual adapter name;
- server certificate fingerprint stored in the `.vpn` file (pinned
  automatically);
- hashed password credentials (can connect without recovering the plaintext
  password);
- `StartupAccount` maps to "connect on launch";
- Windows-only proxy, certificate/smart-card authentication, multiple-connection
  and QoS options are not imported; a warning about ignored proxy settings is
  written to the log.

Traffic history is stored in `traffic.json` next to `profiles.json` in the app
data directory (mode `0600`): cumulative upload/download bytes, connection count
and the most recent 100 sessions per profile.

## Project structure

```text
.
├── LICENSE
├── NOTICE
├── README.md                    # English (default)
├── README.zh-CN.md              # 简体中文
└── SoftEtherMac/
    ├── Sources/SoftEtherCore/   # Platform-independent core: models, Keychain, vpncmd, protocol, transfer
    ├── Sources/SoftEtherMac/    # SwiftUI macOS app
    ├── Resources/backend/       # Bundled arm64 secon engine + official vpncmd/vpnclient
    ├── Tests/                   # Swift Testing + Python mock server
    ├── scripts/                 # Build, test, icon and demo scripts
    ├── docs/                    # Architecture, security audit, screenshots, secon patch
    ├── Package.swift
    ├── Makefile
    └── .swift-format
```

`upstream-softether/` is an optional local reference checkout and is ignored by
Git.

More implementation details are in the
[architecture notes](SoftEtherMac/docs/ARCHITECTURE.md) and the
[security audit report](SoftEtherMac/docs/SECURITY_AUDIT.md) (both currently in
Chinese).

## Security design

- Login passwords are stored only in the macOS Keychain and inside encrypted
  export containers.
- The engine configuration used by the background service contains the password
  in plaintext where required for connection setup, with file mode `0600` under
  a private Application Support directory; it is never written to logs.
- When calling `vpncmd`, passwords are passed through a temporary `0600` `/IN`
  script instead of process arguments, and the script is removed immediately.
- On first connection, a confirmation page displays the server certificate's
  SHA-256 fingerprint; no password is sent before confirmation. A changed
  fingerprint aborts the connection and warns about a possible
  machine-in-the-middle attack.
- `probeCertificate` is used only for trust bootstrap; the fingerprint is
  compared again before sending the password.
- See the [security audit report](SoftEtherMac/docs/SECURITY_AUDIT.md) for
  residual risks and recommendations.
- Logs redact passwords, keys and complete certificate contents.
- Passphrase-protected exports use a random salt and authenticated AES-GCM
  encryption.

## Known limitations

- The first connection requires one administrator authorization to install the
  launchd background service; if authorization is cancelled, no tunnel is
  created, and you can retry.
- After the bundled engine is updated, the next connection asks for
  administrator authorization once to replace the service binary.
- The built-in engine currently implements IPv4 and DHCP only; fixed IP, manual
  custom routes and IPv6 are not exposed in the UI (split routes come from
  server DHCP; global mode is enabled manually in the profile editor).
- The official `vpnclient` compatibility backend still requires the TAP kext and
  is intended only for older macOS; modern macOS uses the built-in engine.
- This version manages local connections; entering a password for a remote
  SoftEther VPN Client service is not implemented.
- Only password / anonymous authentication is supported.
- Server certificate SHA-256 pins are enforced for connections and password
  changes (TOFU on first use).
- The app is ad-hoc signed; distributing it to other Macs requires your own
  signing and notarization.

## License

Ridgeway is licensed under the **Apache License, Version 2.0**. This matches the
license used by the SoftEther VPN upstream project and by the bundled `secon`
engine. Bundled `vpncmd`/`vpnclient` components come from SoftEther VPN 5.02
(Apache-2.0), and the password-change protocol implementation is derived from
SoftEther VPN's Apache-2.0 source code.

See [LICENSE](LICENSE), [NOTICE](NOTICE) and the
[secon NOTICE](SoftEtherMac/Resources/backend/secon-NOTICE.txt) for details.

Ridgeway is not affiliated with, endorsed by, or sponsored by the SoftEther VPN
Project, SoftEther Corporation, or the University of Tsukuba.
