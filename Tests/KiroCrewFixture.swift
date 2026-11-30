import Foundation
import Darwin

/// Loopback-only socket. The listener stays bound while its descriptor is passed
/// to the gateway, so parallel test runs never race to claim the selected port.
struct FixtureSocket {
    let handle: FileHandle
    let port: Int

    init(connectTo destination: Int? = nil) throws {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = UInt16(destination ?? 0).bigEndian
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var length = socklen_t(address.sin_len)
        let status = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                if destination != nil { return Darwin.connect(fd, $0, length) }
                guard bind(fd, $0, length) == 0, listen(fd, 16) == 0 else { return -1 }
                return getsockname(fd, $0, &length)
            }
        }
        guard status == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        port = Int(UInt16(bigEndian: address.sin_port))
    }
}

struct FixtureGatewayState: Codable {
    let gateway: Int32
    let agent: Int32
}

struct KiroCrewFixture {
    let bundle: URL
    var directory: URL {
        URL(fileURLWithPath: Bundle(url: bundle)!.object(forInfoDictionaryKey: "FixtureDirectory") as! String)
    }
    var reusePort: URL { directory.appendingPathComponent("reuse-port") }
    var gatewayState: URL { directory.appendingPathComponent("gateway.json") }
    var agentReady: URL { directory.appendingPathComponent("agent-ready") }
    var gateway: URL {
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x64"
        #endif
        return bundle.appendingPathComponent("Contents/Resources/backend-dist/kirocrew-backend-\(arch)/bin/python3.12")
    }
    private var kas: URL { bundle.appendingPathComponent("Contents/Resources/backend-dist/kas/0.66.117-node22.23.4") }
    // The universal package includes both CPUs in this arm64-named binary.
    var node: URL { kas.appendingPathComponent("node/node-v22.23.4-darwin-arm64/bin/node") }
    var script: URL { kas.appendingPathComponent("bundle/node_modules/@kiro/agent/dist/server/acp-server.js") }

    func startGateway(environment: [String: String]) throws -> (process: Process, port: Int) {
        let listener = try FixtureSocket()
        let process = Process()
        process.executableURL = gateway
        process.arguments = ["-s", "-P", "-m", "kiro_crew", "gateway", "--no-open", "--port", String(listener.port)]
        process.environment = environment.merging(["LRL_FIXTURE_BUNDLE": bundle.path]) { _, new in new }
        process.standardInput = listener.handle
        try process.run()
        return (process, listener.port)
    }
}
