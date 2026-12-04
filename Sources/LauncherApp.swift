import SwiftUI
import AppKit

// Native colors and spacing shared by the app cards and the approved remote proxy screens.
enum Palette {
    private static func adaptive(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    static let accent = adaptive(0x6bdcc0, 0x07654f)
    static let canvas = adaptive(0x202624, 0xf7faf8)
    static let sidebar = adaptive(0x1f2523, 0xeef4f0)
    static let surface = adaptive(0x1c211f, 0xffffff)
    static let field = adaptive(0x252d29, 0xf0f5f2)
    static let tile = adaptive(0x25302c, 0xeff6f2)
    static let border = adaptive(0x37423c, 0xd5e1db)
    static let ink = adaptive(0xeaf0ec, 0x192720)
    static let muted = adaptive(0xa8b4ad, 0x495c51)
    static let faint = adaptive(0x8d9a93, 0x53675c)
    static let selected = adaptive(0x243d35, 0xd9efe5)
    static let action = adaptive(0x1b725d, 0x116c55)
    static let link = adaptive(0x8abdfb, 0x1b5b96)
    static let amber = adaptive(0xf2c382, 0x80501a)
    static let warning = adaptive(0x392f23, 0xfbecd6)
    static let red = adaptive(0xffadab, 0x9d2e2c)
    static let error = adaptive(0x412a29, 0xfbe6e4)
    static let tool = muted
    static let shadow = Color.black.opacity(0.37)
    static let scrim = Color(red: 7/255, green: 11/255, blue: 9/255).opacity(0.66)
}

struct Surface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 16).padding(.vertical, 15)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Palette.border).allowsHitTesting(false))
    }
}

struct LauncherFooter: View {
    @ObservedObject var model: LauncherModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) { RemoteGlyph(name: "macwindow", size: 12); Text(model.text("关闭窗口后，仍可从菜单栏访问")) }
            Text(model.text("独立项目，与 OpenAI 无隶属或背书关系；商标归各自权利人所有。"))
        }.font(.system(size: 10)).foregroundStyle(Palette.faint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 5).padding(.bottom, 10)
    }
}

struct LauncherView: View {
    @ObservedObject var model: LauncherModel
    var targetUpdate: String? = nil
    var remoteProfiles: [RemoteProxyProfile] = []
    @RemoteViewState private var remoteDraft: UUID?

