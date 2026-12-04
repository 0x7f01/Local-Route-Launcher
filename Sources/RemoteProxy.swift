import CryptoKit
import Darwin
import Foundation
import Security

enum RemoteCopy {
    static func text(_ language: AppLanguage, _ chinese: String, _ english: String) -> String {
        language == .chinese || language == .traditionalChinese ? chinese : english
    }
}

enum RemoteProxyError: Error {
    case invalidConnection, invalidConfiguration, hostKeyUnavailable, hostKeyChanged, credentials, timeout, connection
    case missingResource, deployment(String), rolledBack(String), proxyFailed, recoveryRequired, alreadyConfigured, passwordUnavailable

    func message(_ language: AppLanguage) -> String {
        let copy: (String, String)
        switch self {
        case .invalidConnection: copy = ("请检查服务器地址、SSH 端口、用户名和登录方式。", "Check the server address, SSH port, username and authentication method.")
        case .invalidConfiguration: copy = ("请检查代理域名或 IP、不同的端口和允许来源 IP / CIDR。", "Check the proxy identity, distinct ports and allowed source IP / CIDR.")
        case .hostKeyUnavailable: copy = ("未能读取服务器的 SSH ED25519 指纹。请检查地址、端口和 SSH 服务。", "Unable to read the server's SSH ED25519 fingerprint. Check its address, port and SSH service.")
        case .hostKeyChanged: copy = ("服务器指纹已经变化。请通过云厂商控制台核对，确认服务器身份后重新操作。", "The server fingerprint changed. Verify the server identity through your provider before continuing.")
        case .credentials: copy = ("SSH 认证失败。请检查密码、私钥或 SSH agent。", "SSH authentication failed. Check the password, private key or SSH agent.")
        case .timeout: copy = ("SSH 操作超时。请检查服务器和网络状态。", "The SSH operation timed out. Check the server and network.")
        case .connection: copy = ("SSH 连接失败。请检查网络和服务器的访问规则。", "SSH connection failed. Check network access and the server firewall.")
        case .missingResource: copy = ("缺少 GOST 部署组件。请重新安装启动器。", "The GOST deployment resource is missing. Reinstall the launcher.")
        case .proxyFailed: copy = ("代理转发验证失败。服务器已回滚本次变更。请检查证书、云安全组和允许来源后重试。", "Proxy forwarding verification failed. The server rolled back the change. Check the certificate, cloud firewall and allowed source before retrying.")
        case .recoveryRequired: copy = ("无法确认远程操作结果。请恢复 SSH 连接后检查服务；未提交的安装会尝试在服务器端自动回滚。", "The remote operation could not be confirmed. Reconnect to inspect the service. An uncommitted installation attempts an automatic server-side rollback.")
        case .alreadyConfigured: copy = ("这台服务器已添加。请在远程代理页面管理。", "This server is already configured. Manage it on the Remote Proxy page.")
        case .passwordUnavailable: copy = ("无法读取已保存的 SSH 密码，请重新输入登录凭据。", "The saved SSH password is unavailable. Enter your SSH credentials again.")
        case .rolledBack(let stage):
            return RemoteProxyError.deployment(stage).message(language) + RemoteCopy.text(language,
                "已撤销本次代理服务和访问规则。", " The server rolled back this change.")
        case .deployment(let stage):
            switch stage {
            case "system", "architecture": copy = ("需要 Ubuntu 24.04 LTS 和 systemd（x86_64 或 arm64）。", "Ubuntu 24.04 LTS with systemd is required (x86_64 or arm64).")
            case "permission": copy = ("部署需要 root 或 sudo 权限。请检查 sudo 密码和权限。", "Deployment requires root or sudo access. Check the sudo password and permissions.")
            case "port": copy = ("HTTPS、SOCKS5 或证书验证端口 80 已占用。请检查服务器端口。", "The HTTPS, SOCKS5 or certificate challenge port 80 is in use. Check the server ports.")
            case "certificate": copy = ("证书签发失败。请检查域名解析、公网 IP、Certbot 和公网 TCP 80。", "Certificate issuance failed. Check DNS, the public IP, Certbot and public TCP port 80.")
            case "busy": copy = ("服务器正在处理另一项操作，请稍后检查状态。", "Another operation is in progress. Check the server again shortly.")
            case "version-changed", "version-unreadable": copy = ("服务器版本或可安装版本已变化。请重新检查 GOST 更新。", "The installed or supported version has changed. Check for GOST updates again.")
            case "connection": copy = ("SSH 连接在操作期间中断。", "The SSH connection was interrupted during the operation.")
            case "download": copy = ("下载 GOST 或校验文件失败。请检查服务器能否访问 GitHub。", "GOST download or checksum verification failed. Check access to GitHub from the server.")
            case "firewall": copy = ("服务器无法应用专用访问规则。请检查 nftables 和允许来源。", "The server could not apply the dedicated rules. Check nftables and the allowed source.")
            case "absent", "ownership", "managed": copy = ("服务器上的 GOST 管理状态不符合本次操作。请检查已有服务。", "The server's managed GOST state does not match this operation. Check existing services.")
            default: copy = ("GOST 操作失败。请检查服务器状态后重试。", "The GOST operation failed. Check the server status and retry.")
            }
        }
        return RemoteCopy.text(language, copy.0, copy.1)
    }
}

