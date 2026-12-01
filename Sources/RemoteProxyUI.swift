import AppKit
import SwiftUI

// Use the property wrapper directly for macOS 13 compatibility.
typealias RemoteViewState<Value> = SwiftUI.State<Value>

enum RemoteDialogRoute: Hashable {
    case wizard, assignment(UUID), health(UUID), manage(UUID), operation(UUID, RemoteMaintenanceAction), result(UUID), report(ApplicationKind)
}

enum RemoteTone {
    case neutral, good, warn, bad

    var ink: Color {
        switch self {
        case .neutral: return Palette.muted
        case .good: return Palette.accent
        case .warn: return Palette.amber
        case .bad: return Palette.red
        }
    }

    var fill: Color {
        switch self {
        case .neutral: return Palette.field
        case .good: return Palette.selected
        case .warn: return Palette.warning
        case .bad: return Palette.error
        }
    }
}

struct RemoteButtonStyle: ButtonStyle {
    enum Kind { case secondary, primary, link, danger, destructive, selected }
    var kind: Kind = .secondary
    var compact = false
    var expand = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let fill = kind == .destructive ? Color(red: 0.62, green: 0.24, blue: 0.25) : kind == .primary ? Palette.action : kind == .link ? .clear : kind == .selected ? Palette.selected : kind == .danger ? Palette.error : Palette.field
        let ink = kind == .primary || kind == .destructive ? .white : kind == .link ? Palette.link : kind == .danger ? Palette.red : kind == .selected ? Palette.accent : Palette.ink
        let line = kind == .link || kind == .primary || kind == .destructive ? .clear : kind == .selected ? Palette.accent : kind == .danger ? Palette.red.opacity(0.35) : Palette.border
        configuration.label
            .font(.system(size: compact ? 11 : 13, weight: .semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, kind == .link ? 5 : compact ? 8 : 11)
            .frame(minHeight: compact ? (kind == .link ? 25 : 28) : 33)
            .frame(maxWidth: expand ? .infinity : nil)
            .background(fill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(line))
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.46)
    }
}

struct RemoteGlyph: View {
    let name: String
    var size: CGFloat = 17

    var body: some View {
        let outline = GlyphPath(name: name)
        if outline.supported {
            if name == "play.fill" || name == "stop.fill" { outline.fill().frame(width: size, height: size) }
            else { outline.stroke(style: StrokeStyle(lineWidth: size * 1.65 / 24, lineCap: .round, lineJoin: .round)).frame(width: size, height: size) }
        } else {
            Image(systemName: name).font(.system(size: size)).frame(width: size, height: size)
        }
    }
}

private struct GlyphPath: Shape {
    let name: String
    var supported: Bool {
        ["server.rack", "plus", "arrow.right", "checkmark", "play.fill", "stop.fill", "macwindow",
         "sparkles", "chevron.left.forwardslash.chevron.right", "bubble.left.and.bubble.right",
         "slider.horizontal.3", "waveform.path.ecg"].contains(name)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ points: [(CGFloat, CGFloat)], close: Bool = false) {
            guard let first = points.first else { return }
            path.move(to: CGPoint(x: first.0, y: first.1))
            for point in points.dropFirst() { path.addLine(to: CGPoint(x: point.0, y: point.1)) }
            if close { path.closeSubpath() }
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat = 2) {
            path.addRoundedRect(in: CGRect(x: x, y: y, width: width, height: height), cornerSize: CGSize(width: radius, height: radius))
        }
        switch name {
        case "server.rack":
            box(3, 3, 18, 8); box(3, 13, 18, 8)
            line([(7, 7), (7.1, 7)]); line([(11, 7), (17, 7)])
            line([(7, 17), (7.1, 17)]); line([(11, 17), (17, 17)])
        case "plus": line([(12, 5), (12, 19)]); line([(5, 12), (19, 12)])
        case "arrow.right": line([(4, 12), (19, 12)]); line([(13, 6), (19, 12), (13, 18)])
        case "checkmark": line([(5, 12), (9, 16), (19, 6)])
        case "play.fill": line([(8, 5), (8, 19), (20, 12)], close: true)
        case "stop.fill": box(6, 6, 12, 12, radius: 1)
        case "macwindow": box(3, 6, 18, 12)
        case "sparkles":
            line([(11, 3), (12.8, 8.2), (18, 10), (12.8, 11.8), (11, 17), (9.2, 11.8), (4, 10), (9.2, 8.2)], close: true)
            line([(19, 13), (19, 19)]); line([(16, 16), (22, 16)])
            line([(4, 18), (4, 21)]); line([(2.5, 19.5), (5.5, 19.5)])
        case "chevron.left.forwardslash.chevron.right":
            line([(8, 6), (2, 12), (8, 18)]); line([(16, 6), (22, 12), (16, 18)]); line([(15, 3), (9, 21)])
        case "bubble.left.and.bubble.right":
            line([(16, 13), (16, 6), (14, 4), (6, 4), (4, 6), (4, 18), (8, 15), (14, 15), (16, 13)], close: true)
            line([(17, 8), (18, 8), (20, 10), (20, 20), (17, 18), (12, 18)])
        case "slider.horizontal.3":
            line([(4, 7), (9, 7)]); line([(13, 7), (20, 7)])
            line([(4, 12), (13, 12)]); line([(17, 12), (20, 12)])
            line([(4, 17), (7, 17)]); line([(11, 17), (20, 17)])
            for (x, y) in [(11.0, 7.0), (15.0, 12.0), (9.0, 17.0)] {
                path.addEllipse(in: CGRect(x: x - 2, y: y - 2, width: 4, height: 4))
            }
        case "waveform.path.ecg": line([(2, 12), (6, 12), (9, 5), (13, 19), (16, 12), (22, 12)])
        default: break
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

struct RemoteButton: View {
    let title: String
    let icon: String?
    let kind: RemoteButtonStyle.Kind
    let action: () -> Void

    init(_ title: String, icon: String? = nil, kind: RemoteButtonStyle.Kind = .secondary, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.kind = kind; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { RemoteGlyph(name: icon, size: 14) }
                Text(title)
            }.fixedSize(horizontal: true, vertical: false)
        }.buttonStyle(RemoteButtonStyle(kind: kind))
    }
}

struct RemoteChip: View {
    let title: String
    var tone: RemoteTone = .neutral

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(tone.ink).frame(width: 6, height: 6)
            Text(title).font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(tone.ink)
        .padding(.horizontal, 8).padding(.vertical, 3).frame(minHeight: 21.5)
        .background(tone == .neutral ? Palette.tile : tone.fill, in: Capsule())
    }
}

struct RemoteTile: View {
    let label: String
    let value: String
    var endpoint = false
    var mono = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(Palette.faint)
            Text(value).font(.system(size: 12, weight: .semibold, design: mono ? .monospaced : .default))
                .foregroundStyle(endpoint ? Palette.accent : Palette.ink)
                .lineLimit(1).truncationMode(.middle)
                .ifNetworkDirection(mono)
                .help(value)
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 54.3, alignment: .leading)
        .background(Palette.tile, in: RoundedRectangle(cornerRadius: 9))
    }
}

struct RemoteNotice: View {
    let text: String
    var tone: RemoteTone = .neutral
    var heading: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let heading { Text(heading).fontWeight(.semibold) }
            Text(text)
        }
        .font(.system(size: 13))
        .foregroundStyle(tone.ink)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: heading == nil ? 39.2 : 58.5, alignment: .leading)
        .background(tone.fill, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border))
    }
}

struct RemoteFieldChrome: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 9).frame(minHeight: 34, alignment: .leading)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.border).allowsHitTesting(false))
    }
}

struct RemoteField<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(Palette.muted).frame(minHeight: 17).accessibilityHidden(true)
            content().accessibilityLabel(label)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RemoteTextField: View {
    let label: String
    @Binding var value: String
    var mono = false
    var secure = false

    var body: some View {
        RemoteField(label: label) {
            Group {
                if secure { SecureField("", text: $value) }
                else { TextField("", text: $value) }
            }.textFieldStyle(.plain)
                .font(.system(size: 13, design: mono ? .monospaced : .default))
                .ifNetworkDirection(mono || secure)
                .modifier(RemoteFieldChrome())
        }
    }
}

extension View {
    @ViewBuilder func ifNetworkDirection(_ network: Bool) -> some View {
        if network { environment(\.layoutDirection, .leftToRight) }
        else { self }
    }
}

struct RemoteSelectField<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let choices: [(Value, String)]

    var body: some View {
        RemoteField(label: label) {
            Menu {
                ForEach(choices, id: \.0) { choice in
                    Button { selection = choice.0 } label: {
                        if choice.0 == selection { Label(choice.1, systemImage: "checkmark") }
                        else { Text(choice.1) }
                    }
                }
            } label: {
                HStack {
                    Text(choices.first { $0.0 == selection }?.1 ?? "").lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                }.font(.system(size: 13)).foregroundStyle(Palette.ink)
                    .modifier(RemoteFieldChrome()).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden)
        }
    }
}