    private func copy(_ zh: String, _ en: String) -> String { RemoteCopy.text(model.language, zh, en) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    controlCard
                    settingsCard
                    diagnosticsCard
                }.padding(.horizontal, 23).padding(.top, 23).padding(.bottom, 14)
            }
            LauncherFooter(model: model)
        }
        .frame(minWidth: 660, maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.canvas).tint(Palette.accent)
        .environment(\.locale, model.language.locale)
        .onAppear { remoteDraft = model.remoteSelection }
        .onChange(of: model.remoteSelection) { remoteDraft = $0 }
        .alert(model.message, isPresented: $model.isError) { Button(model.text("完成"), role: .cancel) {} }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.kind.name).font(.system(size: 27, weight: .bold)).tracking(-0.55).frame(minHeight: 32.4)
                Text(model.text("独立连接，轻松启动")).font(.system(size: 12)).foregroundStyle(Palette.muted).frame(minHeight: 17.8)
            }
            Spacer()
            Text(model.version).font(.system(size: 11)).foregroundStyle(Palette.faint)
            if let targetUpdate { TargetUpdateBadge(model: model, version: targetUpdate) }
        }.padding(.bottom, 2)
    }

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.text("连接，从这里开始。")).font(.system(size: 18, weight: .bold)).frame(minHeight: 26.6)
                    Text(copy("仅为兼容应用传入设置。", "Applies settings to compatible apps.")).font(.system(size: 11)).foregroundStyle(Palette.faint)
                }
                Spacer()
                RemoteChip(title: model.text(model.running ? "运行中" : "未运行"), tone: model.running ? .good : .neutral)
            }
            HStack(spacing: 8) {
                HStack(spacing: 8) { RemoteGlyph(name: model.kind.symbol); Text(model.kind.name) }.font(.system(size: 13, weight: .semibold))
                Rectangle().fill(Palette.border).frame(height: 1)
                RemoteGlyph(name: "arrow.right").foregroundStyle(Palette.accent)
                Text(model.endpointLabel).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.accent)
                    .lineLimit(1).truncationMode(.middle).help(model.endpointLabel)
                Text(model.isHTTPSRoute ? copy("HTTPS 代理", "HTTPS proxy") : model.text("HTTP 代理")).font(.system(size: 11)).foregroundStyle(Palette.faint)
            }.ifNetworkDirection(true).padding(.horizontal, 10).frame(minHeight: 38)
                .background(Palette.tile, in: RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 8) {
                Button(action: model.start) { Label(model.text("启动 ChatGPT"), systemImage: "play.fill") }
                    .buttonStyle(RemoteButtonStyle(kind: .primary, expand: true)).disabled(model.busy || model.running)
                Button(action: model.stop) { Label(model.text("停止 ChatGPT"), systemImage: "stop.fill") }
                    .buttonStyle(RemoteButtonStyle(expand: true)).disabled(model.busy || !model.running)
            }
        }.modifier(Surface())
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel(model.text("代理设置"), icon: "slider.horizontal.3")
                Spacer()
                Text(model.text("更改后需重新启动 ChatGPT")).font(.system(size: 11)).foregroundStyle(Palette.faint)
            }.padding(.bottom, 4)
            HStack(alignment: .bottom, spacing: 9) {
                RemoteSelectField(label: copy("代理来源", "Proxy source"), selection: $remoteDraft, choices: sourceChoices)
                    .layoutPriority(1).frame(minWidth: 140, maxWidth: 232)
                if let profile = remoteProfiles.first(where: { $0.id == remoteDraft }) {
                    RemoteField(label: copy("HTTPS 代理入口", "HTTPS endpoint")) {
                        Text(profile.settings.endpoint.url).font(.system(size: 13, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(RemoteFieldChrome()).ifNetworkDirection(true).help(profile.settings.endpoint.url)
                    }
                } else {
                    RemoteTextField(label: model.text("代理地址"), value: $model.host, mono: true)
                    RemoteTextField(label: model.text("端口"), value: $model.port, mono: true).frame(width: 90)
                }
                RemoteButton(model.text("保存设置")) {
                    model.save(source: remoteProfiles.first { $0.id == remoteDraft }, selected: remoteDraft)
                }
            }
            if model.proxyChangeNeedsRestart {
                RemoteNotice(text: copy("设置已保存，当前进程仍使用启动时的代理。重启应用后生效。", "Settings saved. The current process keeps its original proxy until you restart the app."), tone: .warn)
            }
            HStack(spacing: 7) {
                RemoteGlyph(name: "macwindow", size: 12).foregroundStyle(Palette.faint)
                Text(model.appPath).fontDesign(.monospaced).ifNetworkDirection(true).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 12)
                Button(model.text("选择应用"), action: model.chooseApplication).buttonStyle(RemoteButtonStyle(kind: .link, compact: true))
            }.font(.system(size: 11)).foregroundStyle(Palette.faint)
        }.modifier(Surface()).disabled(model.busy)
    }

    private var sourceChoices: [(UUID?, String)] {
        var choices = [(UUID?.none, copy("手动代理", "Manual proxy"))] + remoteProfiles.map { (Optional($0.id), $0.name) }
        if let current = remoteDraft, !remoteProfiles.contains(where: { $0.id == current }) {
            choices.append((current, copy("远程代理已缺失", "Remote proxy missing")))
        }
        return choices
    }

    private var diagnosticsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel(model.text("连接检查"), icon: "waveform.path.ecg")
                Spacer()
                Button(action: model.refresh) { Label(model.text("查看代理情况"), systemImage: "arrow.clockwise") }
                    .buttonStyle(RemoteButtonStyle(kind: .link, compact: true)).disabled(model.busy)
            }.padding(.bottom, 4)
            HStack(spacing: 8) {
                RemoteTile(label: model.text("代理连通"), value: model.proxyStatus, endpoint: model.proxyOK)
                RemoteTile(label: model.text("启动参数"), value: model.parameterStatus)
                RemoteTile(label: model.text("实际连接"), value: model.connectionStatus)
            }
            Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 1)
            HStack {
                Text(model.text("后台服务"))
                Spacer()
                Text(model.backendStatus)
                    .foregroundStyle(model.kind == .kiroCrew && model.backendOK ? Palette.accent : Palette.faint)
            }.font(.system(size: 11)).foregroundStyle(Palette.faint)
            HStack {
                Text(model.checkedAt.map { model.text("最近检查 ") + $0.formatted(date: .omitted, time: .standard) }
                     ?? copy("连接结果是即时快照。", "Connection results are point-in-time snapshots."))
                    .font(.system(size: 11)).foregroundStyle(Palette.faint)
                Spacer()
                Button(model.text("详细报告")) { model.showDetails = true }.buttonStyle(RemoteButtonStyle(kind: .link, compact: true))
                    .disabled(model.checkedAt == nil)
            }
        }.modifier(Surface())
    }

    private func sectionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            RemoteGlyph(name: icon).foregroundStyle(Palette.accent)
            Text(title).font(.system(size: 15, weight: .semibold))
        }
    }
}

