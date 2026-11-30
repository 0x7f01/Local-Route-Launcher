import AppKit

private func waitForParent() {
    let parent = getppid()
    for _ in 0..<450 {
        guard parent != 1, getppid() == parent else { return }
        usleep(100_000)
    }
}

@main
enum LaunchFixture {
    @MainActor
    static func main() throws {
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["LRL_FIXTURE_BUNDLE"] {
            let fixture = KiroCrewFixture(bundle: URL(fileURLWithPath: path))
            guard let url = environment["HTTPS_PROXY"].flatMap(URL.init(string:)),
                  url.host == "127.0.0.1", let port = url.port else { exit(2) }
            if CommandLine.arguments.contains("gateway") {
                // A fresh gateway talks to its agent over stdio. Only that agent
                // opens the proxy connection; the reused gateway also has its own.
                let proxySocket = try environment["LRL_FIXTURE_EXTERNAL"] == "1" ? FixtureSocket(connectTo: port) : nil
                let agent = Process()
                agent.executableURL = fixture.node
                agent.arguments = ["--experimental-wasm-modules", fixture.script.path, "--transport=stdio", "--auth=acp-callback"]
                try agent.run()
                let state = FixtureGatewayState(gateway: getpid(), agent: agent.processIdentifier)
                try JSONEncoder().encode(state).write(to: fixture.gatewayState, options: .atomic)
                withExtendedLifetime(proxySocket) { waitForParent() }
                if agent.isRunning { agent.terminate(); agent.waitUntilExit() }
            } else {
                let proxySocket = try FixtureSocket(connectTo: port)
                try Data().write(to: fixture.agentReady, options: .atomic)
                withExtendedLifetime(proxySocket) { waitForParent() }
            }
            exit(0)
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let bundle = Bundle.main.bundleURL
        let fixture = KiroCrewFixture(bundle: bundle)
        let selected = environment.filter {
            ["HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy", "NODE_USE_ENV_PROXY"].contains($0.key)
        }
        var sockets: [FixtureSocket] = []
        if Bundle.main.bundleIdentifier == "local.kirocrew-route-launcher.fixture" {
            let gatewayPort: Int
            if let stored = try? String(contentsOf: fixture.reusePort), let port = Int(stored) {
                gatewayPort = port
            } else {
                gatewayPort = try fixture.startGateway(environment: environment).port
            }
            sockets.append(try FixtureSocket(connectTo: gatewayPort))
            // This desktop connection alone must never count as a backend connection.
            if let url = selected["HTTPS_PROXY"].flatMap(URL.init(string:)), let port = url.port, url.host == "127.0.0.1" {
                sockets.append(try FixtureSocket(connectTo: port))
            }
            try Data().write(to: fixture.directory.appendingPathComponent("desktop-ready"), options: .atomic)
        } else {
            let data = try JSONSerialization.data(withJSONObject: ["arguments": CommandLine.arguments, "environment": selected])
            try data.write(to: fixture.directory.appendingPathComponent("launch-result.json"), options: .atomic)
        }
        Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { _ in app.terminate(nil) }
        withExtendedLifetime(sockets) { app.run() }
    }
}
