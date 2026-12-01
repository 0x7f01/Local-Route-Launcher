import Foundation

@main
enum RemoteProxyTests {
    @MainActor static func main() throws {
        var count = 0
        func check(_ pass: @autoclosure () -> Bool, _ description: String) {
            precondition(pass(), description)
            count += 1
        }
        func rejects(_ work: () throws -> Void) {
            do { try work(); preconditionFailure("Invalid remote input accepted") }
            catch { count += 1 }
        }

        let legacy = try JSONDecoder().decode(ProxyEndpoint.self, from: Data(#"{"host":"localhost","port":7890}"#.utf8))
        check(legacy.url == "http://localhost:7890", "Read a legacy endpoint without a scheme")
        let endpoint = try ProxyEndpoint(host: "Proxy.Example.COM", port: "443", scheme: .https)
        check(endpoint.launchArguments[0] == "--proxy-server=https://proxy.example.com:443", "Chromium receives a TLS proxy")
        check(endpoint.environment["HTTPS_PROXY"] == endpoint.url && endpoint.environment["http_proxy"] == endpoint.url, "Both environment variants use the secured proxy")
        let decoded = try JSONDecoder().decode(ProxyEndpoint.self, from: JSONEncoder().encode(endpoint))
        check(decoded == endpoint, "HTTPS survives persistence")
        let v6 = try ProxyEndpoint(host: "2001:db8::42", port: "443", scheme: .https)
        check(v6.url == "https://[2001:db8::42]:443", "IPv6 uses URL brackets")

        let settings = try RemoteProxySettings(host: "proxy.example.com", port: "443", allow: "192.168.50.24",
                                               socksPort: "1080", useIPCertificate: false, sshPort: 22)
        check(settings.arguments == ["proxy.example.com", "443", "192.168.50.24/32", "1080", "domain"], "Canonical deployment arguments")
        check((try? RemoteProxySettings.validSource("2001:db8::6")) == "2001:db8::6/128", "IPv6 source default mask")
        for invalid in ["", "0.0.0.0/0", "::/0", "192.168.50.24/33", "192.168.50.24/1;exit", "proxy.example.com", "192.168.50.24,192.168.50.16"] {
            rejects { _ = try RemoteProxySettings.validSource(invalid) }
        }
        rejects { _ = try RemoteProxySettings(host: "proxy.example.com", port: "443", allow: "192.168.50.24", socksPort: "443", useIPCertificate: false, sshPort: 22) }
        rejects { _ = try RemoteProxySettings(host: "proxy.example.com", port: "80", allow: "192.168.50.24", socksPort: nil, useIPCertificate: false, sshPort: 22) }
        rejects { _ = try RemoteProxySettings(host: "proxy.example.com", port: "22", allow: "192.168.50.24", socksPort: nil, useIPCertificate: false, sshPort: 22) }
        rejects { _ = try RemoteProxySettings(host: "proxy.example.com", port: "443", allow: "192.168.50.24", socksPort: nil, useIPCertificate: true, sshPort: 22) }
        rejects { _ = try RemoteSSHAddress(host: "ssh.example.com", port: "22", user: "root;id") }

        let ssh = try RemoteSSHAddress(host: "ssh.example.com", port: "2222", user: "ubuntu")
        check(ssh.knownHostsLabel == "[ssh.example.com]:2222", "Non-default ports use a scoped SSH pin")
        let raw = Data([0, 0, 0, 11] + Array("ssh-ed25519".utf8) + [0, 0, 0, 32] + Array(repeating: 1, count: 32)).base64EncodedString()
        let scan = CommandResult(status: 0, output: "# ssh\n[ssh.example.com]:2222 ssh-ed25519 \(raw)\n")
        let key = try RemoteHostKey.scanned(scan, host: ssh.knownHostsLabel)
        check(key.fingerprint.hasPrefix("SHA256:") && key.fingerprint.count == 50, "OpenSSH-compatible fingerprint")
        rejects { _ = try RemoteHostKey.scanned(scan, host: "other.example.com") }
        rejects { _ = try RemoteHostKey.scanned(CommandResult(status: 0, output: "# ssh\nssh.example.com ssh-ed25519 invalid\n"), host: "ssh.example.com") }
        check(RemoteProxyClient.commandQuote("o'ne") == "'o'\\''ne'", "Remote command arguments use literal POSIX quoting")
        let sample = try Commands.run("/usr/bin/printf", ["%s", "result"])
        check(sample.status == 0 && sample.output == "result", "Command stdout remains isolated")
        let stream = try Commands.run("/bin/cat", [], input: Data("stdin\n".utf8))
        check(stream.status == 0 && stream.output == "stdin\n", "Optional command stdin works without arguments")

        var lines: [String] = []
        let streamed = try Commands.run("/usr/bin/printf", ["first\nLRL:starting\nlast"], onLine: { lines.append($0) })
        check(streamed.output == "first\nLRL:starting\nlast", "Process streaming preserves command output")
        check(lines == ["first", "LRL:starting", "last"], "Streaming handles full lines and a final unterminated line")
        check(RemoteDeploymentStage(event: "LRL:certifying") == .configure && RemoteDeploymentStage(event: "LRL:verify") == .verify,
              "Deployment step follows server events")
        check(RemoteDeploymentStage(event: "unrelated output") == nil, "Exclude non-protocol deployment output")
        check(RemoteProxyHealth.interpret(.init(status: 0, output: "192.168.50.18\n200\n403")) == .verified, "A verified tunnel can reach a rejecting website")
        check(RemoteProxyHealth.interpret(.init(status: 56, output: "192.168.50.18\n403\n000")) == .init(port: true, tls: true, forwarding: false),
              "A denied CONNECT can still use a valid TLS connection to the proxy")
        check(RemoteProxyHealth.interpret(.init(status: 60, output: "192.168.50.18\n000\n000")) == .init(port: true, tls: false, forwarding: false),
              "A TCP connection is insufficient to verify TLS")

        let suite = "RemoteProxyTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LauncherStore(defaults: defaults, monitor: false, previewVersion: "dev")
        let first = store.current
        first.host = "localhost"
        first.port = "8123"
        first.save()
        let profile = RemoteProxyProfile(id: UUID(), name: "Test proxy", ssh: ssh, key: key, settings: settings, version: "3.3.3")
        store.putRemote(profile)
        first.setRemote(profile)
        first.save()
        check(first.endpointLabel == endpoint.url, "Selected managed HTTPS route")
        check(store.models[.antigravity]?.endpointLabel == "127.0.0.1:7890", "Remote binding is per-app")
        let restored = LauncherStore(defaults: defaults, monitor: false, previewVersion: "dev")
        check(restored.current.remoteSelection == profile.id && restored.current.endpointLabel == endpoint.url, "Remote assignment reloads")
        restored.current.setRemote(nil)
        check(restored.current.endpointLabel == "localhost:8123", "Unbind restores saved manual proxy")
        check(restored.remoteUsers(profile).isEmpty, "Unbound profiles are eligible for removal")
        restored.current.setRemote(profile)
        check(restored.remoteUsers(profile) == [.chatgpt], "Uninstall identifies assigned users")
        restored.removeRemote(profile)
        check(restored.remoteProfiles.isEmpty, "Removing a profile updates the list")
        check(restored.current.remoteProfile == nil && restored.current.remoteSelection == profile.id && restored.current.isError,
              "Uninstall invalidates the selected remote without silently switching routes")
        let afterUninstall = LauncherStore(defaults: defaults, monitor: false, previewVersion: "dev")
        check(afterUninstall.current.remoteProfile == nil && afterUninstall.current.remoteSelection == profile.id,
              "Missing proxy stays selected after restart until the user chooses another")
        var remembered = profile
        remembered.passwordRemembered = true
        let encoded = try JSONEncoder().encode(remembered)
        let roundTrip = try JSONDecoder().decode(RemoteProxyProfile.self, from: encoded)
        check(roundTrip.passwordRemembered == true, "Only the remembered-credential indicator persists in the profile")
        let legacyData = try JSONEncoder().encode(profile)
        let oldProfile = try JSONDecoder().decode(RemoteProxyProfile.self, from: legacyData)
        check(oldProfile.passwordRemembered == nil, "Legacy profiles have no remembered credential")
        check(oldProfile.preferredMaintenanceLogin == nil, "Profiles without a login preference request credentials")
        check(roundTrip.preferredMaintenanceLogin?.method == .password, "Previously remembered passwords still supply the default login")
        var keySetup = profile
        keySetup.sshLogin = RemoteSSHLogin(RemoteSSHCredentials(method: .keyFile, password: "example-passphrase",
                                                               keyPath: "/tmp/lrl-test-key", sudoPassword: "example-sudo"))
        let keyData = try JSONEncoder().encode(keySetup)
        let keyProfile = try JSONDecoder().decode(RemoteProxyProfile.self, from: keyData)
        let keyLogin = try keyProfile.preferredMaintenanceLogin?.resolve(for: profile.id, sudoPassword: "")
        check(keyLogin?.method == .keyFile && keyLogin?.keyPath == "/tmp/lrl-test-key" && keyLogin?.password.isEmpty == true,
              "Maintenance can reuse a configured key file without retaining its passphrase")
        let serialized = String(decoding: keyData, as: UTF8.self)
        check(!serialized.contains("example-passphrase") && !serialized.contains("example-sudo"), "Key and sudo credentials stay out of saved profiles")
        keySetup.sshLogin = RemoteSSHLogin(RemoteSSHCredentials(method: .agent))
        check(keySetup.preferredMaintenanceLogin?.method == .agent, "Maintenance can reuse the configured system SSH agent")
        check(RemoteProxySettings.suggestedIP(for: "8.8.8.8", serverAddress: "127.0.0.1") == "8.8.8.8", "Prefer the known public SSH address")
        check(RemoteProxySettings.suggestedIP(for: "192.168.50.18", serverAddress: "192.168.50.24") == nil,
              "Private screenshot addresses are not suggested as public certificate addresses")
        check(RemoteProxySettings.suggestedIP(for: "vps.example.com", serverAddress: "2606:4700::1111") == "2606:4700::1111",
              "Use a public address reported by the verified SSH server")
        check(RemoteProxySettings.suggestedIP(for: "127.0.0.1", serverAddress: "127.0.0.1") == nil, "Non-public SSH address needs a manually supplied certificate identity")
        let inventory = RemoteProxyReply(events: ["machine:amd64:2:1650000:2097152", "version:3.3.2", "running"])
        check(inventory.machine?.system == "Ubuntu 24.04 LTS" && inventory.machine?.specs(language: .english) == "2 vCPU · 2 GiB RAM",
              "Prefer configured firmware memory over the smaller kernel total")
        let legacyMachine = RemoteProxyReply(events: ["machine:amd64:2:1650000"]).machine
        check(legacyMachine?.specs(language: .english) == "2 vCPU · 1.6 GiB RAM (kernel total)", "Legacy memory remains labeled as the kernel total")
        let inconsistent = RemoteProxyReply(events: ["machine:amd64:2:1650000:1048576"]).machine
        check(inconsistent?.specs(language: .english) == legacyMachine?.specs(language: .english), "Incomplete firmware size cannot replace the kernel total")
        check(inventory.version == "3.3.2" && inventory.statusKnown, "Confirmed server status includes the installed version")
        check(!RemoteProxyReply(events: ["running", "pending"]).statusKnown && !RemoteProxyReply(events: ["service-unknown"]).statusKnown,
              "Pending or unavailable server status is not presented as confirmed")
        check(RemoteProxyReply(events: ["machine:arm64:0:", "version:bad"]).machine?.specs(language: .english) == nil, "Missing hardware measurements stay unknown")
        let digest = String(repeating: "a", count: 64)
        let policy = RemoteGostPolicy(script: "version=3.3.3\nchecksums_digest=\(digest)\n")!
        func release(_ version: String, arch: String = "amd64", assetDigest: String? = nil, prerelease: Bool = false) throws -> RemoteGostRelease {
            let root = "https://github.com/go-gost/gost/releases"
            let base = root + "/download/v\(version)/"
            let package = "gost_\(version)_linux_\(arch).tar.gz"
            return try RemoteGostRelease(data: JSONSerialization.data(withJSONObject: [
                "tag_name": "v\(version)", "html_url": root + "/tag/v\(version)", "draft": false, "prerelease": prerelease,
                "assets": [["name": package, "browser_download_url": base + package],
                           ["name": "checksums.txt", "browser_download_url": base + "checksums.txt", "digest": "sha256:" + (assetDigest ?? digest)]]
            ]))
        }
        let latest = try release("3.3.3")
        check(latest.outcome(installed: inventory.version, machine: inventory.machine, policy: policy) == .available("3.3.3"), "Verified compatible GOST release is installable")
        check(latest.outcome(installed: "3.3.3", machine: inventory.machine, policy: policy) == .current, "Current GOST version has no update badge")
        check(latest.outcome(installed: "3.3.10", machine: inventory.machine, policy: policy) == .current, "Numeric comparison never offers a downgrade")
        check(latest.outcome(installed: nil, machine: inventory.machine, policy: policy) == .unreadable, "An unknown installed version cannot yield an upgrade")
        let otherArch = try release("3.3.3", arch: "arm64")
        check(otherArch.outcome(installed: inventory.version, machine: inventory.machine, policy: policy) == .unsupported("3.3.3"), "Wrong-architecture asset is unavailable")
        let unsupported = try release("3.3.4")
        check(unsupported.outcome(installed: inventory.version, machine: inventory.machine, policy: policy) == .unsupported("3.3.4"), "Published but unpinned release has no install action")
        let changed = try release("3.3.3", assetDigest: String(repeating: "b", count: 64))
        check(changed.outcome(installed: inventory.version, machine: inventory.machine, policy: policy) == .unsupported("3.3.3"), "Changed published checksums cannot authorize an update")
        rejects { _ = try release("3.3.3", prerelease: true) }
        print("PASS: \(count) remote proxy checks")
    }
}
