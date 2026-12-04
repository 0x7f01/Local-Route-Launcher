<h1 align="center">Local Route Launcher</h1>
<p align="center">macOS 和 Windows 上的按应用代理配置工具</p>

<p align="center">
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1"><img src="https://img.shields.io/badge/version-1.5.1-168570" alt="Version 1.5.1"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-333333" alt="macOS 13+">
  <img src="https://img.shields.io/badge/macOS-arm64_%7C_x86__64-333333" alt="Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/Windows-10%2F11_x64-0078D4" alt="Windows 10 / 11 x64">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>
<p align="center">
  <b>简体中文</b> · <a href="README.en.md">English</a><br>
  <a href="https://oliver804.github.io/Local-Route-Launcher/">官网</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1">下载安装</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/releases">版本记录</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="#常见问题">常见问题</a> ·
  <a href="https://github.com/oliver804/Local-Route-Launcher/issues">反馈问题</a>
</p>

> 当前稳定版：[v1.5.1](https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1)。改善 macOS 主窗口的启动与恢复。

## 预览

<table>
  <tr>
    <th width="50%">深色</th>
    <th width="50%">浅色</th>
  </tr>
  <tr>
    <td><a href="docs/images/macos-dark.png"><img src="docs/images/macos-dark.png" alt="深色模式" width="100%"></a></td>
    <td><a href="docs/images/macos-light.png"><img src="docs/images/macos-light.png" alt="浅色模式" width="100%"></a></td>
  </tr>
</table>

<sub>macOS v1.5.0。截图使用示例私网地址，实际部署请使用服务器公网 IP 或已解析的域名。</sub>

<table>
  <tr><th width="50%">远程代理服务器列表</th><th width="50%">GOST 服务管理</th></tr>
  <tr>
    <td><a href="docs/images/gost-servers.png"><img src="docs/images/gost-servers.png" alt="远程代理服务器列表" width="100%"></a></td>
    <td><a href="docs/images/gost-manage.png"><img src="docs/images/gost-manage.png" alt="GOST 服务管理" width="100%"></a></td>
  </tr>
</table>

