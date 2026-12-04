<h1 align="center">Local Route Launcher</h1>
<p align="center">Per-app proxy settings for macOS and Windows</p>

<p align="center">
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1"><img src="https://img.shields.io/badge/version-1.5.1-168570" alt="Version 1.5.1"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-333333" alt="macOS 13+">
  <img src="https://img.shields.io/badge/macOS-arm64_%7C_x86__64-333333" alt="Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/Windows-10%2F11_x64-0078D4" alt="Windows 10 / 11 x64">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>
<p align="center">
  <a href="README.md">简体中文</a> · <b>English</b><br>
  <a href="https://oliver804.github.io/Local-Route-Launcher/en/">Website</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1">Download</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases">Release history</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/issues">Report an issue</a>
</p>

> Current stable release: [v1.5.1](https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1). Improves main window startup and reopening on macOS.

## Screenshots

<table>
  <tr>
    <th width="50%">Dark</th>
    <th width="50%">Light</th>
  </tr>
  <tr>
    <td><a href="docs/images/macos-dark.en.png"><img src="docs/images/macos-dark.en.png" alt="Dark appearance" width="100%"></a></td>
    <td><a href="docs/images/macos-light.en.png"><img src="docs/images/macos-light.en.png" alt="Light appearance" width="100%"></a></td>
  </tr>
</table>

<sub>macOS v1.5.0. Screenshots use sample private IP addresses. For deployment, use your server’s public IP or a domain pointing to it.</sub>

<table>
  <tr><th width="50%">Remote proxy servers</th><th width="50%">GOST service management</th></tr>
  <tr>
    <td><a href="docs/images/gost-servers.en.png"><img src="docs/images/gost-servers.en.png" alt="Remote proxy servers" width="100%"></a></td>
    <td><a href="docs/images/gost-manage.en.png"><img src="docs/images/gost-manage.en.png" alt="GOST service management" width="100%"></a></td>
  </tr>
</table>

