import Foundation

@main
enum CoreTests {
    static func main() throws {
        var count = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            guard condition() else { fatalError(message) }
            count += 1
        }
        let local = try ProxyEndpoint(host: " 127.0.0.1 ", port: "7890")
        check(local.url == "http://127.0.0.1:7890", "default endpoint")
        let ipv6 = try ProxyEndpoint(host: "[::1]", port: "7890")
        check(ipv6.url == "http://[::1]:7890", "IPv6 bracketing")
        check(ipv6.matches(remote: "[::1]:7890"), "IPv6 socket matching")
        for invalid in ["http://127.0.0.1", "127.0.0.1:7890", "a;b", "a b", "user@host", "$(id)", "a/path", "", "-invalid", "a..b"] {
            do { _ = try ProxyEndpoint(host: invalid, port: "7890"); fatalError("Accepted invalid host: \(invalid)") }
            catch { count += 1 }
        }
        for port in ["0", "65536", "-1", "+80", "abc", "", "1 2"] {
            do { _ = try ProxyEndpoint(host: "localhost", port: port); fatalError("Accepted invalid port") }
            catch { count += 1 }
        }
        check(local.launchArguments.contains("--proxy-server=http://127.0.0.1:7890"), "proxy flag")
        check(!local.launchArguments.contains("--no-sandbox"), "preserve sandbox")
        check(local.environment["HTTPS_PROXY"] == local.url && local.environment["https_proxy"] == local.url, "proxy environment")
        check(local.environment["NO_PROXY"] == "localhost,127.0.0.1,::1", "local tools bypass")
        let rows = ProcessRow.parse(" 100 1 /Applications/ChatGPT.app/Contents/MacOS/ChatGPT\n101 100 /Applications/App With Spaces.app/helper\n102 101 /bin/tool\n200 1 /another/app\n")
        check(rows.count == 4 && rows[1].executable.contains("With Spaces"), "process paths with spaces")
        check(ProcessRow.family(roots: [100], rows: rows) == [100, 101, 102], "descendants exclude unrelated apps")
        let sockets = TCPConnection.parse("p100\nf10\nn127.0.0.1:53000->127.0.0.1:7890\np101\nf11\nn[::1]:53001->[::1]:7890\n")
        check(sockets.count == 2 && sockets[1].pid == 101, "lsof parsing")
        check(TCPConnection.warnings(CommandResult(status: 1, output: "p100\nf10\nn127.0.0.1:53000->127.0.0.1:7890\n")).isEmpty, "valid lsof output with exit 1 is not an error")
        check(!TCPConnection.warnings(CommandResult(status: 1, output: "lsof: permission denied\n")).isEmpty, "real lsof error remains visible")
        check(local.matches(remote: sockets[0].remote), "proxy socket matching")
        check(!local.matches(remote: "127.0.0.1:17890"), "port matching must be exact")
        check(ProxyProbe.interpret(CommandResult(status: 0, output: "\n200 403\n")).usable, "HTTP 403 still proves tunnel and TLS")
        check(!ProxyProbe.interpret(CommandResult(status: 60, output: "TLS error\n200 000\n")).usable, "TLS failure must not report success")
        check(!ProxyProbe.interpret(CommandResult(status: 7, output: "refused\n000 000\n")).usable, "closed proxy must fail")
        check(!ProxyProbe.interpret(CommandResult(status: 56, output: "\n407 000\n")).usable, "proxy auth must fail")
        let result = try Commands.run("/usr/bin/printf", ["%s", "literal;$(id)"])
        check(result.output == "literal;$(id)", "arguments never evaluated by shell")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lrl-targets-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let crew = ApplicationKind.allCases.first(where: { $0.accepts(identifier: "com.amazon.kiro.crew") }) else {
            fatalError("Kiro Crew production bundle ID is not recognized")
        }
        check(crew.name == "Kiro Crew" && crew.defaultPath == "/Applications/KiroCrew.app", "Kiro Crew default installation")
        check(!crew.accepts(identifier: "com.amazon.kiro"), "Reject a different Kiro product")
        check(!crew.accepts(identifier: "local.kirocrew-route-launcher.fixture"), "Fixture ID is excluded from production")
        check(crew.probeURL == "https://kiro.dev/crew/", "Kiro Crew uses its own probe")
        let crewProbe = ProxyProbe.interpret(CommandResult(status: 0, output: "200 403"), language: .english, kind: crew)
        check(crewProbe.usable && crewProbe.description.contains("kiro.dev"), "Kiro Crew probe reports the destination it checked")
        let shellSocket = TCPConnection(pid: 100, route: "127.0.0.1:55000->127.0.0.1:7890")
        let gatewayIPC = TCPConnection(pid: 101, route: "127.0.0.1:9944->127.0.0.1:55001")
        var snapshot = DiagnosticSnapshot(mainPIDs: [100], configured: true, arguments: "", connections: [shellSocket, gatewayIPC], warnings: [], backendPIDs: [101])
        check(snapshot.report(endpoint: local, probe: crewProbe, language: .chinese, kind: crew).contains("后台代理未确认"), "Shell and gateway IPC sockets alone leave the backend unconfirmed")
        snapshot = DiagnosticSnapshot(mainPIDs: [100], configured: true, arguments: "", connections: [TCPConnection(pid: 101, route: "127.0.0.1:55002->127.0.0.1:7890")], warnings: [], backendPIDs: [101])
        check(snapshot.report(endpoint: local, probe: crewProbe, language: .chinese, kind: crew).contains("观察到后台代理连接"), "Report identifies a backend socket to the configured proxy")
        let remote = try ProxyEndpoint(host: "proxy.example", port: "443", scheme: .https)
        let remoteSockets = [
            TCPConnection(pid: 100, route: "127.0.0.1:55100->203.0.113.10:443"),
            TCPConnection(pid: 101, route: "127.0.0.1:55101->203.0.113.10:443"),
            TCPConnection(pid: 101, route: "127.0.0.1:55102->203.0.113.10:444")
        ]
        let remoteSnapshot = DiagnosticSnapshot(mainPIDs: [100], configured: true, arguments: "", connections: remoteSockets,
                                                warnings: [], backendPIDs: [101], resolvedAuthorities: ["203.0.113.10:443"])
        check(remoteSnapshot.backendConnectionCount(endpoint: remote) == 1, "Kiro Crew counts only its backend socket to the resolved HTTPS proxy endpoint")
        let remoteReport = remoteSnapshot.report(endpoint: remote, probe: crewProbe, language: .chinese, kind: crew)
        check(remoteReport.contains("观察到后台代理连接") && remoteReport.contains("PID 101: 1"), "Kiro Crew report confirms the same resolved backend connection")
        let crewApp = URL(fileURLWithPath: "/Applications/Test Apps/KiroCrew.app")
        let backendRoot = crewApp.path + "/Contents/Resources/backend-dist"
        let gateway = backendRoot + "/kirocrew-backend-arm64/bin/python3.12"
        let packagedEngine = backendRoot + "/kas/0.66.117-node22.23.4"
        let installedEngine = folder.appendingPathComponent("Crew Data/engines/kas/0.66.117-node22.23.4").path
        let foreignGateway = "/Applications/Other.app/Contents/Resources/backend-dist/kirocrew-backend-arm64/bin/python3.12"
        let nodePath = "/node/node-v22.23.4-darwin-arm64/bin/node"
        let serverPath = "/bundle/node_modules/@kiro/agent/dist/server/acp-server.js"
        func kasCommand(_ root: String) -> String {
            root + nodePath + " --experimental-wasm-modules " + root + serverPath + " --transport=stdio --auth=acp-callback"
        }
        let gatewayArgs = " -s -P -m kiro_crew gateway --no-open --port 9944"
        let processes = ProcessRow.parse("""
        100 1 \(crewApp.path)/Contents/MacOS/KiroCrew
        101 100 \(gateway)
        102 101 \(packagedEngine + nodePath)
        103 101 \(installedEngine + nodePath)
        104 100 \(gateway)
        105 101 \(packagedEngine + nodePath)
        106 100 \(installedEngine + nodePath)
        107 100 \(foreignGateway)
        108 100 \(crewApp.path)/Contents/Frameworks/KiroCrew Helper (Renderer).app/Contents/MacOS/KiroCrew Helper (Renderer)
        200 1 \(gateway)
        201 200 \(packagedEngine + nodePath)
        """)
        let family = ProcessRow.family(roots: [100], rows: processes)
        let arguments: [Int32: String] = [
            101: gateway + gatewayArgs, 102: kasCommand(packagedEngine), 103: kasCommand(installedEngine),
            104: gateway + " -s -P -m kiro_crew mcp", 105: packagedEngine + nodePath + " unrelated.js " + packagedEngine + serverPath,
            106: kasCommand(installedEngine), 107: foreignGateway + gatewayArgs,
            200: gateway + gatewayArgs, 201: kasCommand(packagedEngine)
        ]
        let identified = DiagnosticSnapshot.kiroCrewBackendPIDs(app: crewApp, familyRows: processes.filter { family.contains($0.pid) }) { pids in
            pids.compactMap { pid in arguments[pid].map { "\(pid) " + $0 } }.joined(separator: "\n")
        }
        check(identified == [101, 102, 103], "Only the selected desktop gateway and its KAS sessions qualify")
        for (kind, id) in [(ApplicationKind.chatgpt, "com.openai.codex"), (.antigravity, "com.google.antigravity"), (.antigravityIDE, "com.google.antigravity-ide"), (crew, "com.amazon.kiro.crew")] {
            let app = folder.appendingPathComponent(kind.bundleName + ".app")
            let executable = app.appendingPathComponent("Contents/MacOS/Test")
            try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
            let plist: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": kind.bundleName, "CFBundleExecutable": "Test", "CFBundlePackageType": "APPL", "ChromiumBaseVersion": "test"]
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
            let found = try TargetApplication(path: app.path, kind: kind)
            check(found.kind == kind && found.identifier == id, "Recognize exact target identity")
            do { _ = try TargetApplication(path: app.path, kind: kind == .chatgpt ? .antigravity : .chatgpt); fatalError("Cross-app selection accepted") }
            catch is LauncherError { count += 1 }
        }
        check(!ApplicationKind.antigravity.accepts(identifier: "com.lbjlaq.antigravity-tools"), "Reject unrelated Antigravity Tools")
        check(ApplicationKind.antigravityIDE.probeURL != ApplicationKind.chatgpt.probeURL, "Probe target isolation")
        print("PASS: \(count) checks")
    }
}