struct RemoteDialogFrame<Content: View, Left: View, Right: View>: View {
    let title: String
    var subtitle: String? = nil
    var steps: [(String, Bool, Bool)] = []
    var scrollsBody = true
    @ViewBuilder let content: () -> Content
    @ViewBuilder let left: () -> Left
    @ViewBuilder let right: () -> Right

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 21, weight: .bold)).frame(minHeight: 31).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.system(size: 11.5)).foregroundStyle(Palette.muted).frame(minHeight: 17) }
                if !steps.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(steps.indices, id: \.self) { index in
                            let (label, active, done) = steps[index]
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(index + 1) \(label)").font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(active ? Palette.accent : done ? Palette.muted : Palette.faint)
                                    .lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: 15.5)
                                Rectangle().fill(active ? Palette.accent : done ? Palette.selected : Palette.border).frame(height: 2)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }.padding(.top, 9).accessibilityElement(children: .contain)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 17).padding(.bottom, 13)
            Rectangle().fill(Palette.border).frame(height: 1)
            if scrollsBody {
                ViewThatFits(in: .vertical) {
                    bodyContents.fixedSize(horizontal: false, vertical: true)
                    ScrollView { bodyContents }
                }
            } else {
                bodyContents
            }
            Rectangle().fill(Palette.border).frame(height: 1)
            HStack(spacing: 9) {
                left()
                Spacer(minLength: 6)
                right()
            }.padding(.horizontal, 20).padding(.vertical, 11)
        }
        .padding(1)
        .foregroundStyle(Palette.ink)
        .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.border).allowsHitTesting(false))
        .shadow(color: Palette.shadow, radius: 37.5, y: 22)
        .frame(width: 600)
        .accessibilityElement(children: .contain)
    }

    private var bodyContents: some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 16)
    }
}

@MainActor
struct RemoteProxyView: View {
    @ObservedObject var store: LauncherStore
    let open: (RemoteDialogRoute) -> Void

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(store.current.language, zh, en) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(copy("远程代理", "Remote proxy")).font(.system(size: 27, weight: .bold)).tracking(-0.55).frame(minHeight: 32.4)
                            Text(copy("部署和管理自己的 GOST 服务器", "Deploy and manage your own GOST servers")).font(.system(size: 12)).foregroundStyle(Palette.muted).frame(minHeight: 17.8)
                        }
                        Spacer()
                        if !store.remoteProfiles.isEmpty { deployButton }
                    }.padding(.bottom, 2)
                    if let notice = store.remoteNotice { RemoteNotice(text: notice, tone: .good) }
                    if store.remoteProfiles.isEmpty {
                        VStack(spacing: 9) {
                            serverIcon.padding(.bottom, 4)
                            Text(copy("连接你的第一台服务器", "Connect your first server")).font(.system(size: 15, weight: .bold))
                            Text(copy("在 VPS 上部署 GOST，供各应用独立选用。", "Deploy GOST on a VPS and select it individually for each app.")).font(.system(size: 13)).foregroundStyle(Palette.muted)
                            deployButton
                        }.frame(maxWidth: .infinity, minHeight: 236).modifier(Surface())
                    }
                    ForEach(store.remoteProfiles) { server in card(server) }
                }.padding(.horizontal, 23).padding(.top, 23).padding(.bottom, 14)
            }
            LauncherFooter(model: store.current)
        }.frame(minWidth: 660, maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Palette.ink).background(Palette.canvas)
    }

    private var deployButton: some View {
        RemoteButton(copy("部署服务器", "Deploy server"), icon: "plus", kind: .primary) {
            store.remoteNotice = nil
            open(.wizard)
        }
    }

    private var serverIcon: some View {
        RemoteGlyph(name: "server.rack", size: 21).foregroundStyle(Palette.accent)
            .frame(width: 39, height: 39).background(Palette.selected, in: RoundedRectangle(cornerRadius: 11))
    }

    private func card(_ server: RemoteProxyProfile) -> some View {
        let check = store.remoteChecks[server.id]
        let health = RemoteServerDisplay(check: check, language: store.current.language)
        let names = ApplicationKind.allCases.filter { store.models[$0]?.remoteSelection == server.id }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                serverIcon
                VStack(alignment: .leading, spacing: 1) {
                    Text(server.name).font(.system(size: 17, weight: .bold)).frame(minHeight: 25.2)
                    Text([server.ssh.host, server.machine?.system, server.machine?.specs(language: store.current.language)].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted).ifNetworkDirection(true).frame(minHeight: 16.3)
                    HStack(spacing: 6) {
                        Text("GOST " + remoteVersionText(server.version, confirmed: store.remoteVersionReads.contains(server.id), language: store.current.language))
                        RemoteGostBadge(outcome: store.remoteGostChecks[server.id]?.outcome, language: store.current.language) { version in
                            open(.operation(server.id, .update(version)))
                        }
                    }.font(.system(size: 11)).foregroundStyle(Palette.muted)
                }
                Spacer()
                RemoteChip(title: health.title, tone: health.tone)
            }
            HStack(spacing: 8) {
                RemoteTile(label: copy("HTTPS 代理入口", "HTTPS endpoint"), value: server.settings.endpoint.url, endpoint: true, mono: true)
                RemoteTile(label: copy("访问控制", "Access control"), value: server.settings.allow, mono: true)
            }.padding(.vertical, 13)
            if let socks = server.settings.socksPort,
               let address = try? ProxyEndpoint(host: server.ssh.host, port: String(socks)) {
                Text("SOCKS5 · socks5://\(address.authority) · " + copy("仅允许指定来源", "Restricted sources only"))
                    .font(.system(size: 11)).foregroundStyle(Palette.faint).padding(.bottom, 7).ifNetworkDirection(true)
            }
            HStack {
                VStack(alignment: .leading, spacing: 7) {
                    Text(copy("使用此代理的应用", "Assigned apps")).font(.system(size: 11)).foregroundStyle(Palette.faint).frame(minHeight: 16.3)
                    if names.isEmpty { Text(copy("尚未分配", "None assigned")).foregroundStyle(Palette.muted).font(.system(size: 13)) }
                    else { HStack(spacing: 5) { ForEach(names) { RemoteChip(title: $0.name, tone: .good) } } }
                }
                Spacer()
                RemoteButton(copy("检查代理", "Check proxy"), icon: "arrow.clockwise") { open(.health(server.id)) }
                RemoteButton(copy("管理", "Manage")) { open(.manage(server.id)) }
                RemoteButton(copy("分配应用", "Assign apps"), kind: .primary) { open(.assignment(server.id)) }
            }
            Rectangle().fill(Palette.border).frame(height: 1).padding(.vertical, 11)
            HStack {
                Text(copy("VPS 服务独立运行 · SSH 用于部署和维护", "The VPS runs independently · SSH is used for setup and maintenance"))
                Spacer()
                if let check { Text(copy("最近验证 ", "Last verified ") + check.at.formatted(date: .omitted, time: .standard)) }
            }.font(.system(size: 11)).foregroundStyle(Palette.faint).frame(minHeight: 16.3)
        }.modifier(Surface())
    }
}

private struct RemoteServerDisplay {
    let title: String
    let tone: RemoteTone

    init(check: LauncherStore.RemoteCheck?, language: AppLanguage) {
        let copy = RemoteCopy.text
        if let check {
            if check.uncertain { title = copy(language, "状态待确认", "Status unconfirmed"); tone = .warn }
            else if check.stopped { title = copy(language, "服务已停止", "Service stopped"); tone = .neutral }
            else if check.health.forwarding { title = copy(language, "代理可用", "Reachable"); tone = .good }
            else { title = copy(language, "代理不可用", "Proxy unreachable"); tone = .warn }
        } else { title = copy(language, "尚未检查", "Not checked"); tone = .neutral }
    }
}

private func remoteVersionText(_ version: String?, confirmed: Bool, language: AppLanguage) -> String {
    guard let version, ReleaseVersion(version) != nil else { return RemoteCopy.text(language, "未读取", "Unknown") }
    return version + (confirmed ? "" : RemoteCopy.text(language, "（上次读取）", " (last read)"))
}

private struct RemoteGostBadge: View {
    let outcome: RemoteGostUpdate?
    let language: AppLanguage
    let update: (String) -> Void

    var body: some View {
        switch outcome {
        case .available(let version):
            let title = TargetUpdateCopy.label(version, language: language)
            Button { update(version) } label: {
                Label(title, systemImage: "arrow.up.circle")
                    .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 6).padding(.vertical, 3)
                    .foregroundStyle(Palette.accent).background(Palette.accent.opacity(0.12), in: Capsule())
            }.buttonStyle(.plain).help(title)
        case .unsupported(let version):
            Text(RemoteCopy.text(language, "\(version) 已发布 · 暂不可安装", "\(version) released · unavailable for installation"))
                .font(.system(size: 10)).foregroundStyle(Palette.faint)
        default: EmptyView()
        }
    }
}

@MainActor
private struct RemoteCredentialsView: View {
    let language: AppLanguage
    @Binding var credentials: RemoteSSHCredentials
    var sudo: Bool
    var rememberPassword: Binding<Bool>? = nil

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RemoteField(label: copy("登录方式", "Authentication")) {
                HStack(spacing: 4) {
                    RemoteButton(copy("密码", "Password"), kind: credentials.method == .password ? .selected : .secondary) {
                        if credentials.method != .password { credentials.password = ""; credentials.method = .password }
                    }.accessibilityAddTraits(credentials.method == .password ? .isSelected : [])
                    RemoteButton("SSH Key", icon: "key", kind: credentials.method == .password ? .secondary : .selected) {
                        if credentials.method == .password { credentials.password = ""; credentials.method = .agent }
                    }.accessibilityAddTraits(credentials.method != .password ? .isSelected : [])
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if credentials.method == .password {
                RemoteTextField(label: copy("SSH 密码", "SSH password"), value: $credentials.password, secure: true)
                if let rememberPassword {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(copy("记住密码", "Remember password"), isOn: rememberPassword)
                            .toggleStyle(.checkbox).font(.system(size: 12)).frame(minHeight: 19)
                        Text(copy("勾选后，下次管理此服务器时可复用 SSH 密码。", "Save this SSH password for future management of this server."))
                            .font(.system(size: 11)).foregroundStyle(Palette.faint)
                    }
                }
            } else {
                RemoteSelectField(label: copy("密钥来源", "Key source"), selection: $credentials.method,
                                  choices: [(.agent, copy("系统 SSH agent", "System SSH agent")), (.keyFile, copy("本地私钥文件", "Local private key"))])
                if credentials.method == .keyFile {
                    HStack(alignment: .bottom, spacing: 9) {
                        RemoteTextField(label: copy("私钥路径", "Private key path"), value: $credentials.keyPath, mono: true)
                        RemoteButton(copy("选择文件", "Choose file")) {
                            let picker = NSOpenPanel()
                            picker.canChooseDirectories = false
                            picker.showsHiddenFiles = true
                            if picker.runModal() == .OK, let url = picker.url { credentials.keyPath = url.path }
                        }
                    }
                    RemoteTextField(label: copy("私钥口令（可选）", "Key passphrase (optional)"), value: $credentials.password, secure: true)
                }
            }
            if sudo { RemoteTextField(label: copy("sudo 密码（需要时填写）", "sudo password (if required)"), value: $credentials.sudoPassword, secure: true) }
        }
    }
}