enum RemoteAuthentication: String, CaseIterable, Identifiable, Codable, Sendable {
    case password, agent, keyFile
    var id: Self { self }
}

struct RemoteSSHCredentials {
    var method: RemoteAuthentication = .password
    var password = ""
    var keyPath = ""
    var sudoPassword = ""

    func validate() throws {
        guard [password, sudoPassword].allSatisfy({ !$0.contains("\n") && !$0.contains("\r") && !$0.contains("\0") && $0.utf8.count < 4_000 }),
              method != .password || !password.isEmpty,
              method != .keyFile || (keyPath.hasPrefix("/") && FileManager.default.isReadableFile(atPath: keyPath))
        else { throw RemoteProxyError.invalidConnection }
    }
}

// Keep the login method and local key reference in the profile. Credentials remain separate.
struct RemoteSSHLogin: Codable, Equatable, Sendable {
    let method: RemoteAuthentication
    let keyPath: String?

    init(_ credentials: RemoteSSHCredentials) {
        method = credentials.method
        keyPath = method == .keyFile ? credentials.keyPath : nil
    }

    func promptCredentials(sudoPassword: String) -> RemoteSSHCredentials {
        RemoteSSHCredentials(method: method, keyPath: keyPath ?? "", sudoPassword: sudoPassword)
    }

    func resolve(for id: UUID, sudoPassword: String) throws -> RemoteSSHCredentials {
        var login = promptCredentials(sudoPassword: sudoPassword)
        if method == .password { login.password = try RemotePasswordStore.load(for: id) }
        return login
    }
}

