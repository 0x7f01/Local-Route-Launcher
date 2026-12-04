import AppKit
import SwiftUI

@main
enum RenderPreviews {
    @MainActor
    static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let suite = "local.chatgpt-proxy-launcher.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if CommandLine.arguments.contains("--public") {
            try renderPublicScreenshots(defaults: defaults)
            return
        }
        if CommandLine.arguments.contains("--remote-proxy") {
            try renderRemoteProxy(defaults: defaults)
            return
        }
        for language in AppLanguage.allCases {
            defaults.set(language.rawValue, forKey: "interfaceLanguage")
            let store = LauncherStore(defaults: defaults, monitor: false, previewVersion: try String(contentsOfFile: "VERSION").trimmingCharacters(in: .whitespacesAndNewlines))
            store.selected = .antigravity
            let model = store.current
            model.running = true
            model.checkedAt = Date(timeIntervalSince1970: 1_760_000_000)
            model.proxyOK = true; model.parameterOK = true; model.connectionOK = true
            model.proxyStatus = model.text("隧道与 TLS 连通")
            model.parameterStatus = model.text("当前地址已传入")
            model.connectionStatus = model.text("观察到 %@ 条连接", "4")
            model.message = model.text("检查完成。连接情况是此刻的快照，可在 ChatGPT 请求后再次检查。")
            for dark in [false, true] {
                let suffix = "\(language.rawValue)-\(dark ? "dark" : "light")"
                try render(LauncherWindow(store: store).frame(width: 1024, height: 900), name: "window-" + suffix, dark: dark)
                try render(MenuPanel(store: store), name: "menu-" + suffix, dark: dark)
                let fixture = ReleaseUpdate(version: "v99.0.0", url: ReleaseUpdate.releasesURL, isNewer: true,
                    downloadURL: URL(string: ReleaseUpdate.repository + "/releases/download/v99.0.0/Local-Route-Launcher-99.0.0-arm64.dmg")!)
                await store.updates.check { _ in fixture }
                try render(MenuPanel(store: store), name: "menu-update-" + suffix, dark: dark)
                await store.updates.check { _ in throw URLError(.notConnectedToInternet) }

            }
        }
        print("PASS: rendered nine language options in light/dark windows and menus")
    }

    @MainActor
    private static func renderPublicScreenshots(defaults: UserDefaults) throws {
        let version = try String(contentsOfFile: "VERSION").trimmingCharacters(in: .whitespacesAndNewlines)
        let ssh = try RemoteSSHAddress(host: "192.168.50.18", port: "22", user: "ubuntu")
        let settings = try RemoteProxySettings(host: ssh.host, port: "8443", allow: "192.168.50.24/32",
                                               socksPort: nil, useIPCertificate: true, sshPort: 22)
        let keyPrefix: [UInt8] = [0, 0, 0, 11] + Array("ssh-ed25519".utf8) + [0, 0, 0, 32]
        let key = try RemoteHostKey(Data(keyPrefix + Array(repeating: 1, count: 32)).base64EncodedString())
        let server = RemoteProxyProfile(id: UUID(), name: "VPS-1", ssh: ssh, key: key, settings: settings, version: "3.3.3",
                                        machine: .init(architecture: .amd64, vcpus: 2, memoryKiB: 1_650_000, configuredMemoryKiB: 2_097_152))
        let checkedAt = Date(timeIntervalSince1970: 1_760_000_000)
        for language in [AppLanguage.chinese, .english] {
            defaults.set(language.rawValue, forKey: "interfaceLanguage")
            let store = LauncherStore(defaults: defaults, monitor: false, previewVersion: version)
            store.selected = .chatgpt
            store.putRemote(server)
            let model = store.current
            model.setRemote(server)
            model.running = true
            model.checkedAt = checkedAt
            model.proxyOK = true; model.parameterOK = true; model.connectionOK = true
            model.proxyStatus = model.text("隧道与 TLS 连通")
            model.parameterStatus = model.text("当前地址已传入")
            model.connectionStatus = model.text("观察到 %@ 条连接", "4")
            store.remoteChecks[server.id] = .init(at: checkedAt, health: .verified)
            store.remoteVersionReads.insert(server.id)
            for dark in [true, false] {
                let suffix = "\(language.rawValue)-\(dark ? "dark" : "light")"
                try render(LauncherWindow(store: store, liveChecks: false).frame(width: 866, height: 847),
                           name: "public-window-" + suffix, dark: dark)
            }
            store.showingRemote = true
            try render(LauncherWindow(store: store, liveChecks: false).frame(width: 866, height: 847),
                       name: "public-gost-servers-" + language.rawValue, dark: true)
            try render(LauncherWindow(store: store, remoteDialog: .manage(server.id), liveChecks: false).frame(width: 866, height: 847),
                       name: "public-gost-manage-" + language.rawValue, dark: true)
            store.removeRemote(server)
        }
    }

    @MainActor
    private static func renderRemoteProxy(defaults: UserDefaults) throws {
        defaults.set(AppLanguage.chinese.rawValue, forKey: "interfaceLanguage")
        let store = LauncherStore(defaults: defaults, monitor: false, previewVersion: "1.4.4")
        store.showingRemote = true
        let ssh = try RemoteSSHAddress(host: "192.168.50.18", port: "22", user: "ubuntu")
        let settings = try RemoteProxySettings(host: "sg-proxy.example.com", port: "443", allow: "192.168.50.24/32",
                                              socksPort: nil, useIPCertificate: false, sshPort: 22)
        let keyPrefix: [UInt8] = [0, 0, 0, 11] + Array("ssh-ed25519".utf8) + [0, 0, 0, 32]
        let key = try RemoteHostKey(Data(keyPrefix + Array(repeating: 1, count: 32)).base64EncodedString())
        let server = RemoteProxyProfile(id: UUID(), name: "新加坡 VPS", ssh: ssh, key: key, settings: settings, version: "3.3.3", passwordRemembered: true,
                                        machine: .init(architecture: .amd64, vcpus: 2, memoryKiB: 1_650_000, configuredMemoryKiB: 2_097_152))
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        for dark in [true, false] {
            let theme = dark ? "dark" : "light"
            store.removeRemote(server)
            try render(LauncherWindow(store: store).frame(width: 1070, height: 720), name: "remote-empty-" + theme, dark: dark)
            store.putRemote(server)
            store.models[.chatgpt]?.setRemote(server)
            store.remoteChecks[server.id] = .init(at: date, health: .verified)
            store.remoteVersionReads.insert(server.id)
            store.remoteGostChecks[server.id] = .init(date: date, outcome: .available("3.3.4"))
            store.models[.antigravity]?.running = true
            try render(LauncherWindow(store: store).frame(width: 1070, height: 720), name: "remote-servers-" + theme, dark: dark)
            let dialogs: [(String, RemoteDialogRoute)] = [("manage", .manage(server.id)), ("health", .health(server.id)),
                                                           ("bind", .assignment(server.id)), ("access", .operation(server.id, .access)),
                                                           ("check-update", .operation(server.id, .checkUpdate)), ("update", .operation(server.id, .update("3.3.4"))),
                                                           ("restart", .operation(server.id, .restart)),
                                                           ("stop", .operation(server.id, .stop)), ("hostkey", .operation(server.id, .hostKey)),
                                                           ("uninstall", .operation(server.id, .uninstall))]
            for (name, route) in dialogs {
                try render(LauncherWindow(store: store, remoteDialog: route, liveChecks: false).frame(width: 1070, height: 720),
                           name: "remote-" + name + "-" + theme, dark: dark)
            }
            let outcomes: [(String, RemoteOperationResult)] = [
                ("found-update", .init(action: .checkUpdate, tone: .success, title: "发现新版本", detail: "已安装 3.3.3，可更新到 3.3.4。", at: date,
                                       version: "3.3.3", versionConfirmed: true, status: "代理可用", next: .update("3.3.4"))),
                ("update-rollback", .init(action: .update("3.3.4"), tone: .failure, title: "更新失败，已恢复旧版本", detail: "已确认恢复到 GOST 3.3.3。", at: date,
                                          version: "3.3.3", versionConfirmed: true, status: "代理可用", next: .checkUpdate)),
                ("stop-result", .init(action: .stop, tone: .success, title: "服务已停止", detail: "已确认 GOST 服务停止。可在管理页重新启动。", at: date,
                                      version: "3.3.3", versionConfirmed: true, status: "服务已停止", next: nil))
            ]
            for (name, result) in outcomes {
                store.remoteOperations[server.id] = result
                try render(LauncherWindow(store: store, remoteDialog: .result(server.id), liveChecks: false).frame(width: 1070, height: 720),
                           name: "remote-" + name + "-" + theme, dark: dark)
            }
            store.remoteChecks[server.id] = .init(at: date, health: .stopped, stopped: true)
            try render(LauncherWindow(store: store, remoteDialog: .manage(server.id), liveChecks: false).frame(width: 866, height: 847),
                       name: "remote-manage-recent-" + theme, dark: dark)
            let states: [(String, Int, RemoteWizardDraft.Phase)] = [
                ("connect", 1, .plan), ("fingerprint", 1, .plan), ("config", 2, .plan),
                ("plan", 3, .plan), ("working", 3, .working), ("failure", 3, .failed),
                ("success", 3, .verified), ("finish", 4, .verified)
            ]
            for (name, step, phase) in states {
                var draft = name == "connect" ? RemoteWizardDraft() : RemoteWizardDraft(step: step, name: "新加坡 VPS", host: ssh.host, user: ssh.user)
                draft.address = ssh; draft.candidate = server; draft.phase = phase; draft.stage = .configure
                draft.domain = settings.endpoint.host; draft.allow = settings.allow
                if name == "config" { draft.publicIP = ssh.host; draft.detectedIP = ssh.host }
                if name == "fingerprint" { draft.key = key }
                if phase == .failed { draft.error = RemoteProxyError.rolledBack("certificate").message(.chinese) }
                try render(LauncherWindow(store: store).frame(width: 1070, height: 720)
                    .overlay {
                        Palette.scrim
                        RemoteProxyWizard(store: store, close: {}, state: draft)
                    }, name: "remote-" + name + "-" + theme, dark: dark)
            }
            store.showingRemote = false
            store.selected = .antigravity
            let model = store.current
            model.setRemote(server)
            model.checkedAt = date
            model.proxyStatus = "代理与 TLS 连通"; model.proxyOK = true
            model.parameterStatus = "当前地址已传入"
            model.connectionStatus = "观察到 4 条 TCP 连接"
            model.backendStatus = "待目标应用发起实际请求"
            try render(LauncherWindow(store: store).frame(width: 1070, height: 720), name: "remote-app-" + theme, dark: dark)
            try render(MenuPanel(store: store), name: "remote-menu-" + theme, dark: dark)
            store.showingRemote = true
            store.models[.chatgpt]?.setRemote(nil); model.setRemote(nil)
        }
    }

    @MainActor
    static func render<V: View>(_ view: V, name: String, dark: Bool) throws {
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSApp.appearance
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("render failed") }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = bitmap.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: "build/\(name).png"))
        print("\(name): \(Int(size.width)) x \(Int(size.height))")
    }
}