struct RemoteWizardDraft {
    enum Phase { case plan, working, failed, verified }
    var step = 1
    var name = "VPS-1"
    var host = ""
    var sshPort = "22"
    var user = "root"
    var credentials = RemoteSSHCredentials()
    var rememberPassword = false
    var address: RemoteSSHAddress?
    var key: RemoteHostKey?
    var trusted = false
    var ipCertificate = true
    var domain = ""
    var publicIP = ""
    var detectedIP = ""
    var port = "8443"
    var allow = ""
    var socks = false
    var socksPort = "1080"
    var candidate: RemoteProxyProfile?
    var phase: Phase = .plan
    var stage: RemoteDeploymentStage = .preflight
    var chosen: Set<ApplicationKind> = []
    var busy = false
    var error: String?
    var passwordSaveFailed = false
}

@MainActor
struct RemoteProxyWizard: View {
    @ObservedObject var store: LauncherStore
    let close: () -> Void
    @RemoteViewState var state = RemoteWizardDraft()

    private var language: AppLanguage { store.current.language }
    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }

    var body: some View {
        let labels = [copy("连接服务器", "Connect server"), copy("代理配置", "Configure proxy"),
                      copy("部署验证", "Deploy and verify"), copy("分配应用", "Assign apps")]
        let subtitle = state.step == 4 ? state.candidate.map { $0.name + " · " + $0.settings.endpoint.url }
            : state.step == 3 && state.phase == .plan ? copy("核对部署目标和代理入口。", "Review the deployment target and proxy endpoint.") : nil
        RemoteDialogFrame(title: copy("部署 GOST 服务器", "Deploy a GOST server"),
                          subtitle: subtitle ?? copy("SSH 完成安装后，应用直接连接 VPS 的 HTTPS 代理入口。", "After SSH finishes setup, apps connect directly to the VPS HTTPS proxy."),
                          steps: labels.enumerated().map { ($0.element, state.step == $0.offset + 1, state.step > $0.offset + 1) }) {
            Group {
                switch state.step {
                case 1: connection
                case 2: settings
                case 3: review
                default: assignment
                }
            }.disabled(state.busy && state.step != 3)
        } left: {
            backButton
        } right: {
            if state.busy && state.step < 3 { ProgressView().controlSize(.small) }
            nextButton
        }
        .onExitCommand { if !state.busy { close() } }
    }

    @ViewBuilder private var backButton: some View {
        switch state.step {
        case 1 where state.key == nil:
            RemoteButton(store.current.text("取消"), action: close).disabled(state.busy)
        case 3 where state.phase == .working:
            Text(copy("部署进行中", "Deployment in progress")).font(.system(size: 11)).foregroundStyle(Palette.faint)
        case 3 where state.phase == .verified, 4:
            RemoteButton(copy("稍后分配", "Assign later"), action: close)
        default:
            RemoteButton(state.phase == .failed && state.step == 3 ? copy("返回配置", "Back to configuration") : copy("返回", "Back")) {
                state.error = nil
                if state.step > 1 { state.step -= 1 }
                if state.step == 1 { state.key = nil; state.trusted = false }
                state.phase = .plan
            }.disabled(state.busy)
        }
    }

    @ViewBuilder private var nextButton: some View {
        switch state.step {
        case 1 where state.key == nil:
            RemoteButton(copy("检查服务器", "Check server"), icon: "arrow.right", kind: .primary, action: scan).disabled(state.busy)
        case 1:
            RemoteButton(copy("信任并测试登录", "Trust and test login"), kind: .primary, action: preflight).disabled(!state.trusted || state.busy)
        case 2:
            RemoteButton(copy("查看部署计划", "Review deployment plan"), icon: "arrow.right", kind: .primary, action: plan).disabled(state.busy)
        case 3:
            switch state.phase {
            case .plan: RemoteButton(copy("开始部署", "Deploy"), kind: .primary, action: deploy)
            case .working: RemoteButton(copy("正在部署…", "Deploying…"), kind: .primary) {}.disabled(true)
            case .failed: RemoteButton(copy("重试部署", "Retry deployment"), icon: "arrow.clockwise", kind: .primary, action: deploy)
            case .verified: RemoteButton(copy("选择应用", "Choose apps"), icon: "arrow.right", kind: .primary) { state.step = 4 }
            }
        default:
            RemoteButton(copy("保存分配", "Save assignments"), icon: "checkmark", kind: .primary) {
                guard let profile = state.candidate else { return }
                for kind in state.chosen { store.models[kind]?.setRemote(profile) }
                close()
            }.disabled(store.busy)
        }
    }

    @ViewBuilder private var connection: some View {
        if let error = state.error { RemoteNotice(text: error, tone: .bad) }
        if let key = state.key, let address = state.address {
            VStack(alignment: .leading, spacing: 8) {
                RemoteNotice(text: copy("从云厂商控制台或服务器可信记录核对下面的 ED25519 指纹。", "Compare the ED25519 fingerprint with your provider's console or another trusted record."),
                             tone: .warn, heading: copy("首次连接 · 核对主机指纹", "First connection · verify the host fingerprint"))
                HStack(spacing: 8) {
                    RemoteTile(label: copy("服务器", "Server"), value: (address.host.contains(":") ? "[\(address.host)]" : address.host) + ":\(address.port)", mono: true)
                    RemoteTile(label: copy("登录用户", "Login user"), value: address.user, mono: true)
                }
                fingerprintBox(key.fingerprint)
                Toggle(copy("我已通过可信来源核对指纹", "I verified the fingerprint through a trusted source"), isOn: $state.trusted)
                    .toggleStyle(.checkbox).font(.system(size: 12)).foregroundStyle(Palette.muted).frame(minHeight: 19)
            }.padding(.vertical, 8)
        } else {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    RemoteTextField(label: copy("服务器名称", "Server name"), value: $state.name)
                    RemoteTextField(label: copy("服务器 IP 或主机名", "Server IP or hostname"), value: $state.host, mono: true)
                }
                GridRow {
                    RemoteTextField(label: copy("SSH 端口", "SSH port"), value: $state.sshPort, mono: true)
                    RemoteTextField(label: copy("SSH 用户名", "SSH username"), value: $state.user, mono: true)
                }
            }
            RemoteCredentialsView(language: language, credentials: $state.credentials, sudo: !state.user.isEmpty && state.user != "root", rememberPassword: $state.rememberPassword)
        }
    }

    @ViewBuilder private var settings: some View {
        if let address = state.address {
            RemoteNotice(text: "\(address.user)@\(address.host) · " + copy("端口", "Port") + " \(address.port)",
                         tone: .good, heading: copy("SSH 登录已验证", "SSH login verified"))
        }
        if let error = state.error { RemoteNotice(text: error, tone: .bad) }
        HStack(spacing: 10) {
            RemoteSelectField(label: copy("TLS 地址", "TLS identity"), selection: $state.ipCertificate,
                              choices: [(true, copy("使用公网IP证书", "Use public IP certificate")), (false, copy("使用域名证书", "Use domain certificate"))])
            RemoteTextField(label: copy("HTTPS 代理端口", "HTTPS proxy port"), value: $state.port, mono: true)
        }
        if state.ipCertificate {
            RemoteTextField(label: copy("服务器公网 IP", "Server public IP"), value: $state.publicIP, mono: true)
            Text(state.detectedIP.isEmpty ? copy("未检测到可用公网 IP。请手动填写，或切换为域名证书。", "Enter the public IP manually or use a domain certificate.")
                 : copy("已带入检查到的公网 IP，可修改。", "The detected public IP is filled in and can be edited."))
                .font(.system(size: 11)).foregroundStyle(Palette.faint).padding(.top, -4)
        } else {
            RemoteTextField(label: copy("代理域名", "Proxy domain"), value: $state.domain, mono: true)
            Text(copy("请填写已指向该服务器的域名。", "Enter a domain that points to the server."))
                .font(.system(size: 11)).foregroundStyle(Palette.faint).padding(.top, -4)
        }
        RemoteTextField(label: copy("允许的客户端 IP / CIDR", "Allowed client IP / CIDR"), value: $state.allow, mono: true)
        Text(copy("仅允许指定来源访问代理。", "Only these sources can access the proxy."))
            .font(.system(size: 11)).foregroundStyle(Palette.faint).frame(minHeight: 16.3).padding(.top, -4)
        Toggle(copy("同时开启受来源限制的 SOCKS5 入口", "Also enable a source-restricted SOCKS5 listener"), isOn: $state.socks)
            .toggleStyle(.checkbox).font(.system(size: 12)).foregroundStyle(Palette.muted).frame(minHeight: 19)
        if state.socks { RemoteTextField(label: copy("SOCKS5 端口", "SOCKS5 port"), value: $state.socksPort, mono: true) }
        let endpoint = try? ProxyEndpoint(host: state.ipCertificate ? state.publicIP : state.domain, port: state.port, scheme: .https)
        RemoteTile(label: copy("HTTPS 代理入口", "HTTPS endpoint"), value: endpoint?.url ?? "—", endpoint: true, mono: true)
        RemoteNotice(text: state.ipCertificate
            ? copy("部署时申请并校验公网 IP 的 TLS 证书。证书校验失败时，部署不会继续。", "Deployment obtains and verifies a TLS certificate for the public IP. A failed check stops deployment.")
            : copy("部署时申请并校验域名 TLS 证书。证书校验失败时，部署不会继续。", "Deployment obtains and verifies the domain TLS certificate. A failed check stops deployment."))
            .padding(.bottom, 8)
    }

    @ViewBuilder private var review: some View {
        if let candidate = state.candidate, state.phase != .plan {
            HStack(spacing: 8) {
                RemoteTile(label: copy("HTTPS 代理入口", "HTTPS endpoint"), value: candidate.settings.endpoint.url, endpoint: true, mono: true)
                RemoteTile(label: copy("允许来源", "Allowed source"), value: candidate.settings.allow, mono: true)
            }
        }
        if state.phase == .plan, let candidate = state.candidate {
            Grid(alignment: .leading, horizontalSpacing: 15, verticalSpacing: 6) {
                GridRow { Text(copy("目标服务器", "Target server")); Text(candidate.name + " · " + candidate.ssh.host) }
                GridRow { Text("SSH"); Text("\(candidate.ssh.user)@\(candidate.ssh.host) · \(candidate.ssh.port)").monospaced() }
                GridRow { Text(copy("HTTPS 代理入口", "HTTPS endpoint")); Text(candidate.settings.endpoint.url).monospaced() }
                GridRow { Text(copy("允许来源", "Allowed source")); Text(candidate.settings.allow).monospaced() }
                if let socks = candidate.settings.socksPort { GridRow { Text("SOCKS5"); Text(String(socks)).monospaced() } }
            }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(11).background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border).allowsHitTesting(false))
            RemoteNotice(text: copy("部署会配置 GOST 服务、验证 TLS 证书，并检查 HTTPS 代理转发。",
                                    "Deployment configures GOST, verifies the TLS certificate, and checks HTTPS proxy forwarding."))
            Text(copy("证书签发与续签需要 VPS 公网 TCP 80。继续即同意使用 Let’s Encrypt 签发证书。",
                      "Certificate issuance and renewal require public TCP port 80. Proceed to use Let’s Encrypt to issue the certificate."))
                .font(.system(size: 11)).foregroundStyle(Palette.faint)
        } else {
            progress
            if let error = state.error { RemoteNotice(text: error, tone: .bad).padding(.bottom, 8) }
            if state.phase == .verified {
                RemoteNotice(text: copy("HTTPS 代理已验证。GOST 由 VPS 持续运行，SSH 会话已结束。",
                                        "The HTTPS proxy is verified. GOST continues to run on the VPS, and the SSH session has ended."), tone: .good).padding(.bottom, 8)
            }
        }
    }

    private var progress: some View {
        let done = state.phase == .verified ? RemoteDeploymentStage.allCases.count : state.stage.rawValue
        let labels = [copy("检查系统、权限和端口", "Check the system, permissions and ports"), copy("安装并校验 GOST v3", "Install and verify GOST v3"),
                      copy("配置 TLS 和访问规则", "Configure TLS and access control"), copy("启动 systemd 服务", "Start the systemd service"),
                      copy("从本机验证 HTTPS 代理", "Verify the HTTPS proxy from this device")]
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { area in
                Capsule().fill(Palette.border).overlay(alignment: .leading) {
                    Capsule().fill(Palette.action).frame(width: area.size.width * CGFloat(done) / CGFloat(labels.count))
                }
            }.frame(height: 5).accessibilityLabel(copy("部署进度", "Deployment progress")).accessibilityValue("\(done) / \(labels.count)")
            VStack(alignment: .leading, spacing: 8) {
                ForEach(labels.indices, id: \.self) { index in
                    let failed = state.phase == .failed && index == done
                    let current = state.phase == .working && index == done
                    HStack(spacing: 8) {
                        Text(failed ? "×" : index < done ? "✓" : current ? "›" : "·").frame(width: 8)
                        Text(labels[index])
                    }.frame(minHeight: 16.3).foregroundStyle(failed ? Palette.red : index < done ? Palette.accent : current ? Palette.link : Palette.muted)
                }
            }.font(.system(size: 11)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9).padding(.vertical, 9).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
        }.padding(.top, 2)
    }

    @ViewBuilder private var assignment: some View {
        RemoteNotice(text: copy("HTTPS 代理入口已就绪。", "The HTTPS endpoint is ready."), tone: .good,
                     heading: copy("部署验证通过", "Deployment verified"))
        if state.passwordSaveFailed {
            RemoteNotice(text: copy("部署已完成。无法将 SSH 密码保存到钥匙串，下次管理时请重新输入。",
                                    "Deployment succeeded. Keychain could not save the SSH password. Enter it again when managing this server."), tone: .warn)
        }
        RemoteAssignmentRows(store: store, chosen: $state.chosen)
        Text(copy("选择结果将写入各应用的代理设置。", "Your choices will be saved to each app's proxy settings."))
            .font(.system(size: 11)).foregroundStyle(Palette.faint)
    }

    private func scan() {
        do {
            guard !state.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, state.name.count <= 80 else { throw RemoteProxyError.invalidConnection }
            try state.credentials.validate()
            let address = try RemoteSSHAddress(host: state.host, port: state.sshPort, user: state.user)
            if store.remoteProfiles.contains(where: { $0.ssh.host == address.host && $0.ssh.port == address.port }) { throw RemoteProxyError.alreadyConfigured }
            work { try RemoteProxyClient.scan(address) } complete: { key in
                state.address = address; state.key = key; state.trusted = false
            }
        } catch { show(error) }
    }

    private func preflight() {
        guard let address = state.address, let key = state.key, state.trusted else { return }
        let credentials = state.credentials
        work {
            let reply = try RemoteProxyClient.perform(.preflight, ssh: address, key: key, credentials: credentials)
            return (reply, RemoteProxySettings.suggestedIP(for: address.host, serverAddress: reply.serverAddress))
        } complete: { result, ip in
            if result.events.contains("managed") { show(RemoteProxyError.alreadyConfigured); return }
            if let source = result.source, state.allow.isEmpty { state.allow = source }
            if state.publicIP.isEmpty || state.publicIP == state.detectedIP { state.publicIP = ip ?? "" }
            state.detectedIP = ip ?? ""
            state.step = 2
        }
    }

    private func plan() {
        do {
            guard let address = state.address, let key = state.key else { throw RemoteProxyError.invalidConnection }
            let publicIP = state.publicIP.trimmingCharacters(in: .whitespacesAndNewlines)
            if state.ipCertificate && RemoteProxySettings.publicIP(publicIP) == nil { throw RemoteProxyError.invalidConfiguration }
            let settings = try RemoteProxySettings(host: state.ipCertificate ? publicIP : state.domain, port: state.port, allow: state.allow,
                                                   socksPort: state.socks ? state.socksPort : nil, useIPCertificate: state.ipCertificate, sshPort: address.port)
            state.candidate = RemoteProxyProfile(id: UUID(), name: state.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                                 ssh: address, key: key, settings: settings, version: "")
            state.error = nil; state.phase = .plan; state.step = 3
        } catch { show(error) }
    }

    private func deploy() {
        guard let candidate = state.candidate else { return }
        let credentials = state.credentials
        let remember = credentials.method == .password && state.rememberPassword
        state.phase = .working; state.stage = .preflight
        work {
            let reply = try RemoteProxyClient.change(.deploy, profile: candidate, credentials: credentials) { stage in
                Task { @MainActor in
                    if state.phase == .working, stage.rawValue > state.stage.rawValue { state.stage = stage }
                }
            }
            return (reply, remember && RemotePasswordStore.save(credentials.password, for: candidate.id))
        } complete: { result, saved in
            var profile = candidate
            if credentials.method == .password { profile.passwordRemembered = saved }
            if credentials.method != .password || saved { profile.sshLogin = RemoteSSHLogin(credentials) }
            state.passwordSaveFailed = remember && !saved
            store.recordRemoteObservation(result, health: .verified, in: &profile)
            state.candidate = profile; state.credentials = .init(); state.phase = .verified; state.step = 4
        }
    }

    private func work<T: Sendable>(_ operation: @escaping @Sendable () throws -> T, complete: @escaping (T) -> Void) {
        state.busy = true; state.error = nil
        Task {
            defer { state.busy = false }
            do { complete(try await Task.detached(operation: operation).value) }
            catch { show(error) }
        }
    }

    private func show(_ failure: Error) {
        let issue = failure as? RemoteProxyError ?? .invalidConnection
        if state.step == 3 && state.phase == .working { state.phase = .failed }
        if state.step == 1 {
            switch issue {
            case .credentials, .hostKeyChanged:
                state.key = nil; state.trusted = false; state.credentials.password = ""
            default: break
            }
        }
        state.error = issue.message(language)
    }
}