[查看 GOST 部署指南](https://oliver804.github.io/Local-Route-Launcher/gost/)

<details>
<summary><b>Windows 界面预览</b></summary>

<table>
  <tr><th width="50%">Dark</th><th width="50%">Light</th></tr>
  <tr><td><img src="docs/images/windows-dark.png" alt="Windows 深色模式" width="100%"></td><td><img src="docs/images/windows-light.png" alt="Windows 浅色模式" width="100%"></td></tr>
</table>

<sub>Windows v1.5.0，使用发布测试的默认配置。</sub>
</details>

## 简介

Local Route Launcher 是一款开源桌面工具，可为兼容的 ChatGPT、Antigravity App 和 Antigravity IDE 保存独立的代理启动配置。你可以使用已有代理，也可以在自己管理的 Ubuntu 24.04 LTS 服务器上部署 GOST。

它通过应用支持的启动参数与环境变量设置代理，不修改系统代理或 DNS。macOS 使用 SwiftUI + AppKit，Windows 使用 WPF 并内置 .NET 运行库。

## 功能

- **多应用管理**：左侧选择 ChatGPT、Antigravity App 或 Antigravity IDE，分别启停、保存配置和检查连接。
- **独立代理**：每个应用独立保存地址与端口，可使用无需代理账号认证的 HTTP 或混合代理端口，也可选用已部署的 GOST HTTPS 入口。
- **远程代理**：通过 SSH 密码或私钥部署 GOST，查看服务状态、调整允许访问的来源、维护服务并按应用分配。[查看远程代理说明](docs/USAGE.md#远程代理)。
- **启动与停止**：携带代理配置启动所选应用，也可请求其正常退出；不会强制关闭未保存的工作。
- **连接检查**：查看代理连通性、实际启动参数和应用 TCP 连接。
- **菜单栏 / 系统托盘**：随时启动、停止或查看状态；关闭主窗口后隐藏 Dock 或任务栏入口。
- **原生界面**：支持浅色、深色外观；主窗口和菜单栏 / 托盘均可切换九种语言，支持跟随系统并记住选择，项目文档提供中英文。
- **启动器更新提醒**：仅当 GitHub 上有适用于当前平台的稳定新版时显示入口，点击后在浏览器下载对应安装包。
- **应用更新检查**：检查 ChatGPT、Antigravity App 和 Antigravity IDE 的官方稳定渠道。发现适用新版时，显示版本徽标并提供官方更新入口。

界面语言：简体中文、繁體中文、English、Русский、فارسی、Беларуская、Español、العربية、Português。

## 下载与安装

| 版本 | 运行环境 | 下载 |
| --- | --- | --- |
| **v1.5.1** | Apple Silicon · macOS 13+ | [下载 DMG](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-arm64.dmg) |
| **v1.5.1** | Intel · x86_64 · macOS 13+ | [下载 DMG](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-x86_64.dmg) |
| **v1.5.1** | Windows 10 1809+ / Windows 11 · x64 | [下载 EXE 安装包](https://github.com/oliver804/Local-Route-Launcher/releases/download/v1.5.1/Local-Route-Launcher-1.5.1-windows-x64-setup.exe) |

在苹果菜单 →「关于本机」查看芯片：Apple M 系列选 **arm64**，Intel 处理器选 **x86_64**。两种安装包都要求 macOS 13+。

打开 DMG，将 **Local Route Launcher** 拖入 **Applications（应用程序）**。[发布页面](https://github.com/oliver804/Local-Route-Launcher/releases/tag/v1.5.1)同时提供源码包和 SHA-256 校验文件。

> 支持可识别的 **Electron 版 ChatGPT、Antigravity App 和 Antigravity IDE**，目标应用也必须提供适用于本机芯片的版本；Intel Mac 需要目标应用的 Intel 或通用版本，启动器不能让仅支持 Apple Silicon 的应用在 Intel 上运行。旧版原生 ChatGPT 仍不支持。

**Windows：**运行 EXE 安装包，按提示安装到当前用户，无需另装 .NET。应用支持九种语言、系统托盘和深浅外观。自动查找已安装的兼容应用；找不到时使用「选择应用」指定所选应用的 EXE。Windows ARM64 尚未验证，不作为支持平台。

**Windows 兼容范围：**安装最低版本为 Windows 10 1809（build 17763），包含 21H2 / 22H2 及对应 LTSC，继续兼容 Windows 11；仅提供 x64 包。自动验证在 Windows Server 2022 / 2025 运行，Windows 10 各版本仍需实机验收。目标应用有独立系统要求。[兼容性与验证范围](docs/WINDOWS-COMPATIBILITY.md)。

安装包暂未进行 Authenticode 签名，可能显示 SmartScreen 提示。请核对官方 Release 来源与 SHA-256；不要关闭系统安全功能。若组织策略禁止安装，请联系管理员。

## 快速开始

1. 准备已有代理，或从「远程代理」部署 GOST。
2. 在左侧选择应用，填写代理地址与端口（如 `127.0.0.1` 和 `7890`），或选择已部署的服务器，然后保存。
3. 保存工作并正常退出所选应用，再点击对应的 **启动** 按钮。
4. 点击 **查看代理情况** 检查连接，按需打开详细报告。

**修改配置后需要重启对应应用，后续也请通过启动器打开。** 从 Dock 直接打开应用，不会自动附带这里保存的代理配置。

关闭主窗口后，仍可从 macOS 菜单栏或 Windows 系统托盘操作。退出启动器不会停止已运行的应用。

## 常见问题

<details>
<summary><b>首次打开被 macOS 拦截怎么办？</b></summary>

当前安装包使用 ad-hoc 本地签名，尚未经过 Apple Developer ID 签名或公证。确认来自本项目发布页面后，可在 **系统设置 → 隐私与安全性** 中允许打开，无需关闭 SIP 或系统安全检查。

</details>

<details>
<summary><b>启动器提供代理服务吗？所有流量都会走代理吗？</b></summary>

可使用已有代理，或用启动器在自管服务器上部署 GOST。启动器向兼容应用传入代理设置，系统代理与 DNS 保持原有设置。

主要覆盖 Chromium 的 HTTP、HTTPS 和 WebSocket 请求，并禁用 QUIC。语音、WebRTC、UDP，以及不识别代理环境变量的子进程不保证经过代理；ChatGPT 或 Electron 更新后，代理行为也可能变化。

</details>

<details>
<summary><b>如何理解连接检查结果？</b></summary>

| 检查项 | 含义 |
| --- | --- |
| 代理连通 | 经指定代理建立 CONNECT 隧道并获得 TLS 网站响应 |
| 启动参数 | 所选应用主进程携带与当前配置匹配的代理参数 |
| 实际连接 | 快照中观察到应用或子进程到代理的 TCP 连接 |
| 后台服务 | 独立显示识别到的 language_server 子进程及其代理连接；需实际请求验证 |

HTTP 403 只能说明隧道与 TLS 检查取得了响应，不代表聊天或账号可用。连接检查是即时快照，不能证明全部流量都经过代理；没有观察到连接也不代表直连。域名代理地址可能无法与快照中的数字 IP 匹配。

</details>

<details>
<summary><b>如何更新应用？</b></summary>

**Windows：**从托盘退出启动器，再运行新版安装包，原配置继续保留。

**macOS：**从菜单栏退出旧启动器，再安装 **Local Route Launcher.app**。从 v1.0.0 升级时，确认新版本正常后移除旧启动器应用，避免同时运行两份。保留原偏好设置标识，因此原配置可继续使用，ChatGPT 无需停止。语言切换即时生效；macOS 自带菜单和系统对话框可能跟随系统语言。

</details>

<details>
<summary><b>Antigravity App / IDE 如何使用？</b></summary>

在左侧选择 Antigravity App 或 IDE，为各自保存代理地址、端口和安装路径，完全退出目标应用后再从启动器打开。两者与 ChatGPT 的配置互不影响。后台服务的连接观察需要在目标应用产生实际请求后再次检查。

</details>

<details>
<summary><b>“有更新”何时出现？点击后会直接安装吗？</b></summary>

仅当 GitHub 有高于当前版本的稳定版，且提供当前平台安装包时才出现。点击会在默认浏览器下载安装包；安装仍需自行完成。离线或无新版时不会打扰使用。 点击时会重新查询最新稳定版，不使用之前检测结果中的旧下载链接；查询失败时不回退旧版本。

</details>

## 开发与构建

**macOS 构建：**需要 Apple Silicon 或 Intel Mac、Xcode Command Line Tools（Swift 5.9+）和 Python 3。

```sh
make check       # 隐私与脚本检查
make test        # 核心测试
make build       # 构建应用
make dmg         # 生成 DMG、源码 ZIP 和校验文件
make verify      # 验证安装包、签名与图标
```

从本地源码构建的 macOS 应用还提供 **Kiro Crew** 的独立代理配置，默认安装路径为 `/Applications/KiroCrew.app`。可在主窗口或菜单栏启动和停止 Kiro Crew。发送消息时，在主窗口点击「查看代理情况」。若本次启动的 Gateway 或其直接启动的模型引擎连接到所选代理，界面会显示「观察到后台代理连接」。若复用已有 Gateway，或仅观察到经 `kiro-cli` 中转的模型进程连接，界面会显示「后台代理未确认」。代理连通性检查会向 `kiro.dev` 发送不带账号凭据的 HEAD 请求。

应用输出到 `build/release/<architecture>/`，发布文件输出到 `dist/1.5.1/`。[`VERSION`](VERSION) 是构建版本的唯一来源。

`make integration`、`make ui` 需要已登录的 macOS 图形会话，仅操作独立测试应用与窗口；`make previews` 可生成模拟数据界面预览。

默认构建本机架构；可用 `MACOS_ARCH=x86_64 make dmg verify` 构建 Intel 安装包，或 `MACOS_ARCH=arm64 make dmg verify` 构建 Apple Silicon 安装包。跨架构编译不等于完成目标机器验收。

**Windows 构建：**需要 Windows x64、.NET SDK 10.0.402 和 Inno Setup 6。

```powershell
./scripts/build-windows.ps1 -Test
```

安装包输出到 `dist/1.5.1/`。测试使用隔离应用，不操作真实 ChatGPT 账号。

欢迎提交 [Issue](https://github.com/oliver804/Local-Route-Launcher/issues) 或 PR。开发细节参见[贡献指南](CONTRIBUTING.md)、[架构说明](docs/ARCHITECTURE.md)和[发布指南](docs/RELEASING.md)。

## 隐私与许可证

无账号登录、遥测或自动上传；配置保存在本机。连接检查会经指定代理向 `chatgpt.com`（ChatGPT）或 `antigravity.google`（Antigravity）发起不携带账号凭据的 HEAD 请求。诊断报告在本地显示，分享前请移除私人路径、内部地址等敏感信息。[隐私说明](docs/PRIVACY.md) · [安全问题](SECURITY.md)

**作者：Oliver** · [oliver804x@gmail.com](mailto:oliver804x@gmail.com)<br>
**许可证：[MIT](LICENSE)** · [更新日志](CHANGELOG.md)

独立开源项目。第三方产品名称仅用于说明兼容性。[使用边界](docs/USAGE.md) · [第三方说明](THIRD_PARTY_NOTICES.md) · [项目介绍](docs/ANNOUNCEMENT.md)。