[Read the GOST deployment guide](https://oliver804.github.io/Local-Route-Launcher/en/gost/)

<details>
<summary><b>Windows preview</b></summary>

<table>
  <tr><th width="50%">Dark</th><th width="50%">Light</th></tr>
  <tr><td><img src="docs/images/windows-dark.en.png" alt="Windows dark appearance" width="100%"></td><td><img src="docs/images/windows-light.en.png" alt="Windows light appearance" width="100%"></td></tr>
</table>

<sub>Windows v1.5.0 with default settings from the release tests.</sub>
</details>

## About

Local Route Launcher is an open-source desktop tool that saves separate proxy launch settings for compatible builds of ChatGPT, Antigravity App and Antigravity IDE. Use an existing proxy or deploy GOST on an Ubuntu 24.04 LTS server you manage.

It uses application-supported launch arguments and environment variables, without changing system proxy or DNS settings. Built with SwiftUI + AppKit on macOS and WPF on Windows. The Windows installer includes its .NET runtime.

## Features

- **Dedicated proxy**: save an HTTP or mixed proxy host and port that needs no proxy account, or select a deployed GOST HTTPS endpoint.
- **Remote proxy**: deploy GOST over SSH using a password or private key, view service status, manage allowed client addresses, and assign the endpoint to individual apps. [See the remote proxy guide](docs/USAGE.en.md#remote-proxy).
- **Multi-app profiles**: independent configuration and launch controls for ChatGPT, Antigravity App and Antigravity IDE.
- **Start and stop**: launch the selected app with proxy settings or request a graceful shutdown.
- **Connection checks**: inspect proxy connectivity, actual launch arguments, and application TCP connections.
- **Menu bar / system tray**: start, stop, and check status; closing the window hides its Dock or taskbar entry.
- **Native interface**: light and dark appearance; instant switching among nine interface languages, with the choice saved for future launches.
- **Launcher update reminder**: appears only for a newer stable GitHub release with an installer for your platform; clicking opens its download in your browser.
- **App update checks** compare ChatGPT, Antigravity App and Antigravity IDE against their official stable channels and link to the vendor when a newer compatible version is found.

Interface languages: English, Simplified Chinese, Traditional Chinese, Russian, Persian, Belarusian, Spanish, Arabic, and Portuguese.

## Download and install

| Version | Requirements | Download |
| --- | --- | --- |
| **v1.5.1** | Apple Silicon · macOS 13+ | [Download DMG](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-arm64.dmg) |
| **v1.5.1** | Intel · x86_64 · macOS 13+ | [Download DMG](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-x86_64.dmg) |
| **v1.5.1** | Windows 10 1809+ / Windows 11 · x64 | [Download EXE installer](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-windows-x64-setup.exe) |

Check Apple menu → **About This Mac**: choose **arm64** for Apple M-series chips or **x86_64** for Intel processors. Both installers require macOS 13+.

Open the DMG and drag **Local Route Launcher** to **Applications**. The [release page](https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1) also provides a source archive and SHA-256 checksums.

> Detectable **Electron versions of ChatGPT, Antigravity App and Antigravity IDE** are supported. Intel Macs need an Intel or Universal build of the target app; this launcher cannot run an Apple-Silicon-only app on Intel. Older native versions and Windows ARM64 remain unsupported. Restricted Microsoft Store packages may not allow direct launch.

**Windows:** run the EXE installer for the current user; no separate .NET installation is needed. Includes nine interface languages, system tray controls and light / dark themes. The launcher searches installed packages; use **Choose app** to select a compatible executable for the selected app if needed. Windows ARM64 is not a supported or validated target.

The installer is not Authenticode-signed and may trigger SmartScreen. Verify the release origin and SHA-256; do not disable security protections. Follow your administrator’s policy on managed devices.

**Windows compatibility:** The installer minimum is Windows 10 1809 (build 17763), including 21H2 / 22H2 and corresponding LTSC editions, with Windows 11 retained. Only x64 packages are provided. Automated checks run on Windows Server 2022 / 2025; individual Windows 10 versions still need on-device acceptance. Target apps have independent OS requirements. See [compatibility and validation scope](docs/WINDOWS-COMPATIBILITY.en.md).

## Quick start

1. Use an existing proxy or deploy GOST from **Remote proxy**.
2. Choose an app in the sidebar, enter a proxy host and port (such as `127.0.0.1` and `7890`) or select a deployed server, then save.
3. Save any open work and quit the app normally, then click its **Start** button.
4. Click **Check connection** and open the detailed report if needed.

**Restart the selected app after changing settings, and use the launcher for future launches.** Opening the app directly from the Dock does not automatically apply the proxy settings saved here.

Controls remain accessible from the macOS menu bar or Windows system tray after closing the main window. Quitting the launcher does not stop a running ChatGPT instance.

## FAQ

<details>
<summary><b>What if macOS blocks the app on first launch?</b></summary>

Current builds use an ad-hoc signature and are not Developer ID signed or notarized by Apple. After verifying that the download came from this project's release page, allow it in **System Settings → Privacy & Security**. There is no need to disable SIP or system security checks.

</details>

<details>
<summary><b>Does the launcher provide a proxy? Does all traffic use it?</b></summary>

Use an existing proxy or have the launcher deploy GOST on a server you manage. Proxy settings apply per compatible app at launch.

The proxy primarily covers Chromium HTTP, HTTPS, and WebSocket requests, with QUIC disabled. Voice, WebRTC, UDP, and child processes that ignore proxy environment variables are not guaranteed to use it. Behavior may also change with ChatGPT or Electron updates.

</details>

<details>
<summary><b>How should I interpret connection checks?</b></summary>

| Check | Meaning |
| --- | --- |
| Proxy connectivity | A CONNECT tunnel was established and a TLS website response received through the configured proxy |
| Launch arguments | The selected app’s main process carries proxy arguments matching the current settings |
| Observed connections | A snapshot shows TCP connections from the app or its children to the proxy |

HTTP 403 indicates a response during the tunnel and TLS check, not working chat or account access. A snapshot cannot prove all traffic uses the proxy, and the absence of a connection does not prove direct access. Proxy hostnames may not match numeric IP addresses in socket snapshots.

</details>

<details>
<summary><b>How do I update the app?</b></summary>

**Windows:** quit the launcher from its tray, then run the new installer. Saved settings are preserved.

**macOS:** quit the old launcher from its menu bar panel, then install **Local Route Launcher.app**. If upgrading from v1.0.0, remove the old launcher app after verifying the new one; do not run both copies. The preferences identifier is retained, so saved settings carry over. ChatGPT can keep running. Language changes take effect immediately; macOS-owned menus and dialogs may follow the system language.

</details>

<details>
<summary><b>How do I use Antigravity App or IDE?</b></summary>

Select the app in the sidebar and save its own proxy host, port and installation path. Fully quit the target app, then launch it through Local Route Launcher. Each app keeps separate settings. Check again after a real request to observe background-service connections.

</details>

<details>
<summary><b>When does the update badge appear? Does it install automatically?</b></summary>

The badge appears only when GitHub has a newer stable release with an installer for your platform. Clicking checks the latest stable release again before opening its matching installer in your browser; you run it yourself. A failed refresh does not fall back to a cached download. Offline checks and current versions do not interrupt your work.

</details>

## Development

**macOS development:** requires an Apple Silicon or Intel Mac, Xcode Command Line Tools (Swift 5.9+), and Python 3.

```sh
make check       # Privacy and script checks
make test        # Core tests
make build       # Build the app
make dmg         # Create DMG, source ZIP, and checksums
make verify      # Validate the package, signature, and icon
```

A macOS build from this local source tree also includes a **Kiro Crew** proxy profile. Its default app path is `/Applications/KiroCrew.app`. Start or stop Crew from the main window or menu bar. To check its backend connection, send a message in Crew and run the connection check in the main window. The launcher reports a connection when it observes the newly launched Gateway or its direct model engine using the selected proxy. The status stays unconfirmed if Crew reuses an existing Gateway or only a model process launched through `kiro-cli` connects. The reachability check sends a HEAD request to `kiro.dev` without account credentials.

The app is written to `build/release/<architecture>/`, and release files to `dist/1.5.1/`. [`VERSION`](VERSION) is the single build-version source.

`make integration` and `make ui` require a logged-in macOS graphical session and only operate dedicated test apps and windows. `make previews` renders previews using sample data.

The default build targets the host architecture. Use `MACOS_ARCH=x86_64 make dmg verify` for Intel, or `MACOS_ARCH=arm64 make dmg verify` for Apple Silicon. Cross-compilation is not a substitute for target-machine validation.

**Windows development:** use Windows x64, .NET SDK 10.0.402 and Inno Setup 6.

```powershell
./scripts/build-windows.ps1 -Test
```

The installer is written to `dist/1.5.1/`. Tests use an isolated fixture, not a real ChatGPT account.

[Issues](https://github.com/oliver804/Local-Route-Launcher/issues) and PRs are welcome. See [Contributing](CONTRIBUTING.md), [Architecture](docs/ARCHITECTURE.en.md), and [Releasing](docs/RELEASING.en.md) for development details.

## Privacy and license

No login, telemetry, or automatic uploads; settings stay on your device. Connection checks send a HEAD request to the selected app’s website through the configured proxy without account credentials. Reports are displayed locally; remove private paths, internal addresses, and other sensitive details before sharing. [Privacy](docs/PRIVACY.en.md) · [Security](SECURITY.md)

**Author: Oliver** · [oliver804x@gmail.com](mailto:oliver804x@gmail.com)<br>
**License: [MIT](LICENSE)** · [Changelog](CHANGELOG.md)

Independent open-source project. Third-party product names identify compatibility. [Usage boundaries](docs/USAGE.en.md) · [Third-party notices](THIRD_PARTY_NOTICES.md) · [Project introduction](docs/ANNOUNCEMENT.en.md).

### Multi-app support

Select ChatGPT, Antigravity App, or Antigravity IDE in the sidebar. Each app has separate saved proxy settings, a retained editing draft, launch controls, and diagnostics. Existing ChatGPT settings are preserved. Choose any of the nine languages or Follow system from the main window or menu bar / tray; language is shared across all apps. Save work before stopping an app. New proxy settings take effect on its next launch.

Antigravity probes use `https://antigravity.google/`; ChatGPT probes use `https://chatgpt.com/`. Neither carries account credentials. Reports distinguish recognized `language_server` descendants from the rest of the process family. No observed connection is not proof of direct access; detached or remote services may be outside the snapshot.

Local macOS checks covered App 2.28.1 and IDE 2.6.0 identification, launch arguments, and observed proxy TCP connections. No authenticated AI prompt was sent. Windows fixtures verify launch mechanics, not real Antigravity account or model access. This independent project is not affiliated with or endorsed by OpenAI or Google; product names identify compatibility only.

The compact main/menu/tray layout shares language, appearance and GitHub controls at the upper right. The version-adjacent badge appears only when a newer stable launcher release has an installer for this platform. Clicking refreshes the latest stable release and downloads its matching installer directly in your browser, without an intermediate panel. Run the downloaded installer to finish updating. No badge is shown otherwise; offline checks do not interrupt use. See the [UI baseline](docs/UI-DESIGN-1.4.md).