private func fingerprintBox(_ value: String) -> some View {
    Text(value).font(.system(size: 13, design: .monospaced)).textSelection(.enabled).ifNetworkDirection(true)
        .frame(maxWidth: .infinity, minHeight: 21, alignment: .leading).padding(10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.border))
}

@MainActor
struct RemoteAssignmentRows: View {
    @ObservedObject var store: LauncherStore
    @Binding var chosen: Set<ApplicationKind>

    var body: some View {
        VStack(spacing: 6) {
            ForEach(ApplicationKind.allCases) { kind in
                let model = store.models[kind]!
                HStack(spacing: 7) {
                    Toggle(isOn: Binding(get: { chosen.contains(kind) }, set: { enabled in
                        if enabled { chosen.insert(kind) } else { chosen.remove(kind) }
                    })) {
                        HStack(spacing: 7) { RemoteGlyph(name: kind.symbol); Text(kind.name) }.font(.system(size: 13, weight: .semibold))
                    }.toggleStyle(.checkbox).disabled(model.busy)
                    Spacer()
                    Text(model.running ? RemoteCopy.text(model.language, "运行中 · 重启后生效", "Running · applies after restart") : model.text("未运行"))
                        .font(.system(size: 11)).foregroundStyle(Palette.faint)
                }.padding(.horizontal, 10).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.border).allowsHitTesting(false))
            }
        }
    }
}