enum RemotePasswordStore {
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.chatgpt-proxy-launcher.ssh",
         kSecAttrAccount as String: id.uuidString]
    }

    static func save(_ password: String, for id: UUID) -> Bool {
        var item = query(id)
        let data = Data(password.utf8)
        item[kSecValueData as String] = data
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecDuplicateItem else { return status == errSecSuccess }
        return SecItemUpdate(query(id) as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
    }

    static func load(for id: UUID) throws -> String {
        var request = query(id)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let password = String(data: data, encoding: .utf8), !password.isEmpty
        else { throw RemoteProxyError.passwordUnavailable }
        return password
    }

    @discardableResult static func remove(for id: UUID) -> Bool {
        let status = SecItemDelete(query(id) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

struct RemoteHostKey: Codable, Equatable {
    let encoded: String

    init(_ raw: String) throws {
        guard let data = Data(base64Encoded: raw),
              data.count == 51,
              data.prefix(19) == Data([0, 0, 0, 11] + Array("ssh-ed25519".utf8) + [0, 0, 0, 32])
        else { throw RemoteProxyError.hostKeyUnavailable }
        encoded = data.base64EncodedString()
    }

    var fingerprint: String {
        let digest = SHA256.hash(data: Data(base64Encoded: encoded) ?? Data())
        return "SHA256:" + Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: "")
    }

    static func scanned(_ result: CommandResult, host: String) throws -> Self {
        let found = Set(result.output.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count == 3, fields[0] == host, fields[1] == "ssh-ed25519" else { return nil }
            return String(fields[2])
        })
        guard result.status == 0, found.count == 1, let key = found.first else { throw RemoteProxyError.hostKeyUnavailable }
        return try Self(key)
    }
}

struct RemoteSSHAddress: Codable, Equatable {
    let host: String
    let port: Int
    let user: String

    init(host: String, port: String, user: String) throws {
        let endpoint = try ProxyEndpoint(host: host, port: port)
        let user = user.trimmingCharacters(in: .whitespacesAndNewlines)
        guard user.range(of: #"^[A-Za-z_][A-Za-z0-9_.-]{0,63}$"#, options: .regularExpression) != nil else {
            throw RemoteProxyError.invalidConnection
        }
        self.host = endpoint.host
        self.port = endpoint.port
        self.user = user
    }

    var knownHostsLabel: String { port == 22 ? host : "[\(host)]:\(port)" }
    var keyscanLabel: String { knownHostsLabel }
}

struct RemoteProxySettings: Codable, Equatable {
    let endpoint: ProxyEndpoint
    let allow: String
    let socksPort: Int?
    let useIPCertificate: Bool

    init(host: String, port: String, allow: String, socksPort: String?, useIPCertificate: Bool, sshPort: Int) throws {
        do {
            let endpoint = try ProxyEndpoint(host: host, port: port, scheme: .https)
            let allow = try Self.validSource(allow)
            let socks = try socksPort.map { try ProxyEndpoint(host: "localhost", port: $0).port }
            guard ![80, sshPort].contains(endpoint.port),
                  socks.map({ ![80, sshPort, endpoint.port].contains($0) }) ?? true,
                  useIPCertificate ? Self.ipVersion(endpoint.host) != nil : (Self.ipVersion(endpoint.host) == nil && endpoint.host.contains("."))
            else { throw RemoteProxyError.invalidConfiguration }
            self.endpoint = endpoint
            self.allow = allow
            self.socksPort = socks
            self.useIPCertificate = useIPCertificate
        } catch { throw RemoteProxyError.invalidConfiguration }
    }

    var arguments: [String] {
        [endpoint.host, String(endpoint.port), allow, String(socksPort ?? 0), useIPCertificate ? "ip" : "domain"]
    }

    static func ipVersion(_ address: String) -> Int? {
        var ipv4 = in_addr(), ipv6 = in6_addr()
        if address.withCString({ inet_pton(AF_INET, $0, &ipv4) }) == 1 { return 4 }
        if address.withCString({ inet_pton(AF_INET6, $0, &ipv6) }) == 1 { return 6 }
        return nil
    }

    static func publicIP(_ address: String) -> String? {
        switch ipVersion(address) {
        case 4:
            let octets = address.split(separator: ".").compactMap { UInt8($0) }
            guard octets.count == 4 else { return nil }
            let a = octets[0], b = octets[1], c = octets[2]
            guard (1..<224).contains(a), a != 10, a != 127,
                  !(a == 100 && (64..<128).contains(b)), !(a == 169 && b == 254),
                  !(a == 172 && (16..<32).contains(b)), !(a == 192 && b == 168),
                  !(a == 192 && b == 0 && [0, 2].contains(c)), !(a == 198 && [18, 19].contains(b)),
                  !(a == 198 && b == 51 && c == 100), !(a == 203 && b == 0 && c == 113) else { return nil }
            return address
        case 6:
            var ip = in6_addr()
            _ = address.withCString { inet_pton(AF_INET6, $0, &ip) }
            let bytes = withUnsafeBytes(of: ip) { Array($0) }
            guard bytes[0] & 0xe0 == 0x20, Array(bytes.prefix(4)) != [0x20, 0x01, 0x0d, 0xb8] else { return nil }
            return address
        default: return nil
        }
    }

    static func suggestedIP(for host: String, serverAddress: String?) -> String? {
        if let address = publicIP(host) ?? serverAddress.flatMap(publicIP) { return address }
        guard ipVersion(host) == nil else { return nil }
        var addresses: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, nil, &addresses) == 0, let first = addresses else { return nil }
        defer { freeaddrinfo(first) }
        var current = addresses
        var unique = Set<String>()
        while let entry = current {
            let value = entry.pointee
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(value.ai_addr, value.ai_addrlen, &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0,
               let address = publicIP(String(cString: name)) { unique.insert(address) }
            current = value.ai_next
        }
        return unique.count == 1 ? unique.first : nil
    }

    static func validSource(_ input: String) throws -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard let address = parts.first.map(String.init), let version = ipVersion(address), parts.count <= 2 else {
            throw RemoteProxyError.invalidConfiguration
        }
        let maximum = version == 4 ? 32 : 128
        guard parts.count == 1 || (parts[1].utf8.allSatisfy { (48...57).contains($0) } &&
              Int(parts[1]).map { (1...maximum).contains($0) } == true) else { throw RemoteProxyError.invalidConfiguration }
        return "\(address)/\(parts.count == 2 ? Int(parts[1])! : maximum)"
    }
}

