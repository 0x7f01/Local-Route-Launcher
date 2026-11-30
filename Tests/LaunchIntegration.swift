import AppKit

@main
enum LaunchIntegration {
    @MainActor
    static func main() async throws {
        let target = try TargetApplication(path: CommandLine.arguments[1])
        let endpoint = try ProxyEndpoint(host: "127.0.0.1", port: "7890")
        let resultURL = KiroCrewFixture(bundle: target.url).directory.appendingPathComponent("launch-result.json")
        let app = try await ApplicationControl.launch(target, endpoint: endpoint)
        defer { if !app.isTerminated { app.terminate() } }
        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: resultURL.path) { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: resultURL)) as! [String: Any]
        let arguments = object["arguments"] as! [String]
        let environment = object["environment"] as! [String: String]
        guard endpoint.launchArguments.allSatisfy(arguments.contains), environment == endpoint.environment else {
            throw LauncherError("Launch Services did not pass arguments/environment correctly")
        }
        guard ApplicationControl.running(target).count == 1 else { throw LauncherError("running app detection") }
        let rejected: Bool
        do {
            _ = try await ApplicationControl.launch(target, endpoint: endpoint)
            rejected = false
        } catch is LauncherError { rejected = true }
        guard rejected else { throw LauncherError("duplicate launch allowed") }
        let snapshot = try DiagnosticSnapshot.collect(target: target, endpoint: endpoint)
        guard snapshot.configured, snapshot.mainPIDs.contains(app.processIdentifier) else {
            throw LauncherError("live diagnostic failed")
        }
        guard app.terminate() else { throw LauncherError("normal termination rejected") }
        for _ in 0..<50 {
            if app.isTerminated { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard app.isTerminated else { throw LauncherError("fixture did not terminate") }
        print("PASS: Launch Services arguments + environment, running detection, duplicate rejection, live diagnostics, graceful stop")
        let kiro = try TargetApplication(path: CommandLine.arguments[2], kind: .kiroCrew)
        try await checkKiro(kiro, reuse: false)
        try await checkKiro(kiro, reuse: true)
    }

    @MainActor
    static func waitFor(_ event: String, seconds: Int = 10, until ready: () -> Bool) async throws {
        for _ in 0..<(seconds * 10) {
            if ready() { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw LauncherError("Fixture timed out waiting for " + event)
    }

    @MainActor
    static func checkKiro(_ target: TargetApplication, reuse: Bool) async throws {
        let fixture = KiroCrewFixture(bundle: target.url)
        let desktopReady = fixture.directory.appendingPathComponent("desktop-ready")
        for file in [fixture.gatewayState, fixture.agentReady, desktopReady] where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        let listener = try FixtureSocket()
        defer { withExtendedLifetime(listener) {} }
        let endpoint = try ProxyEndpoint(host: "127.0.0.1", port: String(listener.port))
        var external: Process?
        defer { if let external, external.isRunning { external.terminate(); external.waitUntilExit() } }
        if reuse {
            var environment = endpoint.environment
            environment["LRL_FIXTURE_EXTERNAL"] = "1"
            let gateway = try fixture.startGateway(environment: environment)
            external = gateway.process
            try String(gateway.port).write(to: fixture.reusePort, atomically: true, encoding: .utf8)
            try await waitFor("external gateway and its agent") {
                FileManager.default.fileExists(atPath: fixture.agentReady.path)
            }
            try checkExternalProxy(gateway.process, endpoint)
        }

        let desktop = try await ApplicationControl.launch(target, endpoint: endpoint)
        defer { if !desktop.isTerminated { desktop.terminate() } }
        try await waitFor("desktop, gateway and agent sockets") {
            [desktopReady, fixture.gatewayState, fixture.agentReady].allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
        }
        let state = try JSONDecoder().decode(FixtureGatewayState.self, from: Data(contentsOf: fixture.gatewayState))
        let snapshot = try DiagnosticSnapshot.collect(target: target, endpoint: endpoint)
        let proxies = Set(snapshot.connections.filter { endpoint.matches(remote: $0.remote) }.map(\.pid))
        guard snapshot.configured, snapshot.mainPIDs == [desktop.processIdentifier], proxies.contains(desktop.processIdentifier) else {
            throw LauncherError("Expected proxy arguments and an active desktop-only proxy socket")
        }
        if reuse {
            guard external?.processIdentifier == state.gateway, snapshot.backendPIDs.isEmpty,
                  proxies == [desktop.processIdentifier] else { throw LauncherError("Reused gateway attributed to desktop") }
        } else {
            guard snapshot.backendPIDs == [state.gateway, state.agent], proxies.contains(state.agent),
                  !proxies.contains(state.gateway) else { throw LauncherError("Fresh KAS proxy connection was not attributed to its gateway tree") }
        }

        let suite = "local.route-launcher.fixture." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(target.url.path, forKey: target.kind.key("targetPath"))
        defaults.set(endpoint.host, forKey: target.kind.key("proxyHost"))
        defaults.set(String(endpoint.port), forKey: target.kind.key("proxyPort"))
        let model = LauncherModel(defaults: defaults, monitor: false, kind: target.kind)
        guard !model.backendOK, model.backendStatus == model.text("后台代理未确认") else {
            throw LauncherError("Expected unconfirmed backend before the first snapshot")
        }
        model.refresh()
        try await waitFor("live model diagnostics", seconds: 20) { !model.busy }
        let expected = model.text(reuse ? "后台代理未确认" : "观察到后台代理连接")
        guard model.connectionOK, model.backendOK == !reuse, model.backendStatus == expected, model.details.contains(expected) else {
            throw LauncherError("Unexpected backend card: " + model.backendStatus)
        }
        model.stop()
        try await waitFor("normal desktop stop") { !model.busy && desktop.isTerminated }
        guard !model.backendOK, model.backendStatus == model.text("后台代理未确认") else {
            throw LauncherError("Stopping the desktop retained a stale backend confirmation")
        }
        if let external {
            try checkExternalProxy(external, endpoint)
            external.terminate()
            external.waitUntilExit()
        }
        try await waitFor("fixture helpers to exit") { kill(state.gateway, 0) != 0 && kill(state.agent, 0) != 0 }
        print(reuse ? "PASS: external gateway survives desktop stop and its proxy traffic remains unconfirmed"
                    : "PASS: newly launched gateway and KAS proxy traffic recognized")
    }

    static func checkExternalProxy(_ process: Process, _ endpoint: ProxyEndpoint) throws {
        let sockets = try Commands.run("/usr/sbin/lsof", ["-nP", "-a", "-p", String(process.processIdentifier), "-iTCP", "-sTCP:ESTABLISHED", "-F", "pn"])
        guard process.isRunning, TCPConnection.parse(sockets.output).contains(where: { $0.pid == process.processIdentifier && endpoint.matches(remote: $0.remote) }) else {
            throw LauncherError("External fixture gateway must remain connected to the selected proxy")
        }
    }
}