@MainActor
struct RemoteDialogHost: View {
    @ObservedObject var store: LauncherStore
    let route: RemoteDialogRoute
    let navigate: (RemoteDialogRoute?) -> Void
    var liveChecks = true

    var body: some View {
        switch route {
        case .wizard:
            RemoteProxyWizard(store: store) { navigate(nil) }
        case let .assignment(id), let .health(id), let .manage(id), let .operation(id, _), let .result(id):
            if let server = store.remoteProfiles.first(where: { $0.id == id }) {
                switch route {
                case .assignment: RemoteAssignment(store: store, profile: server) { navigate(nil) }
                case .health: RemoteHealthView(store: store, profile: server, navigate: navigate, liveChecks: liveChecks)
                case .manage: RemoteManageView(store: store, profile: server, navigate: navigate, liveChecks: liveChecks)
                case .operation(_, .uninstall): RemoteUninstallView(store: store, profile: server, navigate: navigate)
                case let .operation(_, action): RemoteOperationView(store: store, profile: server, action: action, navigate: navigate, liveChecks: liveChecks)
                case .result:
                    if let result = store.remoteOperations[id] { RemoteResultView(profile: server, result: result, language: store.current.language, navigate: navigate) }
                default: EmptyView()
                }
            }
        case let .report(kind):
            if let model = store.models[kind] { RemoteAppReport(model: model) }
        }
    }
}

@MainActor
private struct RemoteAssignment: View {
    @ObservedObject var store: LauncherStore
    let profile: RemoteProxyProfile
    let close: () -> Void
    @RemoteViewState private var chosen: Set<ApplicationKind> = []

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(store.current.language, zh, en) }

    var body: some View {
        RemoteDialogFrame(title: copy("分配应用", "Assign apps"), subtitle: profile.name) {
            RemoteNotice(text: copy("调整各应用的代理来源。取消勾选会将原先使用此服务器的应用切回已保存的手动代理。",
                                    "Adjust each app's proxy source. Unchecking an assigned app restores its saved manual proxy."))
            RemoteAssignmentRows(store: store, chosen: $chosen)
        } left: {
            RemoteButton(store.current.text("取消"), action: close)
        } right: {
            RemoteButton(copy("保存分配", "Save assignments"), kind: .primary) {
                for (kind, model) in store.models {
                    if chosen.contains(kind) { model.setRemote(profile) }
                    else if model.remoteSelection == profile.id { model.setRemote(nil) }
                }
                close()
            }.disabled(store.busy)
        }
        .onAppear { chosen = Set(store.models.compactMap { $0.value.remoteSelection == profile.id ? $0.key : nil }) }
        .onExitCommand(perform: close)
    }
}

@MainActor
private struct RemoteHealthView: View {
    @ObservedObject var store: LauncherStore
    let profile: RemoteProxyProfile
    let navigate: (RemoteDialogRoute?) -> Void
    let liveChecks: Bool
    @RemoteViewState private var busy = false

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(store.current.language, zh, en) }
    var body: some View {
        let check = store.remoteChecks[profile.id]
        let health = busy ? nil : check?.health
        RemoteDialogFrame(title: copy("代理健康检查", "Proxy health check"), subtitle: profile.name) {
            HStack(spacing: 8) {
                RemoteTile(label: copy("HTTPS 入口", "HTTPS endpoint"), value: profile.settings.endpoint.url, endpoint: true, mono: true)
                RemoteTile(label: copy("验证时间", "Verified at"), value: check?.at.formatted(date: .omitted, time: .standard) ?? "—", mono: true)
            }
            HStack(spacing: 8) {
                RemoteTile(label: copy("端口", "Port"), value: health?.port == true ? copy("可达", "Reachable") : health == nil ? "—" : copy("不可用", "Unavailable"))
                RemoteTile(label: "TLS", value: health?.tls == true ? copy("有效", "Valid") : copy("未验证", "Unverified"))
                RemoteTile(label: copy("代理转发", "Forwarding"), value: health?.forwarding == true ? copy("已验证", "Verified") : copy("未验证", "Unverified"))
            }
            if busy {
                HStack(spacing: 7) { ProgressView().controlSize(.small); Text(copy("正在检查代理…", "Checking the proxy…")).font(.system(size: 12)) }
            } else if health?.forwarding == true {
                RemoteNotice(text: copy("从本机经代理建立了新的 HTTPS 连接。", "A new HTTPS connection was established through the proxy."), tone: .good)
            } else if health != nil {
                RemoteNotice(text: copy("请在「管理」中检查服务状态或访问规则。", "Check the service or access rules under Manage."), tone: .warn)
            }
        } left: {
            RemoteButton(copy("管理服务器", "Manage server"), kind: .link) { navigate(.manage(profile.id)) }
        } right: {
            RemoteButton(store.current.text("完成"), kind: .primary) { navigate(nil) }
        }
        .task {
            guard liveChecks else { return }
            busy = true
            let endpoint = profile.settings.endpoint
            let result = await Task.detached { RemoteProxyHealth.check(endpoint) }.value
            if store.remoteProfiles.contains(where: { $0 == profile }) {
                let previous = store.remoteChecks[profile.id]
                store.remoteChecks[profile.id] = .init(at: Date(), health: result, stopped: !result.port && previous?.stopped == true,
                                                       uncertain: !result.forwarding && previous?.uncertain == true)
            }
            busy = false
        }
        .onExitCommand { navigate(nil) }
    }
}

@MainActor
private struct RemoteManageView: View {
    @ObservedObject var store: LauncherStore
    let profile: RemoteProxyProfile
    let navigate: (RemoteDialogRoute?) -> Void
    let liveChecks: Bool
    @RemoteViewState private var readingInventory = false