// Lucide languages / sun-moon, ISC. Exact 24-unit vectors from the approved mockup.
private enum HeaderIconKind { case languages, sunMoon }
private struct HeaderIcon: View {
    let kind: HeaderIconKind
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Native macOS Menu labels accept images, not an arbitrary Shape hierarchy.
        Image(nsImage: artwork).renderingMode(.original).frame(width: 32, height: 32)
    }
    private var artwork: NSImage {
        let ink = scheme == .dark ? NSColor(calibratedRed: 161/255, green: 177/255, blue: 168/255, alpha: 1)
            : NSColor(calibratedRed: 93/255, green: 112/255, blue: 102/255, alpha: 1)
        return NSImage(size: NSSize(width: 17, height: 17), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(HeaderGlyph(kind: kind).path(in: rect).cgPath)
            context.setStrokeColor(ink.cgColor)
            context.setLineWidth(17 * 2 / 24); context.setLineCap(.round); context.setLineJoin(.round)
            context.strokePath()
            return true
        }
    }
}
private struct HeaderGlyph: Shape {
    let kind: HeaderIconKind
    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch kind {
        case .languages:
            for points: [CGPoint] in [
                [CGPoint(x: 5, y: 8), CGPoint(x: 11, y: 14)],
                [CGPoint(x: 4, y: 14), CGPoint(x: 10, y: 8), CGPoint(x: 12, y: 5)],
                [CGPoint(x: 2, y: 5), CGPoint(x: 14, y: 5)],
                [CGPoint(x: 7, y: 2), CGPoint(x: 8, y: 2)],
                [CGPoint(x: 22, y: 22), CGPoint(x: 17, y: 12), CGPoint(x: 12, y: 22)],
                [CGPoint(x: 14, y: 18), CGPoint(x: 20, y: 18)]
            ] { path.move(to: points[0]); points.dropFirst().forEach { path.addLine(to: $0) } }
        case .sunMoon:
            path.move(to: CGPoint(x: 12, y: 2))
            path.addLine(to: CGPoint(x: 12, y: 4))
            path.move(to: CGPoint(x: 14.837, y: 16.385))
            path.addCurve(to: CGPoint(x: 8.534021207, y: 20.982978148), control1: CGPoint(x: 14.155249457, y: 19.260877945), control2: CGPoint(x: 11.480721058, y: 21.211927368))
            path.addCurve(to: CGPoint(x: 3.016894582, y: 15.466615351), control1: CGPoint(x: 5.587321357, y: 20.754028929), control2: CGPoint(x: 3.246251788, y: 18.413283474))
            path.addCurve(to: CGPoint(x: 7.614000000, y: 9.163000000), control1: CGPoint(x: 2.787537376, y: 12.519947228), control2: CGPoint(x: 4.738216476, y: 9.845148719))
            path.addCurve(to: CGPoint(x: 8.329000000, y: 10.411000000), control1: CGPoint(x: 8.238000000, y: 9.016000000), control2: CGPoint(x: 8.584000000, y: 9.823000000))
            path.addCurve(to: CGPoint(x: 9.172095199, y: 14.827744581), control1: CGPoint(x: 7.677633904, y: 11.916829253), control2: CGPoint(x: 8.011855714, y: 13.667725673))
            path.addCurve(to: CGPoint(x: 13.589000000, y: 15.670000000), control1: CGPoint(x: 10.332334685, y: 15.987763489), control2: CGPoint(x: 12.083294620, y: 16.321652391))
            path.addCurve(to: CGPoint(x: 14.837000000, y: 16.385000000), control1: CGPoint(x: 14.178000000, y: 15.415000000), control2: CGPoint(x: 14.985000000, y: 15.760000000))
            path.move(to: CGPoint(x: 16, y: 12))
            path.addCurve(to: CGPoint(x: 12.000000000, y: 8.000000000), control1: CGPoint(x: 16.000000000, y: 9.790861001), control2: CGPoint(x: 14.209138999, y: 8.000000000))
            path.move(to: CGPoint(x: 19, y: 5))
            path.addLine(to: CGPoint(x: 17.744, y: 6.256))
            path.move(to: CGPoint(x: 20, y: 12))
            path.addLine(to: CGPoint(x: 22, y: 12))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

private struct SharedLanguagePicker: View {
    @ObservedObject var store: LauncherStore
    var body: some View {
        Menu {
            Button { store.setLanguage(nil) } label: {
                if store.current.followsSystem { Label(store.current.text("跟随系统"), systemImage: "checkmark") }
                else { Text(store.current.text("跟随系统")) }
            }
            Divider()
            ForEach(AppLanguage.allCases) { language in
                Button { store.setLanguage(language) } label: {
                    if !store.current.followsSystem && store.current.language == language { Label(language.label, systemImage: "checkmark") }
                    else { Text(language.label) }
                }
            }
        } label: { HeaderIcon(kind: .languages) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width: 32, height: 32)
        .help(store.current.text("界面语言") + " · " + (store.current.followsSystem ? store.current.text("跟随系统") : store.current.language.label))
        .accessibilityLabel(store.current.text("界面语言"))
        .disabled(store.busy)
    }
}

private struct SharedThemePicker: View {
    @ObservedObject var store: LauncherStore
    var body: some View {
        Menu {
            ForEach(AppTheme.allCases) { theme in
                Button { store.theme = theme } label: {
                    if store.theme == theme { Label(store.current.text(theme.label), systemImage: "checkmark") }
                    else { Text(store.current.text(theme.label)) }
                }
            }
        } label: { HeaderIcon(kind: .sunMoon) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width: 32, height: 32)
        .help(store.current.text("外观") + " · " + store.current.text(store.theme.label))
        .accessibilityLabel(store.current.text("外观"))
    }
}

private struct RepositoryLink: View {
    var body: some View {
        Button { NSWorkspace.shared.open(BrandIdentity.repositoryURL) } label: {
            GitHubMark().fill(Palette.tool).frame(width: 17, height: 17)
                .frame(width: 32, height: 32).contentShape(Rectangle())
        }
            .buttonStyle(.plain).help("GitHub").accessibilityLabel("GitHub")
    }
}

private struct WindowTools: View {
    @ObservedObject var store: LauncherStore
    var body: some View {
        HStack(spacing: 4) {
            SharedLanguagePicker(store: store)
            SharedThemePicker(store: store)
            RepositoryLink()
        }.foregroundStyle(Palette.tool).tint(Palette.tool)
    }
}

private struct UpdateIndicator: View {
    @ObservedObject var store: LauncherStore
    var compact = false
    var body: some View {
        HStack(spacing: 7) {
            Text("v\(store.updates.version)").font(.system(size: 10)).foregroundStyle(.secondary)
            if !store.updates.checking, let release = store.updates.release, release.availableDownload != nil {
                Button {
                    Task { await store.updates.downloadLatest { NSWorkspace.shared.open($0) } }
                } label: {
                    Label(store.current.text("有更新"), systemImage: "arrow.up.circle")
                        .font(.system(size: 10)).padding(.horizontal, 6).padding(.vertical, 4)
                        .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(.plain).foregroundStyle(Palette.accent)
                    .help(store.current.text("有更新") + " · " + release.version)
                    .accessibilityLabel(store.current.text("有更新"))
            }
        }
    }
}

struct LauncherWindow: View {
    @ObservedObject var store: LauncherStore
    @RemoteViewState var remoteDialog: RemoteDialogRoute?
    var liveChecks = true

    private var activeDialog: RemoteDialogRoute? {
        remoteDialog ?? (store.current.showDetails ? .report(store.current.kind) : nil)
    }

    var body: some View {
        windowContent
            .disabled(activeDialog != nil)
            .allowsHitTesting(activeDialog == nil)
            .accessibilityHidden(activeDialog != nil)
            .overlay {
                if let route = activeDialog {
                    Palette.scrim.ignoresSafeArea()
                    GeometryReader { space in
                        let dialog = RemoteDialogHost(store: store, route: route, navigate: { remoteDialog = $0 }, liveChecks: liveChecks)
                            .id(route)
                        if case .manage = route {
                            let fullDialog = dialog.fixedSize(horizontal: false, vertical: true).padding(.vertical, 13)
                            ViewThatFits(in: .vertical) {
                                fullDialog
                                ScrollView { fullDialog.frame(maxWidth: .infinity) }
                            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            dialog.frame(maxHeight: min(640, space.size.height - 26))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
            .frame(minWidth: 865, minHeight: 600)
            .ignoresSafeArea(.container, edges: .top)
            .background(Palette.canvas).foregroundStyle(Palette.ink).tint(Palette.accent)
            .environment(\.layoutDirection, store.current.language.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var windowContent: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Local Route Launcher").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                HStack { Spacer(); WindowTools(store: store) }.padding(.trailing, 13)
            }.frame(height: 48).environment(\.layoutDirection, .leftToRight)
            Rectangle().fill(Palette.border).frame(height: 1)
            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(Palette.border).frame(width: 1)
                if store.showingRemote {
                    RemoteProxyView(store: store) { remoteDialog = $0 }
                } else {
                    LauncherView(model: store.current, targetUpdate: store.targetUpdate(store.current), remoteProfiles: store.remoteProfiles).id(store.selected)
                }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                BrandMark(size: 35)
                Text("Local Route\nLauncher").font(.system(size: 14, weight: .bold)).lineSpacing(-1)
            }.padding(.horizontal, 2).padding(.top, 3).padding(.bottom, 10)
            Text(store.current.text("我的应用")).font(.system(size: 10.5)).foregroundStyle(Palette.faint)
                .padding(.leading, 7).padding(.top, 3)
            ForEach(ApplicationKind.allCases) { kind in
                let model = store.models[kind]!
                let selected = !store.showingRemote && store.selected == kind
                Button { store.showingRemote = false; store.selected = kind } label: {
                    HStack(spacing: 10) {
                        RemoteGlyph(name: kind.symbol)
                            .foregroundStyle(selected ? Palette.accent : Palette.ink)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(kind.name).font(.system(size: 13, weight: .semibold))
                                if !selected, store.targetUpdate(model) != nil { Circle().fill(Palette.accent).frame(width: 5, height: 5) }
                            }
                            Text(model.text(model.running ? "运行中" : "未运行")).font(.system(size: 11))
                                .foregroundStyle(model.running ? Palette.accent : Palette.faint)
                        }
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 10).frame(minHeight: 52.5)
                        .background(selected ? Palette.selected : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
            Rectangle().fill(Palette.border).frame(height: 1).padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 3)
            Button { store.showingRemote = true } label: {
                HStack(spacing: 10) {
                    RemoteGlyph(name: "server.rack").foregroundStyle(store.showingRemote ? Palette.accent : Palette.ink)
                    Text(RemoteCopy.text(store.current.language, "远程代理", "Remote proxy")).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(String(store.remoteProfiles.count)).font(.system(size: 11)).foregroundStyle(Palette.muted)
                }.padding(.horizontal, 10).frame(minHeight: 50)
                    .background(store.showingRemote ? Palette.selected : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(store.showingRemote ? .isSelected : [])
            Spacer()
            UpdateIndicator(store: store).padding(.leading, 3)
        }.padding(.horizontal, 14).padding(.top, 23).padding(.bottom, 13)
            .frame(width: 203).background(Palette.sidebar)
    }
}

private struct TargetUpdateBadge: View {
    let model: LauncherModel
    let version: String
    var compact = false

    var body: some View {
        let title = TargetUpdateCopy.label(version, language: model.language)
        if let page = TargetReleases.officialPage(model.kind) {
            Button { NSWorkspace.shared.open(page) } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.circle")
                    Text(title).lineLimit(1)
                }
                .font(.system(size: compact ? 9 : 11))
                .padding(.horizontal, compact ? 4 : 6).padding(.vertical, 3)
                .foregroundStyle(Palette.accent)
                .background(Palette.accent.opacity(0.12), in: Capsule())
            }.buttonStyle(.plain).help(title).accessibilityLabel(title)
        }
    }
}

private struct MenuApplicationRow: View {
    @ObservedObject var model: LauncherModel
    let targetUpdate: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: model.kind.symbol).foregroundStyle(.secondary).frame(width: 22)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Text(model.kind.name).font(.system(size: 12, weight: .semibold)).layoutPriority(1)
                        if let targetUpdate { TargetUpdateBadge(model: model, version: targetUpdate, compact: true) }
                    }
                    Text(model.endpointLabel).font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).environment(\.layoutDirection, .leftToRight)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(model.text(model.running ? "运行中" : "未运行")).font(.system(size: 10)).foregroundStyle(model.running ? Palette.accent : .secondary)
                    Button(model.text(model.running ? "停止" : "启动")) { model.running ? model.stop() : model.start() }.disabled(model.busy).controlSize(.small)
                }
            }
            if model.busy || model.isError {
                Text(model.message).font(.system(size: 11)).foregroundStyle(model.isError ? .orange : .secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct MenuPanel: View {
    @ObservedObject var store: LauncherStore
    var showMain: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 9) {
                BrandMark(size: 30)
                Text("Local Route\nLauncher").font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: true, vertical: true)
                Spacer()
                WindowTools(store: store)
            }
            ForEach(ApplicationKind.allCases) { kind in
                Divider()
                MenuApplicationRow(model: store.models[kind]!, targetUpdate: store.targetUpdate(store.models[kind]!))
            }
            Divider()
            HStack(spacing: 8) {
                UpdateIndicator(store: store, compact: true)
                Spacer(minLength: 4)
                Button(store.current.text("打开主窗口"), action: showMain)
                Button(store.current.text("退出")) { NSApp.terminate(nil) }.disabled(store.busy)
            }.buttonStyle(.plain).font(.system(size: 12))
        }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14).frame(width: 340).background(Palette.canvas).tint(Palette.accent)
            .environment(\.locale, store.current.language.locale)
            .environment(\.layoutDirection, store.current.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .onAppear {
                store.models.values.forEach { $0.updateRunning() }
            }
    }
}