struct RemoteMachineInfo: Codable, Equatable, Sendable {
    enum Architecture: String, Codable, Sendable { case amd64, arm64 }
    let architecture: Architecture
    let vcpus: Int?
    let memoryKiB: Int?
    var configuredMemoryKiB: Int? = nil

    // The remote script emits inventory only after checking the running system.
    var system: String { "Ubuntu 24.04 LTS" }

    func specs(language: AppLanguage) -> String? {
        let cpu = vcpus.map { "\($0) vCPU" }
        // Some guests expose incomplete firmware tables. The configured capacity cannot be lower than MemTotal.
        let configured = configuredMemoryKiB.flatMap { $0 > 0 && $0 >= (memoryKiB ?? 0) ? $0 : nil }
        let memory = (configured ?? memoryKiB).map { kib in
            let gib = Double(kib) / 1_048_576
            let number = gib.formatted(.number.precision(.fractionLength(0...1)).locale(language.locale))
            let source = configured == nil ? RemoteCopy.text(language, "（内核识别）", " (kernel total)") : ""
            return number + " GiB RAM" + source
        }
        let parts = [cpu, memory].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum RemoteGostUpdate: Equatable, Sendable {
    case current, available(String), unsupported(String), unreadable, failed
}

struct RemoteGostCheck: Equatable, Sendable {
    let date: Date
    let outcome: RemoteGostUpdate
}

struct RemoteGostPolicy {
    let version: String
    let checksumsDigest: String

    init?(script: String) {
        func value(_ key: String) -> String? {
            script.split(separator: "\n").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
        }
        guard let version = value("version"), ReleaseVersion(version) != nil, !version.hasPrefix("v"),
              let digest = value("checksums_digest"), digest.count == 64,
              digest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        self.version = version
        checksumsDigest = digest
    }

    static var bundled: Self? { (try? RemoteProxyClient.installerScript()).flatMap { Self(script: $0) } }
}

struct RemoteGostRelease: Sendable {
    private struct Asset: Decodable, Sendable {
        let name: String
        let browser_download_url: String
        let digest: String?
    }
    private struct Payload: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let html_url: String
        let assets: [Asset]
    }
    private static let repository = "https://github.com/go-gost/gost"
    private static let feed = URL(string: "https://api.github.com/repos/go-gost/gost/releases/latest")!
    let version: String
    private let assets: [Asset]

    init(data: Data) throws {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        let tag = payload.tag_name
        guard !payload.draft, !payload.prerelease, tag.hasPrefix("v"), ReleaseVersion(tag) != nil,
              payload.html_url == Self.repository + "/releases/tag/" + tag else { throw URLError(.cannotParseResponse) }
        version = String(tag.dropFirst())
        assets = payload.assets
    }

    func outcome(installed: String?, machine: RemoteMachineInfo?, policy: RemoteGostPolicy?) -> RemoteGostUpdate {
        guard let installed, let current = ReleaseVersion(installed), let latest = ReleaseVersion(version) else { return .unreadable }
        guard current < latest else { return .current }
        guard let machine, let policy, version == policy.version else { return .unsupported(version) }
        let base = Self.repository + "/releases/download/v\(version)/"
        let archive = "gost_\(version)_linux_\(machine.architecture.rawValue).tar.gz"
        guard assets.contains(where: { $0.name == archive && $0.browser_download_url == base + archive }),
              assets.contains(where: { $0.name == "checksums.txt" && $0.browser_download_url == base + $0.name &&
                  ($0.digest == nil || $0.digest == "sha256:" + policy.checksumsDigest) }) else { return .unsupported(version) }
        return .available(version)
    }

    static func fetch() async throws -> Self {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Local-Route-Launcher", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == feed,
              data.count <= 1_048_576 else { throw URLError(.badServerResponse) }
        return try Self(data: data)
    }
}

struct RemoteProxyProfile: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var ssh: RemoteSSHAddress
    var key: RemoteHostKey
    var settings: RemoteProxySettings
    var version: String
    var passwordRemembered: Bool? = nil
    var sshLogin: RemoteSSHLogin? = nil
    var machine: RemoteMachineInfo? = nil