    private var language: AppLanguage { store.current.language }
    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }
    var body: some View {
        let check = store.remoteChecks[profile.id]
        let stopped = check?.stopped == true
        let health = RemoteServerDisplay(check: check, language: language)
        let ssh = profile.ssh
        let assigned = ApplicationKind.allCases.filter { store.models[$0]?.remoteSelection == profile.id }
        RemoteDialogFrame(title: copy("管理 GOST 服务器", "Manage GOST server"), subtitle: profile.name + " · " + ssh.host, scrollsBody: false) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    RemoteTile(label: copy("HTTPS 代理入口", "HTTPS endpoint"), value: profile.settings.endpoint.url, endpoint: true, mono: true)
                    RemoteTile(label: copy("已分配应用", "Assigned apps"), value: assigned.isEmpty ? copy("未分配", "Unassigned") : assigned.map(\.name).joined(separator: "、"))
                }
                VStack(alignment: .leading, spacing: 7) {
                    propertyGroup(copy("GOST 服务", "GOST service")) {
                        GridRow { detailLabel(copy("状态", "Status")); Text(health.title).foregroundStyle(health.tone.ink) }
                        GridRow {
                            detailLabel(copy("版本", "Version"))
                            HStack(spacing: 6) {
                                Text(remoteVersionText(profile.version, confirmed: store.remoteVersionReads.contains(profile.id), language: language)).monospaced()
                                RemoteGostBadge(outcome: store.remoteGostChecks[profile.id]?.outcome, language: language) { version in
                                    navigate(.operation(profile.id, .update(version)))
                                }
                                if let checked = store.remoteGostChecks[profile.id] {
                                    Text(copy("最近检查 ", "Last checked ") + checked.date.formatted(date: .omitted, time: .shortened))
                                        .font(.system(size: 10)).foregroundStyle(Palette.faint)
                                }
                            }
                        }
                    }
                    Divider()
                    propertyGroup(copy("服务器信息", "Server information")) {
                        GridRow { detailLabel(copy("系统", "System")); Text(profile.machine?.system ?? inventoryPlaceholder) }
                        GridRow { detailLabel(copy("规格", "Specs")); Text(profile.machine?.specs(language: language) ?? inventoryPlaceholder).monospaced() }
                    }
                    Divider()
                    propertyGroup(copy("SSH 连接", "SSH connection")) {
                        GridRow { detailLabel(copy("用户名", "Username")); Text(ssh.user).monospaced() }
                        GridRow {
                            detailLabel(copy("端口", "Port"))
                            HStack {
                                Text(String(ssh.port)).monospaced()
                                Button { navigate(.operation(profile.id, .hostKey)) } label: { Image(systemName: "key").padding(.horizontal, 6) }
                                    .buttonStyle(.plain).foregroundStyle(Palette.link).help(RemoteMaintenanceAction.hostKey.title(language))
                                    .accessibilityLabel(RemoteMaintenanceAction.hostKey.title(language))
                            }
                        }
                        if let remembered = profile.passwordRemembered {
                            GridRow {
                                detailLabel(copy("密码", "Password"))
                                Text(remembered ? copy("已记住", "Remembered") : copy("未记住", "Not remembered"))
                            }
                        }
                    }
                }
                .font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(11).background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border).allowsHitTesting(false))
            }
            HStack {
                RemoteButton(copy("检查代理", "Check proxy")) { navigate(.health(profile.id)) }
                RemoteButton(copy("分配应用", "Assign apps")) { navigate(.assignment(profile.id)) }
            }
            ViewThatFits(in: .horizontal) {
                HStack { primaryOperations(stopped: stopped) }
                VStack(alignment: .leading, spacing: 6) { primaryOperations(stopped: stopped) }
            }.padding(.top, 6)
            if let result = store.remoteOperations[profile.id] {
                HStack(spacing: 9) {
                    Circle().fill(result.tone.noticeTone.ink).frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(copy("最近操作 · ", "Last action · ") + result.at.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 10)).foregroundStyle(Palette.faint)
                        Text(result.title).font(.system(size: 12, weight: .semibold))
                    }
                    Spacer()
                    RemoteButton(copy("查看结果", "View result"), kind: .link) { navigate(.result(profile.id)) }
                }.padding(8).background(Palette.field, in: RoundedRectangle(cornerRadius: 8))
            }
            Rectangle().fill(Palette.border).frame(height: 1).padding(.vertical, 3)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy("卸载代理", "Uninstall proxy")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.red)
                    Text(copy("停止并移除此服务器上由 Local Route Launcher 部署的 GOST 服务。",
                              "Stops and removes the GOST service deployed by Local Route Launcher on this server."))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                }
                Spacer()
                RemoteButton(copy("卸载代理", "Uninstall proxy"), icon: "trash", kind: .danger) { navigate(.operation(profile.id, .uninstall)) }
            }.padding(11).background(Palette.error, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.red.opacity(0.35)).allowsHitTesting(false))
        } left: {
            RemoteButton(copy("关闭", "Close")) { navigate(nil) }
        } right: {
            EmptyView()
        }
        .task { if liveChecks { await readInventory() } }
        .onExitCommand { navigate(nil) }
    }

    private var inventoryPlaceholder: String {
        readingInventory ? copy("读取中…", "Reading…") : copy("未读取", "Unknown")
    }

    private func readInventory() async {
        guard !store.remoteVersionReads.contains(profile.id), store.remoteChecks[profile.id]?.uncertain != true,
              let login = profile.preferredMaintenanceLogin else { return }
        readingInventory = true
        defer { readingInventory = false }
        let draft = profile
        let observation = await Task.detached { () -> (RemoteProxyReply, RemoteProxyHealth)? in
            guard let credentials = try? login.resolve(for: draft.id, sudoPassword: "") else { return nil }
            return try? RemoteProxyClient.observe(.status, on: draft, credentials: credentials)
        }.value
        guard !Task.isCancelled, let (reply, health) = observation, store.remoteProfiles.contains(draft),
              !store.remoteVersionReads.contains(draft.id) else { return }
        var updated = draft
        store.recordRemoteObservation(reply, health: health, in: &updated)
    }

    private func detailLabel(_ title: String) -> some View {
        Text(title).foregroundStyle(Palette.muted).frame(width: 78, alignment: .leading)
    }

    private func propertyGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.faint)
                .accessibilityAddTraits(.isHeader)
            Grid(alignment: .leading, horizontalSpacing: 7, verticalSpacing: 5, content: content)
        }
    }

    @ViewBuilder private func primaryOperations(stopped: Bool) -> some View {
        operation(.access)
        operation(.checkUpdate)
        operation(stopped ? .start : .restart)
        operation(.stop).disabled(stopped)
    }

    private func operation(_ action: RemoteMaintenanceAction, kind: RemoteButtonStyle.Kind = .secondary) -> some View {
        RemoteButton(action.title(language), kind: kind) { navigate(.operation(profile.id, action)) }
    }
}

@MainActor
private struct RemoteUninstallView: View {
    @ObservedObject var store: LauncherStore
    let profile: RemoteProxyProfile
    let navigate: (RemoteDialogRoute?) -> Void
    @RemoteViewState private var credentials = RemoteSSHCredentials()
    @RemoteViewState private var asksForCredentials = false
    @RemoteViewState private var needsSudo = false
    @RemoteViewState private var busy = false
    @RemoteViewState private var error: String?

    private var language: AppLanguage { store.current.language }
    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }

    var body: some View {
        let users = store.remoteUsers(profile)
        RemoteDialogFrame(title: busy ? copy("正在卸载代理", "Uninstalling proxy") : copy("卸载代理？", "Uninstall proxy?"),
                          subtitle: profile.name + " · " + profile.ssh.host) {
            if busy {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text(copy("正在停止并移除 GOST 服务…", "Stopping and removing the GOST service…")).font(.system(size: 13))
                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border))
            } else {
                if let error { RemoteNotice(text: error, tone: .bad, heading: copy("卸载失败", "Uninstall failed")) }
                RemoteNotice(text: copy("确认后将停止 GOST 服务，关闭其代理入口，并移除该部署的 GOST 程序和配置。",
                                        "This stops the GOST service, closes its endpoints and removes the GOST program and configuration from this deployment."),
                             tone: .bad, heading: copy("此操作会卸载该服务器上的 GOST 代理", "This removes the GOST proxy from this server"))
                if !users.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(copy("受影响的应用", "Affected apps")).font(.system(size: 13, weight: .semibold))
                        Text(users.map(\.name).joined(separator: "、") + copy("。卸载后这些应用将无法使用此代理，需要重新选择代理。若应用正在运行，切换后需重启应用。",
                                                                          ". These apps will need another proxy. Restart any running apps after changing their settings."))
                            .font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(11)
                        .background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border).allowsHitTesting(false))
                }
                if asksForCredentials {
                    RemoteCredentialsView(language: language, credentials: $credentials, sudo: needsSudo)
                } else if needsSudo {
                    RemoteTextField(label: copy("sudo 密码", "sudo password"), value: $credentials.sudoPassword, secure: true)
                }
            }
        } left: {
            if !busy { RemoteButton(copy("取消", "Cancel")) { navigate(.manage(profile.id)) }.keyboardShortcut(.cancelAction) }
        } right: {
            if busy { RemoteButton(copy("正在卸载", "Uninstalling")) {}.disabled(true) }
            else {
                RemoteButton(error == nil ? copy("确认卸载", "Confirm uninstall") : copy("重试卸载", "Retry uninstall"),
                             icon: "trash", kind: .destructive, action: run)
            }
        }.onExitCommand { if !busy { navigate(.manage(profile.id)) } }
    }

    private func run() {
        guard !busy else { return }
        let preferred = asksForCredentials ? nil : profile.preferredMaintenanceLogin
        if !asksForCredentials && preferred == nil { asksForCredentials = true; return }
        let profile = profile, credentials = credentials
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                let removedPassword = try await Task.detached {
                    let login = try preferred?.resolve(for: profile.id, sudoPassword: credentials.sudoPassword) ?? credentials
                    let reply = try RemoteProxyClient.perform(.uninstall, ssh: profile.ssh, key: profile.key, credentials: login)
                    guard reply.events.contains("removed") else { throw RemoteProxyError.recoveryRequired }
                    return profile.passwordRemembered == nil || RemotePasswordStore.remove(for: profile.id)
                }.value
                let users = store.remoteUsers(profile).map(\.name).joined(separator: "、")
                store.removeRemote(profile)
                var notice = copy("已卸载 \(profile.name) 的 GOST 代理。", "Uninstalled the GOST proxy on \(profile.name).")
                if !users.isEmpty { notice += copy("\(users) 需要重新选择代理。", " Choose another proxy for \(users).") }
                if !removedPassword { notice += copy("请在钥匙串中移除该服务器的 SSH 密码。", " Remove the saved SSH password in Keychain.") }
                store.remoteNotice = notice
                navigate(nil)
            } catch {
                let problem = error as? RemoteProxyError ?? .connection
                switch problem {
                case .deployment("permission") where profile.ssh.user != "root":
                    needsSudo = true
                case .passwordUnavailable, .credentials, .invalidConnection:
                    asksForCredentials = true
                    if let preferred { self.credentials = preferred.promptCredentials(sudoPassword: credentials.sudoPassword) }
                default: break
                }
                self.error = problem.message(language)
            }
        }
    }
}

@MainActor
private struct RemoteResultView: View {
    let profile: RemoteProxyProfile
    let result: RemoteOperationResult
    let language: AppLanguage
    let navigate: (RemoteDialogRoute?) -> Void

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }

    var body: some View {
        RemoteDialogFrame(title: result.action.title(language), subtitle: profile.name + " · " + profile.ssh.host) {
            RemoteNotice(text: result.detail, tone: result.tone.noticeTone, heading: result.title)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow { Text(copy("GOST 版本", "GOST version")); Text(remoteVersionText(result.version, confirmed: result.versionConfirmed, language: language)).monospaced() }
                GridRow { Text(copy("服务状态", "Service status")); Text(result.status) }
                GridRow { Text(copy("完成时间", "Finished at")); Text(result.at.formatted(date: .omitted, time: .shortened)).monospaced() }
            }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(11).background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
        } left: {
            if result.next != nil { RemoteButton(copy("完成", "Done")) { navigate(.manage(profile.id)) } }
        } right: {
            if let next = result.next {
                let title = result.tone == .success && result.action == .checkUpdate
                    ? next.targetVersion.map { TargetUpdateCopy.label($0, language: language) } : nil
                RemoteButton(title ?? copy("重试", "Retry"), kind: .primary) { navigate(.operation(profile.id, next)) }
            } else {
                RemoteButton(copy("完成", "Done"), kind: .primary) { navigate(.manage(profile.id)) }
            }
        }.onExitCommand { navigate(.manage(profile.id)) }
    }
}