@MainActor
final class DockPresence {
    static let shared = DockPresence()
    private weak var mainWindow: NSWindow?
    private var observers: [NSObjectProtocol] = []

    func track(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        mainWindow = window
        window.styleMask.formUnion([.resizable, .fullSizeContentView])
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.standardWindowButton(.zoomButton)?.isEnabled = true
        prepareToShow()
        alignWindowControls(window)
        for name in [NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                DispatchQueue.main.async { if let window { self?.alignWindowControls(window) } }
            })
        }
        // Observe only the main window: dismissing the menu panel or a sheet must not hide the Dock icon.
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.mainWindow?.isVisible != true else { return }
                NSApp.setActivationPolicy(.accessory)
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.mainWindow?.isVisible == true else { return }
                self.prepareToShow()
            }
        })
    }

    private func alignWindowControls(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen) else { return }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(type), let parent = button.superview else { continue }
            // Keep the native controls/actions, centered in the single 48-point header.
            let center = parent.convert(NSPoint(x: 0, y: window.frame.height - 24), from: nil)
            let origin = NSPoint(x: button.frame.minX, y: center.y - button.frame.height / 2)
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }

    func prepareToShow() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    lazy var store = LauncherStore()
    private(set) var mainWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        showMainWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showMainWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func showMainWindow() {
        let window = mainWindow ?? makeMainWindow()
        DockPresence.shared.prepareToShow()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func makeMainWindow() -> NSWindow {
        let height = min(720, max(600, (NSScreen.main?.visibleFrame.height ?? 880) - 100))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1070, height: height),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Local Route Launcher"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        NSApp.appearance = store.theme.appearance
        let host = NSHostingView(rootView: LauncherWindow(store: store))
        host.sizingOptions = []
        window.contentView = host
        window.contentMinSize = NSSize(width: 865, height: 600)
        window.center()
        _ = window.setFrameAutosaveName("main")
        if window.setFrameUsingName("main"), window.screen == nil { window.center() }
        mainWindow = window
        DockPresence.shared.track(window)
        return window
    }
}