    var preferredMaintenanceLogin: RemoteSSHLogin? {
        if let sshLogin, sshLogin.method != .password || passwordRemembered == true { return sshLogin }
        return passwordRemembered == true ? RemoteSSHLogin(RemoteSSHCredentials()) : nil
    }
}

struct RemoteProxyReply: Sendable {
    var events: [String]
    var version: String? {
        events.first(where: { $0.hasPrefix("version:") })
            .map { String($0.dropFirst("version:".count)) }.flatMap { ReleaseVersion($0) == nil || $0.hasPrefix("v") ? nil : $0 }
    }
    var machine: RemoteMachineInfo? {
        guard let line = events.first(where: { $0.hasPrefix("machine:") }) else { return nil }
        let fields = line.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count == 4 || fields.count == 5,
              let architecture = RemoteMachineInfo.Architecture(rawValue: String(fields[1])) else { return nil }
        func positive(_ field: Substring) -> Int? {
            Int(field).flatMap { $0 > 0 ? $0 : nil }
        }
        return RemoteMachineInfo(architecture: architecture, vcpus: positive(fields[2]), memoryKiB: positive(fields[3]),
                                 configuredMemoryKiB: fields.count == 5 ? positive(fields[4]) : nil)
    }
    var statusKnown: Bool { !events.contains("pending") && (events.contains("running") || events.contains("stopped")) }
    var source: String? {
        events.first(where: { $0.hasPrefix("source:") }).flatMap { try? RemoteProxySettings.validSource(String($0.dropFirst("source:".count))) }
    }
    var serverAddress: String? {
        events.first(where: { $0.hasPrefix("server-address:") }).map { String($0.dropFirst("server-address:".count)) }
    }
}

enum RemoteProxyAction: String { case preflight, deploy, update, access, status, start, stop, restart, uninstall, commit, rollback }

enum RemoteMaintenanceAction: Hashable, Sendable {
    case access, checkUpdate, update(String), start, restart, stop, uninstall, hostKey

    var targetVersion: String? {
        if case let .update(version) = self { return version }
        return nil
    }

    var command: RemoteProxyAction? {
        switch self {
        case .access: return .access
        case .checkUpdate: return .status
        case .update: return .update
        case .start: return .start
        case .restart: return .restart
        case .stop: return .stop
        case .uninstall: return .uninstall
        case .hostKey: return nil
        }
    }

    func title(_ language: AppLanguage) -> String {
        let labels: (String, String)
        switch self {
        case .access: labels = ("修改访问规则", "Change allowed source")
        case .checkUpdate: labels = ("检查 GOST 更新", "Check for GOST updates")
        case .update: labels = ("更新 GOST", "Update GOST")
        case .start: labels = ("启动服务", "Start service")
        case .restart: labels = ("重启服务", "Restart service")
        case .stop: labels = ("停止服务", "Stop service")
        case .uninstall: labels = ("卸载代理", "Uninstall proxy")
        case .hostKey: labels = ("核对主机指纹", "Verify host fingerprint")
        }
        return RemoteCopy.text(language, labels.0, labels.1)
    }