private extension RemoteOperationResult.Tone {
    var noticeTone: RemoteTone {
        switch self { case .success: return .good; case .warning: return .warn; case .failure: return .bad }
    }
}

@MainActor
private struct RemoteOperationView: View {
    @ObservedObject var store: LauncherStore
    let profile: RemoteProxyProfile
    let action: RemoteMaintenanceAction
    let navigate: (RemoteDialogRoute?) -> Void
    let liveChecks: Bool
    @RemoteViewState private var credentials = RemoteSSHCredentials()
    @RemoteViewState private var allow = ""
    @RemoteViewState private var verifiedFingerprint = false
    @RemoteViewState private var busy = false
    @RemoteViewState private var message: String?
    @RemoteViewState private var failure = false
    @RemoteViewState private var replacementKey: RemoteHostKey?
    @RemoteViewState private var editingLogin = false
    @RemoteViewState private var needsSudo = false

    private var language: AppLanguage { store.current.language }
    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(language, zh, en) }

    private var preferredLogin: RemoteSSHLogin? {
        action == .hostKey || editingLogin ? nil : profile.preferredMaintenanceLogin
    }

    private var actionLabel: String {
        switch action {
        case .access: return copy("保存规则", "Save rule")
        case .update: return copy("开始更新", "Start update")
        case .hostKey: return copy("保存新指纹", "Save new fingerprint")
        default: return action.title(language)
        }
    }

    var body: some View {
        let affected = action == .stop || action == .restart || action.targetVersion != nil ? store.remoteUsers(profile) : []
        let title = action.targetVersion.map { TargetUpdateCopy.label($0, language: language) } ?? action.title(language)
        RemoteDialogFrame(title: title, subtitle: profile.name + " · " + profile.ssh.host) {
            if busy {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text(progressText).font(.system(size: 13))
                }.frame(maxWidth: .infinity, alignment: .leading).padding(11)
                    .background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
            } else {
                if let message { RemoteNotice(text: message, tone: failure ? .bad : .good) }
                if let target = action.targetVersion {
                    HStack(spacing: 8) {
                        RemoteTile(label: copy("已安装", "Installed"), value: remoteVersionText(profile.version, confirmed: store.remoteVersionReads.contains(profile.id), language: language), mono: true)
                        RemoteTile(label: copy("将更新到", "Update to"), value: target, mono: true)
                    }
                    if store.remoteChecks[profile.id]?.stopped == true {
                        RemoteNotice(text: copy("将临时启动代理进行验证，完成后恢复停止状态。", "The proxy will start for verification and return to its stopped state."))
                    }
                }
                if action != .checkUpdate || preferredLogin == nil { RemoteNotice(text: action.description(language)) }
                if action == .access {
                    RemoteTile(label: copy("当前允许来源", "Current allowed source"), value: profile.settings.allow, mono: true)
                    RemoteTextField(label: copy("新客户端 IP / CIDR", "New client IP / CIDR"), value: $allow, mono: true)
                }
                if !affected.isEmpty {
                    RemoteNotice(text: affected.map(\.name).joined(separator: "、"), tone: .warn,
                                 heading: copy("受影响的应用", "Affected apps"))
                }
                if let replacementKey {
                    fingerprintBox(profile.key.fingerprint + "\n" + replacementKey.fingerprint)
                    Toggle(copy("我已核对新指纹", "I verified the new fingerprint"), isOn: $verifiedFingerprint)
                        .toggleStyle(.checkbox).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                if action != .hostKey || replacementKey != nil {
                    if let preferredLogin {
                        HStack {
                            Text(loginLabel(preferredLogin)).font(.system(size: 12))
                            Spacer()
                            RemoteButton(copy("更换登录凭据", "Use different credentials")) { editLogin(preferredLogin) }
                        }
                        if needsSudo {
                            RemoteTextField(label: copy("sudo 密码", "sudo password"), value: $credentials.sudoPassword, secure: true)
                        }
                    } else {
                        RemoteCredentialsView(language: language, credentials: $credentials, sudo: needsSudo)
                    }
                }
            }
        } left: {
            if !busy { RemoteButton(copy("返回管理", "Back to management")) { navigate(.manage(profile.id)) } }
        } right: {
            if busy { RemoteButton(copy("处理中…", "Working…")) {}.disabled(true) }
            else if action == .hostKey && replacementKey == nil {
                RemoteButton(copy("读取服务器指纹", "Read host fingerprint"), kind: .primary, action: scanKey).disabled(busy)
            } else {
                RemoteButton(actionLabel, kind: .primary, action: run)
                    .disabled(busy || (action == .hostKey && !verifiedFingerprint))
            }
        }
        .disabled(busy)
        .onAppear { allow = profile.settings.allow }
        .task { if liveChecks && action == .checkUpdate && preferredLogin != nil { run() } }
        .onExitCommand { if !busy { navigate(.manage(profile.id)) } }
    }

    private var progressText: String {
        switch action {
        case .checkUpdate: return copy("正在读取已安装版本并检查更新…", "Reading the installed version and checking for updates…")
        case .update: return copy("正在安装并验证 GOST…", "Installing and verifying GOST…")
        case .restart: return copy("正在重启并验证代理…", "Restarting and verifying the proxy…")
        case .start: return copy("正在启动并验证代理…", "Starting and verifying the proxy…")
        case .stop: return copy("正在停止并确认服务状态…", "Stopping and verifying service status…")
        default: return copy("正在执行服务器操作…", "Running the server operation…")
        }
    }

    private func loginLabel(_ login: RemoteSSHLogin) -> String {
        switch login.method {
        case .password: return copy("使用已记住的 SSH 密码", "Using the remembered SSH password")
        case .agent: return copy("使用系统 SSH agent", "Using the system SSH agent")
        case .keyFile: return copy("使用已配置的 SSH Key", "Using the configured SSH key")
        }
    }

    private func editLogin(_ login: RemoteSSHLogin) {
        credentials = login.promptCredentials(sudoPassword: credentials.sudoPassword)
        editingLogin = true
    }

    private func scanKey() {
        busy = true; message = nil
        let address = profile.ssh
        Task {
            defer { busy = false }
            do {
                let key = try await Task.detached { try RemoteProxyClient.scan(address) }.value
                failure = false
                if key == profile.key { message = copy("服务器指纹与已保存记录一致。", "The server fingerprint matches the saved key.") }
                else { replacementKey = key; verifiedFingerprint = false }
            } catch { show(error) }
        }
    }

    private func run() {
        guard !busy, action != .hostKey || (replacementKey != nil && verifiedFingerprint) else { return }
        var planned = profile
        let entered = credentials
        let preferred = preferredLogin
        do {
            if action == .access {
                let old = planned.settings
                planned.settings = try RemoteProxySettings(host: old.endpoint.host, port: String(old.endpoint.port), allow: allow,
                    socksPort: old.socksPort.map(String.init), useIPCertificate: old.useIPCertificate, sshPort: planned.ssh.port)
            }
            if let replacementKey { planned.key = replacementKey }
            if preferred == nil { try entered.validate() }
        } catch { show(error); return }
        if let target = action.targetVersion,
           store.remoteGostChecks[profile.id]?.outcome != .available(target) || RemoteGostPolicy.bundled?.version != target {
            finish(.warning, copy("更新状态已变化", "Update availability changed"),
                   copy("请重新检查可用版本。", "Check for an available version again."), profile: profile, next: .checkUpdate)
            return
        }
        let draft = planned
        busy = true; message = nil
        if action == .checkUpdate { store.remoteGostChecks.removeValue(forKey: profile.id) }
        Task {
            defer { busy = false }
            do {
                let login = try await Task.detached {
                    try preferred?.resolve(for: draft.id, sudoPassword: entered.sudoPassword) ?? entered
                }.value
                do {
                    try await perform(draft, login: login, selectedKey: preferred == nil && entered.method != .password ? RemoteSSHLogin(entered) : nil)
                } catch {
                    await completeFailure(error, login: login)
                }
            } catch { show(error) }
        }
    }

    private func observe(_ action: RemoteProxyAction, on profile: RemoteProxyProfile, login: RemoteSSHCredentials,
                         target: String? = nil) async throws -> (RemoteProxyReply, RemoteProxyHealth) {
        try await Task.detached {
            try RemoteProxyClient.observe(action, on: profile, credentials: login, expectedVersion: target)
        }.value
    }

    private func perform(_ planned: RemoteProxyProfile, login: RemoteSSHCredentials, selectedKey: RemoteSSHLogin?) async throws {
        var updated = planned
        var priorVersion = planned.version
        if let target = action.targetVersion {
            let (before, beforeHealth) = try await observe(.status, on: planned, login: login)
            store.recordRemoteObservation(before, health: beforeHealth, in: &updated)
            guard before.statusKnown, let installed = before.version, let current = ReleaseVersion(installed), let available = ReleaseVersion(target) else {
                throw RemoteProxyError.deployment("version-unreadable")
            }
            if current > available { throw RemoteProxyError.deployment("version-changed") }
            if current == available {
                finish(.success, copy("已安装该版本", "Version already installed"), copy("服务器当前安装 GOST \(installed)。", "This server is running GOST \(installed)."), profile: updated)
                return
            }
            priorVersion = installed
        }
        let (reply, health) = try await observe(action.command ?? .status, on: updated, login: login, target: action.targetVersion)
        if let selectedKey { updated.sshLogin = selectedKey }
        if action == .hostKey, profile.passwordRemembered == true {
            RemotePasswordStore.remove(for: profile.id)
            updated.passwordRemembered = false
            if updated.sshLogin?.method == .password { updated.sshLogin = nil }
        }
        store.recordRemoteObservation(reply, health: health, in: &updated)
        switch action {
        case .checkUpdate:
            await checkRelease(installed: reply.events.contains("pending") ? nil : reply.version, profile: updated)
        case .update(let target):
            guard reply.version == target, reply.statusKnown else { throw RemoteProxyError.recoveryRequired }
            if reply.events.contains("up-to-date") {
                finish(.success, copy("已安装该版本", "Version already installed"), copy("服务器当前安装 GOST \(target)。", "This server is already on GOST \(target)."), profile: updated)
                return
            }
            let stopped = reply.events.contains("stopped")
            let verified = stopped || health.forwarding
            let verifiedText = stopped ? copy("代理验证已通过，服务已恢复停止状态。", "The proxy verified successfully and returned to its stopped state.")
                : copy("服务和代理连通性均已验证。", "The service and proxy connectivity are verified.")
            let detail = copy("GOST \(priorVersion) → \(target)。", "GOST \(priorVersion) → \(target). ")
                + (verified ? verifiedText : copy("代理连通性验证未通过。", "The proxy connectivity check failed."))
            finish(verified ? .success : .warning, copy("已更新到 \(target)", "Updated to \(target)"), detail, profile: updated)
        case .start, .restart:
            let isRestart = action == .restart
            if !reply.statusKnown {
                finish(.warning, copy("无法确认服务状态", "Could not confirm service status"),
                       copy("服务器未返回明确的运行状态，请重新检查。", "The server did not return a definite service state."), profile: updated, next: action)
            } else if reply.events.contains("stopped") {
                finish(.failure, isRestart ? copy("重启服务失败", "Service restart failed") : copy("启动服务失败", "Service start failed"),
                       copy("已确认 GOST 服务仍处于停止状态。", "The GOST service is still stopped."), profile: updated, next: action)
            } else if health.forwarding {
                finish(.success, isRestart ? copy("服务重启成功", "Service restarted") : copy("服务启动成功", "Service started"),
                       copy("代理连通性已验证。", "Proxy connectivity is verified."), profile: updated)
            } else {
                finish(.warning, isRestart ? copy("服务已重启，代理仍不可用", "Restarted, but the proxy is unreachable")
                       : copy("服务已启动，代理仍不可用", "Started, but the proxy is unreachable"),
                       copy("已确认 GOST 进程运行，代理连通性检查未通过。", "GOST is running, but the proxy connectivity check failed."),
                       profile: updated, next: action)
            }
        case .stop:
            if reply.statusKnown && reply.events.contains("stopped") {
                finish(.success, copy("服务已停止", "Service stopped"),
                       copy("已确认 GOST 服务停止。可在管理页重新启动。", "GOST has stopped. You can start it again from Manage."), profile: updated)
            } else {
                finish(.warning, copy("未确认服务已停止", "Stop could not be confirmed"),
                       copy("服务器未确认 GOST 已停止。请检查服务状态后重试。", "The server did not confirm that GOST stopped. Check the service and retry."),
                       profile: updated, next: .stop)
            }
        case .access:
            finish(health.forwarding ? .success : .warning, copy("访问规则已保存", "Access rule saved"),
                   health.forwarding ? copy("已验证代理连通性。", "Proxy connectivity is verified.")
                       : copy("当前代理连通性检查未通过。", "The current proxy connectivity check failed."), profile: updated)
        case .hostKey: navigate(.manage(profile.id))
        case .uninstall: break
        }
    }

    private func checkRelease(installed: String?, profile: RemoteProxyProfile) async {
        let outcome: RemoteGostUpdate
        if let installed {
            let release = try? await RemoteGostRelease.fetch()
            outcome = release?.outcome(installed: installed, machine: profile.machine, policy: RemoteGostPolicy.bundled) ?? .failed
        } else { outcome = .unreadable }
        store.remoteGostChecks[profile.id] = .init(date: Date(), outcome: outcome)
        switch outcome {
        case .current:
            finish(.success, copy("已是最新版本", "Up to date"), copy("当前安装 GOST \(profile.version)。", "GOST \(profile.version) is installed."), profile: profile)
        case .available(let version):
            finish(.success, copy("发现新版本", "Update available"), copy("已安装 \(profile.version)，可更新到 \(version)。", "Installed: \(profile.version). Update available: \(version)."),
                   profile: profile, next: .update(version))
        case .unsupported(let version):
            finish(.warning, copy("GOST \(version) 已发布", "GOST \(version) released"),
                   copy("这个版本的启动器暂不支持安装 \(version)。", "This version of the launcher cannot install \(version)."), profile: profile)
        case .failed:
            finish(.failure, copy("检查更新失败", "Update check failed"), copy("暂时无法获取 GOST 发布信息。可以稍后重试。", "GOST release information is unavailable. Try again later."),
                   profile: profile, next: .checkUpdate)
        case .unreadable:
            finish(.warning, copy("未能读取已安装版本", "Installed version unavailable"),
                   copy("无法核对服务器上的 GOST 版本。请检查服务器后重试。", "The installed version could not be verified. Check the server and retry."), profile: profile, next: .checkUpdate)
        }
    }

    private func completeFailure(_ error: Error, login: RemoteSSHCredentials) async {
        let problem = error as? RemoteProxyError ?? .connection
        switch problem {
        case .passwordUnavailable, .credentials, .invalidConnection, .deployment("permission"):
            show(problem); return
        default: break
        }
        var current = store.remoteProfiles.first { $0.id == profile.id } ?? profile
        if action == .checkUpdate {
            store.remoteVersionReads.remove(profile.id)
            store.remoteGostChecks[profile.id] = .init(date: Date(), outcome: .unreadable)
            finish(.warning, copy("未能读取已安装版本", "Installed version unavailable"),
                   problem.message(language), profile: current, next: .checkUpdate)
            return
        }
        if action.targetVersion != nil {
            switch problem {
            case .rolledBack, .proxyFailed:
                if let (reply, health) = try? await observe(.status, on: current, login: login) {
                    store.recordRemoteObservation(reply, health: health, in: &current)
                } else { markUnconfirmed() }
                finish(.failure, copy("更新失败，已恢复旧版本", "Update failed · previous version restored"),
                       problem.message(language), profile: current, next: .checkUpdate)
                return
            case .deployment("version-changed"), .deployment("version-unreadable"):
                store.remoteGostChecks.removeValue(forKey: profile.id)
                finish(.warning, copy("更新状态已变化", "Update availability changed"), problem.message(language), profile: current, next: .checkUpdate)
                return
            default: break
            }
        }
        if case .deployment("service") = problem, action == .start || action == .restart || action == .stop,
           let (reply, health) = try? await observe(.status, on: current, login: login), reply.statusKnown {
            store.recordRemoteObservation(reply, health: health, in: &current)
            finish(.failure, copy("\(action.title(language))失败", "\(action.title(language)) failed"),
                   problem.message(language), profile: current, next: action)
            return
        }
        switch problem {
        case .connection, .timeout, .recoveryRequired, .deployment("service"):
            markUnconfirmed()
            let title = action.targetVersion != nil ? copy("无法确认更新结果", "Update result unconfirmed") : copy("无法确认操作结果", "Operation result unconfirmed")
            finish(.failure, title, problem.message(language), profile: current, next: action.targetVersion == nil ? action : .checkUpdate)
        default:
            finish(.failure, copy("\(action.title(language))失败", "\(action.title(language)) failed"), problem.message(language),
                   profile: current, next: action.targetVersion == nil ? action : .checkUpdate)
        }
    }

    private func markUnconfirmed() {
        store.remoteVersionReads.remove(profile.id)
        store.remoteGostChecks.removeValue(forKey: profile.id)
        store.remoteChecks[profile.id] = .init(at: Date(), health: .stopped, uncertain: true)
    }

    private func finish(_ tone: RemoteOperationResult.Tone, _ title: String, _ detail: String,
                        profile: RemoteProxyProfile, next: RemoteMaintenanceAction? = nil) {
        let status = RemoteServerDisplay(check: store.remoteChecks[profile.id], language: language).title
        store.remoteOperations[profile.id] = .init(action: action, tone: tone, title: title, detail: detail, at: Date(),
                                                  version: profile.version, versionConfirmed: store.remoteVersionReads.contains(profile.id), status: status, next: next)
        navigate(.result(profile.id))
    }

    private func show(_ error: Error) {
        let problem = error as? RemoteProxyError ?? .connection
        switch problem {
        case .deployment("permission") where profile.ssh.user != "root":
            needsSudo = true
        case .passwordUnavailable, .credentials, .invalidConnection:
            if let preferredLogin { editLogin(preferredLogin) }
        default: break
        }
        failure = true; message = problem.message(language)
    }
}

@MainActor
private struct RemoteAppReport: View {
    @ObservedObject var model: LauncherModel

    var body: some View {
        RemoteDialogFrame(title: RemoteCopy.text(model.language, "连接详细报告", "Connection report"), subtitle: model.kind.name) {
            ScrollView { fingerprintBox(model.details) }.frame(maxHeight: 250)
        } left: {
            RemoteButton(model.text("复制报告"), kind: .link) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.details, forType: .string)
            }
        } right: {
            RemoteButton(model.text("完成"), kind: .primary) { model.showDetails = false }
        }
        .onExitCommand { model.showDetails = false }
    }
}