private struct LauncherCommands: SwiftUI.Commands {
    @ObservedObject var model: LauncherModel
    let showMain: () -> Void
    let checkTargetUpdates: () -> Void
    var body: some SwiftUI.Commands {
        CommandGroup(replacing: .appSettings) {}
        CommandGroup(replacing: .newItem) {
            Button(model.text("显示主窗口"), action: showMain).keyboardShortcut("0", modifiers: .command)
            Button(TargetUpdateCopy.check(model.language), action: checkTargetUpdates)
        }
    }
}

struct LauncherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        LauncherScenes(store: delegate.store, showMain: delegate.showMainWindow)
    }
}

private struct LauncherScenes: Scene {
    @ObservedObject var store: LauncherStore
    let showMain: () -> Void

    var body: some Scene {
        // Keep the SwiftUI command groups. AppKit owns the single main window.
        Settings { EmptyView() }.commands {
            LauncherCommands(model: store.current, showMain: showMain) { Task { await store.checkTargetUpdates() } }
        }
        MenuBarExtra {
            MenuPanel(store: store, showMain: showMain)
        } label: {
            Image(systemName: BrandIdentity.menuSymbolName)
                .accessibilityLabel(store.anyRunning ? store.current.text("Local Route Launcher：运行中") : store.current.text("Local Route Launcher：未运行"))
        }.menuBarExtraStyle(.window)
    }
}

#if !RENDER_PREVIEWS
@main
enum EntryPoint {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--diagnose") {
            do {
                let endpoint = try ProxyEndpoint(host: "127.0.0.1", port: "7890")
                let target = try TargetApplication(path: "/Applications/ChatGPT.app")
                let snapshot = try DiagnosticSnapshot.collect(target: target, endpoint: endpoint)
                print(snapshot.report(endpoint: endpoint, probe: ProxyProbe.check(endpoint)))
            } catch { print(error.localizedDescription); exit(1) }
        } else { LauncherApp.main() }
    }
}
#endif