    func description(_ language: AppLanguage) -> String {
        let labels: (String, String)
        switch self {
        case .access: labels = ("将验证新来源能够访问代理，再提交新的规则。", "Verifies access from the new source before committing the rule.")
        case .checkUpdate: labels = ("读取服务器当前版本并检查官方发布。", "Reads the installed version and checks official releases.")
        case .update: labels = ("更新期间代理连接可能短暂中断。安装后将验证服务和代理连通性。", "Proxy connections may briefly drop. The service and proxy are checked after installation.")
        case .start, .restart: labels = ("现有连接可能短暂中断。", "Existing connections may be briefly interrupted.")
        case .stop: labels = ("停止后，使用此代理的应用无法建立新的代理连接。", "Apps using this proxy cannot establish new connections while it is stopped.")
        case .uninstall: labels = ("将移除本项目安装的 GOST 服务和专用访问规则。", "Removes the GOST service and access rules installed by this launcher.")
        case .hostKey: labels = ("在可信渠道核对 ED25519 指纹后，再保存新记录。", "Verify the ED25519 fingerprint through a trusted source before saving it.")
        }
        return RemoteCopy.text(language, labels.0, labels.1)
    }
}

struct RemoteOperationResult: Equatable {
    enum Tone: Equatable { case success, warning, failure }
    let action: RemoteMaintenanceAction
    let tone: Tone
    let title: String
    let detail: String
    let at: Date
    let version: String?
    let versionConfirmed: Bool
    let status: String
    let next: RemoteMaintenanceAction?
}

enum RemoteDeploymentStage: Int, CaseIterable, Sendable {
    case preflight, install, configure, start, verify

    init?(event: String) {
        switch event {
        case "LRL:downloading": self = .install
        case "LRL:certifying": self = .configure
        case "LRL:starting": self = .start
        case "LRL:verify": self = .verify
        default: return nil
        }
    }
}

struct RemoteProxyHealth: Equatable, Sendable {
    let port: Bool
    let tls: Bool
    let forwarding: Bool

    static let verified = Self(port: true, tls: true, forwarding: true)
    static let stopped = Self(port: false, tls: false, forwarding: false)

    static func check(_ endpoint: ProxyEndpoint) -> Self {
        guard let output = try? Commands.run("/usr/bin/curl", ["--disable", "--silent", "--head", "--noproxy", "",
            "--proxy", endpoint.url, "--connect-timeout", "5", "--max-time", "12", "--output", "/dev/null",
            "--write-out", "%{remote_ip}\n%{http_connect}\n%{http_code}", ApplicationKind.chatgpt.probeURL], timeout: 15)
        else { return .stopped }
        return interpret(output)
    }

    static func interpret(_ result: CommandResult) -> Self {
        let fields = result.output.components(separatedBy: "\n")
        guard fields.count == 3 else { return .stopped }
        let connect = Int(fields[1]) ?? 0, response = Int(fields[2]) ?? 0
        return Self(port: !fields[0].isEmpty || connect >= 100, tls: connect >= 100,
                    forwarding: result.status == 0 && connect == 200 && (200...599).contains(response))
    }
}

enum RemoteProxyClient {
    static func installerScript() throws -> String {
        guard let path = Bundle.main.url(forResource: "gost-deploy", withExtension: "sh"),
              let script = try? String(contentsOf: path, encoding: .utf8) else { throw RemoteProxyError.missingResource }
        return script
    }

    static func scan(_ address: RemoteSSHAddress) throws -> RemoteHostKey {
        let result = try Commands.run("/usr/bin/ssh-keyscan", ["-T", "6", "-p", String(address.port), "-t", "ed25519", address.host], timeout: 10)
        return try RemoteHostKey.scanned(result, host: address.keyscanLabel)
    }

    static func observe(_ action: RemoteProxyAction, on profile: RemoteProxyProfile, credentials: RemoteSSHCredentials,
                        expectedVersion: String? = nil) throws -> (RemoteProxyReply, RemoteProxyHealth) {
        let reply: RemoteProxyReply
        if action == .update || action == .access {
            reply = try change(action, profile: profile, credentials: credentials, expectedVersion: expectedVersion)
        } else {
            reply = try perform(action, ssh: profile.ssh, key: profile.key, credentials: credentials)
        }
        let health = reply.statusKnown && reply.events.contains("running") ? RemoteProxyHealth.check(profile.settings.endpoint) : .stopped
        return (reply, health)
    }

    static func commandQuote(_ argument: String) -> String {
        "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func perform(_ action: RemoteProxyAction, ssh: RemoteSSHAddress, key: RemoteHostKey,
                        credentials: RemoteSSHCredentials, token: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(),
                        settings: RemoteProxySettings? = nil, expectedVersion: String? = nil,
                        progress: (@Sendable (RemoteDeploymentStage) -> Void)? = nil) throws -> RemoteProxyReply {
        try credentials.validate()
        let script = try installerScript()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("lrl-ssh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let known = directory.appendingPathComponent("known_hosts")
        try "\(ssh.knownHostsLabel) ssh-ed25519 \(try RemoteHostKey(key.encoded).encoded)\n".write(to: known, atomically: true, encoding: .utf8)
        let args = [
            "-F", "/dev/null", "-T", "-p", String(ssh.port), "-l", ssh.user,
            "-o", "UserKnownHostsFile=\(known.path)", "-o", "GlobalKnownHostsFile=/dev/null",
            "-o", "StrictHostKeyChecking=yes", "-o", "HostKeyAlgorithms=ssh-ed25519",
            "-o", "UpdateHostKeys=no", "-o", "ClearAllForwardings=yes",
            "-o", "ConnectTimeout=8", "-o", "ConnectionAttempts=1", "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=2"
        ]
        var auth: [String]
        switch credentials.method {
        case .agent: auth = ["-o", "BatchMode=yes", "-o", "PreferredAuthentications=publickey"]
        case .keyFile: auth = ["-o", "IdentitiesOnly=yes", "-o", "PreferredAuthentications=publickey", "-i", credentials.keyPath]
        case .password: auth = ["-o", "PreferredAuthentications=password", "-o", "NumberOfPasswordPrompts=1"]
        }
        var environment = ProcessInfo.processInfo.environment
        for variable in ["SSH_ASKPASS", "SSH_ASKPASS_REQUIRE", "LRL_SECRET_FIFO", "DISPLAY"] { environment.removeValue(forKey: variable) }
        environment["LC_ALL"] = "C"
        var fifo: Int32 = -1
        defer { if fifo >= 0 { close(fifo) } }
        if credentials.password.isEmpty || credentials.method == .agent {
            if credentials.method != .agent { auth += ["-o", "BatchMode=yes"] }
        } else {
            let fifoURL = directory.appendingPathComponent("password")
            guard mkfifo(fifoURL.path, 0o600) == 0 else { throw RemoteProxyError.credentials }
            fifo = open(fifoURL.path, O_RDWR | O_NONBLOCK | O_CLOEXEC)
            let data = Data((credentials.password + "\n").utf8)
            let written = data.withUnsafeBytes { write(fifo, $0.baseAddress, $0.count) }
            guard fifo >= 0, written == data.count else { throw RemoteProxyError.credentials }
            let askpass = directory.appendingPathComponent("askpass")
            try """
            #!/bin/sh
            IFS= read -r line < "$LRL_SECRET_FIFO" || exit 1
            printf '%s\\n' "$line"
            """.write(to: askpass, atomically: true, encoding: .utf8)
            guard chmod(askpass.path, 0o700) == 0 else { throw RemoteProxyError.credentials }
            environment["LRL_SECRET_FIFO"] = fifoURL.path
            environment["SSH_ASKPASS"] = askpass.path
            environment["SSH_ASKPASS_REQUIRE"] = "force"
            environment["DISPLAY"] = "lrl"
        }
        let command = (["/bin/bash", "-c", script, "--", action.rawValue, token] + (settings?.arguments ?? []) + (expectedVersion.map { [$0] } ?? []))
            .map(commandQuote).joined(separator: " ")
        let sudo = ssh.user != "root"
        let elevate = sudo ? (credentials.sudoPassword.isEmpty ? "sudo -n -- " : "sudo -S -p '' -- ") : ""
        let printSource = action == .preflight
            ? #"read -r lrl_client lrl_client_port lrl_server lrl_server_port <<EOF"# + "\n" + #"$SSH_CONNECTION"# + "\nEOF\n" + #"printf 'LRL:source:%s\nLRL:server-address:%s\n' "$lrl_client" "$lrl_server"; "#
            : ""
        let result = try Commands.run("/usr/bin/ssh", args + auth + ["--", ssh.host, printSource + elevate + command],
                                      timeout: action == .deploy || action == .update ? 540 : 28, environment: environment,
                                      input: sudo && !credentials.sudoPassword.isEmpty ? Data((credentials.sudoPassword + "\n").utf8) : nil,
                                      onLine: progress.map { report in { line in
                                          if let stage = RemoteDeploymentStage(event: line) { report(stage) }
                                      } })
        let prefix = "LRL:"
        let events = result.output.split(separator: "\n").compactMap { line -> String? in
            guard line.hasPrefix(prefix) else { return nil }
            return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard result.status == 0 else {
            if result.output.contains("REMOTE HOST IDENTIFICATION HAS CHANGED") || result.output.contains("Host key verification failed") { throw RemoteProxyError.hostKeyChanged }
            if result.output.contains("Permission denied") && result.status == 255 { throw RemoteProxyError.credentials }
            if events.contains("recovery-required") { throw RemoteProxyError.recoveryRequired }
            if let error = events.last(where: { $0.hasPrefix("error:") }) {
                let stage = String(error.dropFirst(6))
                throw events.contains("rolled-back") ? RemoteProxyError.rolledBack(stage) : RemoteProxyError.deployment(stage)
            }
            if result.output.contains("sudo:") { throw RemoteProxyError.deployment("permission") }
            if result.status == SIGTERM || result.output.contains("timed out") { throw RemoteProxyError.timeout }
            throw RemoteProxyError.connection
        }
        guard !events.isEmpty else { throw RemoteProxyError.connection }
        return RemoteProxyReply(events: events)
    }

    static func change(_ action: RemoteProxyAction, profile: RemoteProxyProfile, credentials: RemoteSSHCredentials, expectedVersion: String? = nil,
                       progress: (@Sendable (RemoteDeploymentStage) -> Void)? = nil) throws -> RemoteProxyReply {
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        func send(_ action: RemoteProxyAction, settings: RemoteProxySettings? = nil) throws -> RemoteProxyReply {
            try perform(action, ssh: profile.ssh, key: profile.key, credentials: credentials, token: token,
                        settings: settings, expectedVersion: action == .update ? expectedVersion : nil, progress: settings == nil ? nil : progress)
        }
        do {
            let result = try send(action, settings: profile.settings)
            if result.events.contains("up-to-date") { return result }
        }
        catch let error as RemoteProxyError {
            switch error {
            case .connection, .timeout:
                guard (try? send(.rollback).events.contains("rolled-back")) == true else { throw RemoteProxyError.recoveryRequired }
                throw RemoteProxyError.rolledBack("connection")
            default: break
            }
            throw error
        }
        let settings = profile.settings
        guard ProxyProbe.check(settings.endpoint).usable,
              settings.socksPort.map({ ProxyProbe.checkSOCKS(settings.endpoint.host, port: $0) }) ?? true else {
            guard (try? send(.rollback).events.contains("rolled-back")) == true else { throw RemoteProxyError.recoveryRequired }
            throw RemoteProxyError.proxyFailed
        }
        do { return try send(.commit) }
        catch {
            // Commit is idempotent after a lost SSH reply. Never report rollback for a
            // deployment that the server may already have committed.
            do { return try send(.commit) }
            catch { throw RemoteProxyError.recoveryRequired }
        }
    }
}
