using System.ComponentModel;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace LocalRouteLauncher;

public sealed partial class MainWindow : Window
{
    private Settings settings;
    private readonly bool smoke;
    private bool quitting, busy, rebuilding;
    private string notice = "Ready", report = "", transport = "", arguments = "", connections = "";
    private Action? translateReport;
    private string backendStatus = "";
    private DateTimeOffset? lastCheckedAt;
    private TextBox host = null!, port = null!;
    private TextBlock status = null!, appPath = null!;
    private StackPanel panel = null!, options = null!;
    private readonly Style roundedButtonStyle = RoundedButtonStyle();
    private readonly List<Button> actions = [];
    private Button? startButton, stopButton;
    private Forms.NotifyIcon? tray;
    private Brush background = null!, card = null!, ink = null!, muted = null!, accent = null!, field = null!;
    private Brush remoteSidebar = null!, remoteLine = null!, remoteTile = null!, remoteFaint = null!, remoteSelected = null!,
        remotePrimary = null!, remoteLink = null!, remoteAmber = null!, remoteWarning = null!, remoteRed = null!, remoteError = null!;
    private readonly Dictionary<string, (string Host, string Port)> drafts = [];
    private readonly Dictionary<string, string> runningSignatures = [];
    private readonly Dictionary<string, ProxyEndpoint> launchEndpoints = [];
    private readonly System.Windows.Threading.DispatcherTimer monitor = new() { Interval = TimeSpan.FromSeconds(4) };
    private bool polling;
    private TargetApp Target => TargetApp.Get(settings.SelectedApplication);
    private string T(string key) => Strings.Get(key, settings.ResolvedLanguage).Replace("ChatGPT.exe", Target.Executable).Replace("ChatGPT", Target.Name).Replace("OpenAI", "OpenAI / Google");
    private bool Running(string id) => runningSignatures.GetValueOrDefault(id, "").Length > 0;
    private ProxyEndpoint? RouteEndpoint(string id, AppProfile profile)
    {
        if (Running(id) && launchEndpoints.TryGetValue(id, out var endpoint)) return endpoint;
        try { return Endpoint(profile); } catch (ArgumentException) { return null; }
    }
    private ProxyEndpoint? RouteEndpointForSettings()
    {
        try { return Endpoint(Profile(settings.SelectedApplication)); }
        catch (ArgumentException) { return null; }
    }
    private string Route(string id, AppProfile profile) => RouteEndpoint(id, profile)?.DisplayAddress ?? Rc("请检查代理设置", "Check proxy settings");
    private AppProfile Profile(string id) => id == settings.SelectedApplication ? new(settings.Host, settings.Port, settings.ApplicationPath, settings.RemoteProxyId) : settings.Profiles?.GetValueOrDefault(id) ?? new();
    private void SelectApp(string id)
    {
        if (busy || (id == settings.SelectedApplication && !showingRemote)) return;
        showingRemote = false;
        SaveEditorDraft();
        if (id != settings.SelectedApplication) settings = settings.Select(id);
        if (!smoke) { try { settings.Save(); } catch { notice = "OperationFailed"; } }
        ClearResults();
        Build(); RestoreDraft(); SetupTray();
    }
    private void RestoreDraft()
    {
        if (drafts.TryGetValue(settings.SelectedApplication, out var draft)) { host.Text = draft.Host; port.Text = draft.Port; }
        if (sourceDrafts.TryGetValue(settings.SelectedApplication, out var source))
            sourceChoice.SelectedItem = sourceChoice.Items.OfType<SourceOption>().FirstOrDefault(x => x.Id == source);
    }
    private void SaveEditorDraft()
    {
        drafts[settings.SelectedApplication] = (host.Text, port.Text);
        sourceDrafts[settings.SelectedApplication] = (sourceChoice.SelectedItem as SourceOption)?.Id;
    }
    private async Task Poll()
    {
        if (busy || polling || smoke) return;
        polling = true;
        try
        {
            var rows = await WindowsPlatform.Processes();
            if (busy) return;
            bool changed = false;
            foreach (var target in TargetApp.All)
            {
                var path = Profile(target.Id).ApplicationPath;
                var signature = path.Length == 0 ? "" : string.Join(",", WindowsPlatform.Roots(path, rows).Select(p => p.Pid).Order());
                if (runningSignatures.GetValueOrDefault(target.Id, "") != signature)
                {
                    changed = true;
                    runningSignatures[target.Id] = signature;
                    if (signature.Length == 0) launchEndpoints.Remove(target.Id);
                    if (target.Id == settings.SelectedApplication) ClearResults();
                }
            }
            if (changed) { SaveEditorDraft(); Build(); RestoreDraft(); SetupTray(); }
        }
        catch { /* Keep last observed state; explicit checks report unavailable process access. */ }
        finally { polling = false; }
    }
    private async Task LaunchCurrent()
    {
        if (settings.ApplicationPath.Length == 0) await Detect();
        SaveDraft();
        var endpoint = Endpoint(Profile(settings.SelectedApplication));
        await WindowsPlatform.Launch(settings.ApplicationPath, endpoint, settings.SelectedApplication);
        launchEndpoints[settings.SelectedApplication] = endpoint;
    }
    private static SolidColorBrush Color(string hex) => new((System.Windows.Media.Color)ColorConverter.ConvertFromString(hex));
    public MainWindow(bool smokeMode = false)
    {
        smoke = smokeMode;
        try { settings = smoke ? new Settings { Language = "en" } : Settings.Load(); }
        catch { settings = new Settings(); notice = "InvalidSettings"; }
        Title = "Local Route Launcher"; Width = 1070; Height = 720; MinWidth = 940; MinHeight = 640;
        WindowStyle = WindowStyle.None;
        System.Windows.Shell.WindowChrome.SetWindowChrome(this, new System.Windows.Shell.WindowChrome
        {
            CaptionHeight = 48, ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0),
            CornerRadius = new CornerRadius(10), UseAeroCaptionButtons = false
        });
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Icon = new BitmapImage(new Uri("pack://application:,,,/Brand.png"));
        FontFamily = new FontFamily("Segoe UI, Microsoft YaHei UI"); FontSize = 14;
        Build(); SetupTray();
        SourceInitialized += (_, _) => System.Windows.Interop.HwndSource.FromHwnd(new System.Windows.Interop.WindowInteropHelper(this).Handle)?.AddHook((IntPtr h, int m, IntPtr w, IntPtr l, ref bool handled) => { if (m == 0x8001) { Reveal(); handled = true; } return IntPtr.Zero; });
        Closing += OnClosing;
        if (!smoke) SystemEvents.UserPreferenceChanged += SystemAppearanceChanged;
        Closed += (_, _) => { SystemEvents.UserPreferenceChanged -= SystemAppearanceChanged; updateCancellation.Cancel(); trayWindow?.Close(); monitor.Stop(); updateTimer.Stop(); tray?.Dispose(); };
        monitor.Tick += async (_, _) => await Poll();
        if (!smoke)
        {
            monitor.Start();
            updateTimer.Tick += async (_, _) => await CheckAutomaticUpdates();
            Loaded += async (_, _) =>
            {
                if (updateTimer.IsEnabled) return;
                updateTimer.Start();
                await CheckAutomaticUpdates(startup: true);
            };
        }
        if (!smoke) Loaded += async (_, _) => { if (string.IsNullOrEmpty(settings.ApplicationPath)) await Work(Detect, "Detected"); };
    }
    public void Preview(string language, string theme) { settings = settings with { Language = language, Theme = theme }; notice = "Ready"; Build(); }
    internal void VerifyProfiles()
    {
        if (!smoke) throw new InvalidOperationException("Smoke mode required.");
        host.Text = "localhost"; port.Text = "8080"; SaveDraft();
        SelectApp("antigravity");
        if (port.Text != "7890") throw new Exception("Cross-app settings leaked");
        host.Text = "127.0.0.1"; port.Text = "7891"; SaveDraft();
        port.Text = "7892"; // Unsaved edits survive selection and language changes.
        SelectApp("antigravityIDE");
        if (port.Text != "7890") throw new Exception("IDE defaults leaked");
        SelectApp("antigravity");
        if (port.Text != "7892" || settings.Port != "7891") throw new Exception("Draft was lost or saved implicitly");
        settings = settings with { Language = "ar" }; SavePreferences();
        if (port.Text != "7892" || FlowDirection != FlowDirection.RightToLeft) throw new Exception("Global language change lost draft or RTL");
        if (host.FlowDirection != FlowDirection.LeftToRight || port.FlowDirection != FlowDirection.LeftToRight) throw new Exception("Endpoint direction changed");
        var languageMenu = tray?.ContextMenuStrip?.Items.OfType<Forms.ToolStripMenuItem>().FirstOrDefault(item => item.Text?.EndsWith(" / Language", StringComparison.Ordinal) == true);
        if (languageMenu == null || languageMenu.DropDownItems.Count != 10 || languageMenu.DropDownItems.OfType<Forms.ToolStripMenuItem>().Count(item => item.Checked) != 1)
            throw new Exception("Tray language options do not match the global preference");
        foreach (var mode in new[] { "system", "light", "dark" })
        {
            var appearanceMenu = tray?.ContextMenuStrip?.Items.OfType<Forms.ToolStripMenuItem>().Single(item => item.Name == "appearance");
            var index = mode == "system" ? 0 : mode == "light" ? 1 : 2;
            ((Forms.ToolStripMenuItem)appearanceMenu!.DropDownItems[index]).PerformClick();
            if (settings.Theme != mode || port.Text != "7892") throw new Exception("Tray theme did not preserve draft and preference");
            var updated = tray!.ContextMenuStrip!.Items.OfType<Forms.ToolStripMenuItem>().Single(item => item.Name == "appearance");
            if (!((Forms.ToolStripMenuItem)updated.DropDownItems[index]).Checked) throw new Exception("Tray theme checkmark is stale");
        }
        if (tray!.ContextMenuStrip!.Items.OfType<Forms.ToolStripMenuItem>().All(item => item.Text != "GitHub")) throw new Exception("Missing GitHub tray entry");
        SelectApp("chatgpt");
        if (port.Text != "8080") throw new Exception("Legacy app profile lost");
        settings = settings with { Language = "en" }; SavePreferences();
        var saved = settings;
        host.Text = "http://invalid";
        try { SaveDraft("unexpected.exe"); throw new Exception("Invalid draft accepted"); }
        catch (ArgumentException) { }
        if (settings != saved) throw new Exception("Failed validation changed the saved profile");
        host.Text = saved.Host;
    }
    internal async Task VerifyBusyControls()
    {
        if (!smoke) throw new InvalidOperationException("Smoke mode required.");
        host.Text = "draft.local"; port.Text = "8080";
        var original = settings;
        var completion = new TaskCompletionSource();
        var operation = Work(() => completion.Task, "Ready");
        try
        {
            if (host.IsEnabled || port.IsEnabled || options.IsEnabled || actions.Any(button => button.IsEnabled))
                throw new InvalidOperationException("Controls remained editable during an operation.");
            SetLanguage(settings.Language == "en" ? "zh-CN" : "en");
            SetTheme(settings.Theme == "dark" ? "light" : "dark");
            if (settings != original) throw new InvalidOperationException("Preferences changed during an operation.");
        }
        finally { completion.SetResult(); await operation; }
        if (!host.IsEnabled || !port.IsEnabled || !options.IsEnabled || actions.Any(button => button != startButton && button != stopButton && !button.IsEnabled) || host.Text != "draft.local" || port.Text != "8080")
            throw new InvalidOperationException("Controls or unsaved input were not restored.");
        await Work(() => throw new InvalidOperationException("Test failure"), "Ready");
        if (!host.IsEnabled || !options.IsEnabled || host.Text != "draft.local")
            throw new InvalidOperationException("Failed operation lost input or left controls disabled.");
    }
    private void SystemAppearanceChanged(object sender, UserPreferenceChangedEventArgs e)
    {
        Dispatcher.BeginInvoke(() => {
            if (quitting || busy || settings.Theme != "system") return;
            var draftHost = host.Text; var draftPort = port.Text;
            Build(); host.Text = draftHost; port.Text = draftPort; RefreshAuxiliaryWindows();
        });
    }
    private bool IsDark()
    {
        if (settings.Theme != "system") return settings.Theme == "dark";
        try { return Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) is int value && value == 0; }
        catch { return false; }
    }
    private void Build()
    {
        rebuilding = true; actions.Clear();
        bool dark = IsDark();
        background = Color(dark ? "#202624" : "#F7FAF8"); card = Color(dark ? "#1C211F" : "#FFFFFF");
        ink = Color(dark ? "#EAF0EC" : "#192720"); muted = Color(dark ? "#A8B4AD" : "#495C51");
        accent = Color(dark ? "#6BDCC0" : "#07654F"); field = Color(dark ? "#252D29" : "#F0F5F2");
        remoteSidebar = Color(dark ? "#1F2523" : "#EEF4F0"); remoteLine = Color(dark ? "#37423C" : "#D5E1DB");
        remoteTile = Color(dark ? "#25302C" : "#EFF6F2"); remoteFaint = Color(dark ? "#8D9A93" : "#53675C");
        remoteSelected = Color(dark ? "#243D35" : "#D9EFE5"); remotePrimary = Color(dark ? "#1B725D" : "#116C55");
        remoteLink = Color(dark ? "#8ABDFB" : "#1B5B96"); remoteAmber = Color(dark ? "#F2C382" : "#80501A");
        remoteWarning = Color(dark ? "#392F23" : "#FBECD6"); remoteRed = Color(dark ? "#FFADAB" : "#9D2E2C");
        remoteError = Color(dark ? "#412A29" : "#FBE6E4");
        Background = background; Foreground = ink;
        panel = new StackPanel { Margin = new Thickness(23, 23, 23, 14) };
        var shell = new DockPanel();
        var sidebar = new Grid { Margin = new Thickness(14, 23, 14, 13) };
        sidebar.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        sidebar.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var sidebarItems = new StackPanel(); sidebar.Children.Add(sidebarItems);
        var sidebarBorder = new Border { Width = 204, Background = remoteSidebar, Child = sidebar, BorderBrush = remoteLine, BorderThickness = new Thickness(0, 0, 1, 0) };
        DockPanel.SetDock(sidebarBorder, Dock.Left); shell.Children.Add(sidebarBorder);
        var contentArea = new DockPanel(); shell.Children.Add(contentArea);
        var footer = new StackPanel { Margin = new Thickness(24, 5, 24, 10) }; DockPanel.SetDock(footer, Dock.Bottom); contentArea.Children.Add(footer);
        contentArea.Children.Add(new ScrollViewer { Content = panel, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled });
        var brand = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(2, 3, 2, 19) };
        brand.Children.Add(new Image { Source = Icon, Width = 35, Height = 35, Margin = new Thickness(0, 0, 10, 0) });
        brand.Children.Add(Text("Local Route\nLauncher", 14, true)); sidebarItems.Children.Add(brand);
        sidebarItems.Children.Add(new Border { Margin = new Thickness(7, 3, 0, 9), Child = RemoteText(T("Apps"), 10.5, remoteFaint) });
        foreach (var target in TargetApp.All)
        {
            var selected = !showingRemote && target.Id == settings.SelectedApplication;
            var display = new StackPanel();
            display.Children.Add(RemoteText(target.Name + (!selected && TargetUpdate(target) != null ? "  •" : ""), 13, bold: true));
            display.Children.Add(RemoteText(T(Running(target.Id) ? "Running" : "NotRunning"), 11, Running(target.Id) ? accent : remoteFaint));
            var selector = NavigationButton(RemoteActions(RemoteVector(target.Id, selected ? accent : ink), display), selected, () => SelectApp(target.Id));
            System.Windows.Automation.AutomationProperties.SetName(selector, target.Name);
            sidebarItems.Children.Add(selector);
        }
        sidebarItems.Children.Add(new Border { Height = 1, Background = remoteLine, Margin = new Thickness(6, 6, 6, 12) });
        var remoteNav = NavigationButton(RemoteBetween(
            RemoteActions(RemoteVector("server", showingRemote ? accent : ink), RemoteText(Rc("远程代理", "Remote proxy"), 13, bold: true)),
            RemoteText(Servers.Count.ToString(), 11, muted)), showingRemote, () =>
        {
            if (busy || showingRemote) return;
            SaveEditorDraft(); showingRemote = true; Build(); RestoreDraft();
        });
        sidebarItems.Children.Add(remoteNav);
        var sidebarFooter = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 24, 0, 0) };
        sidebarFooter.Children.Add(Text($"v{Program.Version}", 11, false, muted)); sidebarFooter.Children.Add(UpdateButton());
        Grid.SetRow(sidebarFooter, 1); sidebar.Children.Add(sidebarFooter);
        var root = new DockPanel();
        var toolbar = new Grid { Height = 47, FlowDirection = FlowDirection.LeftToRight, Margin = new Thickness(13, 0, 13, 0) };
        toolbar.Children.Add(new Border { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
            Child = RemoteText("Local Route Launcher", 12, muted, bold: true) });
        options = Toolbar(); options.VerticalAlignment = VerticalAlignment.Center;
        System.Windows.Shell.WindowChrome.SetIsHitTestVisibleInChrome(options, true);
        toolbar.Children.Add(options);
        var chrome = RemoteActions(
            CaptionButton("−", Rc("最小化", "Minimize"), () => SystemCommands.MinimizeWindow(this)),
            CaptionButton(WindowState == WindowState.Maximized ? "❐" : "□", Rc("最大化或还原", "Maximize or restore"),
                () => { if (WindowState == WindowState.Maximized) SystemCommands.RestoreWindow(this); else SystemCommands.MaximizeWindow(this); }),
            CaptionButton("×", Rc("关闭窗口", "Close window"), Close));
        chrome.HorizontalAlignment = HorizontalAlignment.Left;
        System.Windows.Shell.WindowChrome.SetIsHitTestVisibleInChrome(chrome, true);
        toolbar.Children.Add(chrome);
        var separator = new Border { Child = toolbar, BorderBrush = remoteLine, BorderThickness = new Thickness(0, 0, 0, 1) };
        DockPanel.SetDock(separator, Dock.Top); root.Children.Add(separator);
        root.Children.Add(shell);
        var layer = new Grid();
        layer.Children.Add(root);
        dialogBackdrop = new Border { Background = Color("#A8070B09"), Visibility = remoteDialogDepth > 0 ? Visibility.Visible : Visibility.Collapsed };
        layer.Children.Add(dialogBackdrop);
        Content = layer;
        FlowDirection = AppLanguages.IsRightToLeft(settings.ResolvedLanguage) ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        var header = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
        var titleRow = new DockPanel();
        var versionGroup = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        var installed = InstalledTargetVersion(Target, TargetUpdatePath(Target.Id));
        if (installed != null) versionGroup.Children.Add(Text(installed.ToString(), 11, false, muted));
        if (TargetUpdate(Target) is string available) versionGroup.Children.Add(TargetUpdateButton(Target, available));
        DockPanel.SetDock(versionGroup, Dock.Right);
        titleRow.Children.Add(versionGroup);
        titleRow.Children.Add(RemoteText(Target.Name, 27, bold: true));
        header.Children.Add(titleRow); header.Children.Add(Text(T("Tagline"), 12, false, muted)); panel.Children.Add(header);
        var launchCard = Card();
        var launchTitle = new StackPanel();
        launchTitle.Children.Add(RemoteText(T("Heading"), 18, bold: true));
        AddSpaced(launchTitle, RemoteText(Rc("仅为兼容应用传入设置。", "Applies settings to compatible apps."), 11, remoteFaint), 3);
        var running = Running(settings.SelectedApplication);
        launchCard.Children.Add(RemoteBetween(launchTitle, RemoteChip(T(running ? "Running" : "NotRunning"), running ? NoticeTone.Good : NoticeTone.Neutral)));
        var route = new Border { Background = remoteTile, CornerRadius = new CornerRadius(10), MinHeight = 38, Padding = new Thickness(10, 5, 10, 5), Margin = new Thickness(0, 10, 0, 10) };
        var routeEndpoint = RouteEndpoint(settings.SelectedApplication, Profile(settings.SelectedApplication));
        var routeLine = new Grid { FlowDirection = FlowDirection.LeftToRight };
        routeLine.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        routeLine.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        routeLine.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        routeLine.Children.Add(RemoteActions(RemoteVector(Target.Id, ink), RemoteText(Target.Name, 13, bold: true)));
        var rule = new Border { Height = 1, Background = remoteLine, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8, 0, 8, 0) };
        Grid.SetColumn(rule, 1); routeLine.Children.Add(rule);
        var routeLabel = RemoteActions(RemoteVector("→", accent), RemoteText(Route(settings.SelectedApplication, Profile(settings.SelectedApplication)), 12, accent, bold: true, mono: true),
            RemoteText(routeEndpoint?.Secure == true ? Rc("HTTPS 代理", "HTTPS proxy") : Rc("HTTP 代理", "HTTP proxy"), 11, remoteFaint));
        Grid.SetColumn(routeLabel, 2); routeLine.Children.Add(routeLabel);
        route.Child = routeLine; launchCard.Children.Add(route);
        startButton = RemoteButton(T("Launch"), async () => await Work(LaunchCurrent, "Launched"), DialogButtonKind.Primary, "▶");
        stopButton = RemoteButton(T("Stop"), async () => await Work(async () => { RequireApp(); await WindowsPlatform.Stop(settings.ApplicationPath); ClearResults(); }, "Stopped"), glyph: "■");
        actions.Add(startButton); actions.Add(stopButton);
        launchCard.Children.Add(RemoteColumns(startButton, stopButton));
        var proxyCard = Card();
        proxyCard.Children.Add(RemoteBetween(RemoteActions(RemoteVector("settings", accent), RemoteText(T("Settings"), 15, bold: true)), RemoteText(T("RestartHint"), 11, remoteFaint)));
        sourceChoice = ProxySourcePicker();
        var sourceLabel = RemoteField(Rc("代理来源", "Proxy source"), sourceChoice);
        sourceLabel.MinWidth = 140;
        var inputs = new Grid { Margin = new Thickness(0, 12, 0, 0) };
        inputs.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(.72, GridUnitType.Star) });
        inputs.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        inputs.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        sourceLabel.Margin = new Thickness(0, 0, 9, 0); inputs.Children.Add(sourceLabel);
        host = RemoteInput(settings.Host, mono: true); port = RemoteInput(settings.Port, mono: true);
        var manualFields = RemoteBetween(RemoteField(T("Host"), host), new Border
        {
            Width = 99, Padding = new Thickness(9, 0, 0, 0), Child = RemoteField(T("Port"), port)
        });
        var endpointPreview = RemoteInput("", mono: true, readOnly: true);
        var managedField = RemoteField(Rc("HTTPS 代理入口", "HTTPS endpoint"), endpointPreview);
        var proxyFields = new Grid(); proxyFields.Children.Add(manualFields); proxyFields.Children.Add(managedField);
        Grid.SetColumn(proxyFields, 1); inputs.Children.Add(proxyFields);
        var save = RemoteButton(T("Save"), async () => await Work(() => { SaveDraft(); return Task.CompletedTask; }, "Saved"));
        actions.Add(save);
        save.VerticalAlignment = VerticalAlignment.Bottom; save.Margin = new Thickness(9, 0, 0, 0); Grid.SetColumn(save, 2); inputs.Children.Add(save); proxyCard.Children.Add(inputs);
        void ShowSource()
        {
            var id = (sourceChoice.SelectedItem as SourceOption)?.Id;
            var server = Servers.FirstOrDefault(x => x.Id == id);
            manualFields.Visibility = id == null ? Visibility.Visible : Visibility.Collapsed;
            managedField.Visibility = id == null ? Visibility.Collapsed : Visibility.Visible;
            endpointPreview.Text = server?.Endpoint.Url ?? Rc("请检查代理设置", "Check proxy settings");
        }
        sourceChoice.SelectionChanged += (_, _) => ShowSource();
        ShowSource();
        if (running && launchEndpoints.TryGetValue(settings.SelectedApplication, out var active) &&
            active != RouteEndpointForSettings())
            AddSpaced(proxyCard, RemoteNotice(Rc("设置已保存，当前进程仍使用启动时的代理。重启应用后生效。",
                "Settings saved. The current process keeps its original proxy until you restart the app."), NoticeTone.Warning));
        var pathRow = new DockPanel { Margin = new Thickness(0, 8, 0, 0) };
        var choose = Button(T("Choose"), Choose); choose.FontSize = 11; choose.Background = Brushes.Transparent; DockPanel.SetDock(choose, Dock.Right); pathRow.Children.Add(choose);
        var detect = Button("↻", async () => await Work(Detect, "Detected")); detect.ToolTip = T("Detect"); System.Windows.Automation.AutomationProperties.SetName(detect, T("Detect")); detect.Background = Brushes.Transparent; DockPanel.SetDock(detect, Dock.Right); pathRow.Children.Add(detect);
        appPath = Text(settings.ApplicationPath.Length == 0 ? T("NoApp") : settings.ApplicationPath, 11, false, muted); appPath.FlowDirection = FlowDirection.LeftToRight; appPath.TextWrapping = TextWrapping.NoWrap; appPath.TextTrimming = TextTrimming.CharacterEllipsis; pathRow.Children.Add(appPath); proxyCard.Children.Add(pathRow);
        var checkCard = Card();
        var check = RemoteButton(T("Check"), Check, DialogButtonKind.Link, "↻"); actions.Add(check);
        checkCard.Children.Add(RemoteBetween(RemoteActions(RemoteVector("pulse", accent), RemoteText(T("Checks"), 15, bold: true)), check));
        AddSpaced(checkCard, RemoteColumns(RemoteTile(T("Transport"), string.IsNullOrEmpty(transport) ? T("NotChecked") : transport, endpoint: transport.StartsWith("HTTP", StringComparison.Ordinal)),
            RemoteTile(T("Arguments"), string.IsNullOrEmpty(arguments) ? T("NotChecked") : arguments),
            RemoteTile(T("Connections"), string.IsNullOrEmpty(connections) ? T("NotChecked") : connections)), 12);
        AddSpaced(checkCard, new Border { Height = 1, Background = remoteLine });
        AddSpaced(checkCard, RemoteBetween(RemoteText(T("Backend"), 11, remoteFaint),
            RemoteText(backendStatus.Length == 0 ? T("NotChecked") : backendStatus, 11, remoteFaint)));
        var details = RemoteButton(T("Report"), RemoteDetailsDialog, DialogButtonKind.Link);
        details.IsEnabled = !busy && report.Length > 0;
        AddSpaced(checkCard, RemoteBetween(RemoteText(lastCheckedAt is DateTimeOffset checkedAt
            ? Rc("最近检查 ", "Last checked ") + checkedAt.ToString("T") : Rc("连接结果是即时快照。", "Connection results are point-in-time snapshots."), 11, remoteFaint), details));
        status = Text(T(notice), 12, false, accent); status.Margin = new Thickness(0, 4, 0, 8); status.Visibility = Visibility.Collapsed;
        footer.Children.Add(Text(T("Footer"), 11, false, muted));
        var legal = Text(T("CompactLegal"), 11, false, muted); legal.Margin = new Thickness(0, 6, 0, 0); footer.Children.Add(legal);
        if (showingRemote) { panel.Children.Clear(); BuildRemotePane(); }
        sourceChoice.IsEnabled = !busy;
        foreach (var button in actions) button.IsEnabled = !busy;
        startButton.IsEnabled = !busy && !Running(settings.SelectedApplication); stopButton.IsEnabled = !busy && Running(settings.SelectedApplication);
        rebuilding = false;
    }
    private Button NavigationButton(FrameworkElement content, bool selected, Action pressed)
    {
        var button = new Button
        {
            Content = content, Background = selected ? remoteSelected : Brushes.Transparent, Foreground = ink,
            BorderThickness = new Thickness(0), Padding = new Thickness(10, 8, 10, 8),
            MinHeight = 50, Margin = new Thickness(0, 0, 0, 9), HorizontalContentAlignment = HorizontalAlignment.Stretch, Style = roundedButtonStyle
        };
        button.Click += (_, _) => pressed();
        actions.Add(button);
        return button;
    }

    private Button CaptionButton(string glyph, string label, Action pressed)
    {
        var button = new Button
        {
            Content = glyph, Style = roundedButtonStyle, Background = Brushes.Transparent, Foreground = remoteFaint,
            BorderThickness = new Thickness(0), Width = 22, Height = 25, Padding = new Thickness(0), ToolTip = label
        };
        System.Windows.Automation.AutomationProperties.SetName(button, label);
        button.Click += (_, _) => pressed();
        return button;
    }

    private static Style RoundedButtonStyle()
    {
        // Native WPF disabled chrome otherwise becomes a bright rectangle in dark mode.
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(8));
        border.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
        border.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(Control.BorderBrushProperty));
        border.SetValue(Border.BorderThicknessProperty, new TemplateBindingExtension(Control.BorderThicknessProperty));
        border.SetValue(Border.PaddingProperty, new TemplateBindingExtension(Control.PaddingProperty));
        var content = new FrameworkElementFactory(typeof(ContentPresenter));
        content.SetValue(ContentPresenter.HorizontalAlignmentProperty, new TemplateBindingExtension(Control.HorizontalContentAlignmentProperty));
        content.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
        content.SetValue(ContentPresenter.RecognizesAccessKeyProperty, true);
        border.AppendChild(content);
        var style = new Style(typeof(Button));
        style.Setters.Add(new Setter(Control.TemplateProperty, new ControlTemplate(typeof(Button)) { VisualTree = border }));
        var hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true }; hover.Setters.Add(new Setter(UIElement.OpacityProperty, 0.85)); style.Triggers.Add(hover);
        var disabled = new Trigger { Property = UIElement.IsEnabledProperty, Value = false }; disabled.Setters.Add(new Setter(UIElement.OpacityProperty, 0.38)); style.Triggers.Add(disabled);
        return style;
    }
    private TextBlock Text(string text, double size = 14, bool bold = false, Brush? color = null) => new() { Text = text, FontSize = size, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, Foreground = color ?? ink, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 2, 0, 3), VerticalAlignment = VerticalAlignment.Center };
    private TextBox Input(string text) => new() { Text = text, Background = field, Foreground = ink, BorderThickness = new Thickness(0), Padding = new Thickness(10), FontSize = 14, FlowDirection = FlowDirection.LeftToRight };
    private StackPanel Card()
    {
        var body = new StackPanel(); panel.Children.Add(new Border { Background = card, CornerRadius = new CornerRadius(15), Padding = new Thickness(16, 15, 16, 15), Margin = new Thickness(0, 0, 0, 12), BorderBrush = remoteLine, BorderThickness = new Thickness(1), Child = body }); return body;
    }
    private Button Button(string title, Action action, bool primary = false)
    {
        var button = new Button { Style = roundedButtonStyle, Content = title, Background = primary ? Color("#087F67") : field, Foreground = primary ? Brushes.White : ink, BorderThickness = new Thickness(0), Padding = new Thickness(12, 9, 12, 9), Margin = new Thickness(0, 4, 8, 4), Cursor = System.Windows.Input.Cursors.Hand };
        button.Click += (_, _) => action(); actions.Add(button); return button;
    }
    private void ClearResults() { transport = arguments = connections = report = backendStatus = ""; lastCheckedAt = null; translateReport = null; }
    private Settings Draft() => settings with { Host = host.Text.Trim(), Port = port.Text.Trim() };
    private void SaveDraft(string? applicationPath = null)
    {
        var sourceId = (sourceChoice.SelectedItem as SourceOption)?.Id;
        var draft = (sourceId == null ? Draft() : settings) with { RemoteProxyId = sourceId };
        var manual = new ProxyEndpoint(draft.Host, draft.Port);
        _ = Endpoint(new AppProfile(draft.Host, draft.Port, draft.ApplicationPath, sourceId));
        draft = draft with { Host = manual.Host, Port = manual.Port.ToString(), ApplicationPath = applicationPath ?? draft.ApplicationPath };
        if (!smoke) draft.Save();
        settings = draft;
        drafts[settings.SelectedApplication] = (draft.Host, draft.Port);
        sourceDrafts[settings.SelectedApplication] = sourceId;
        // Diagnostics describe a previous process/configuration snapshot, never a new launch.
        ClearResults();
    }
    private void SavePreferences()
    {
        SaveEditorDraft();
        try { _ = new ProxyEndpoint(settings.Host, settings.Port); if (!smoke) settings.Save(); notice = "Saved"; }
        catch (Exception ex) { notice = ex.Message; }
        translateReport?.Invoke(); Build(); RestoreDraft(); SetupTray();
    }
    private void RequireApp() { if (!WindowsPlatform.IsCompatible(settings.ApplicationPath, settings.SelectedApplication)) throw new InvalidOperationException("InvalidApplication"); }
    private async Task Detect()
    {
        var found = await WindowsPlatform.Discover(settings.SelectedApplication); if (found.Length == 0) throw new InvalidOperationException("InvalidApplication");
        SaveDraft(found[0]);
    }
    private async void Choose()
    {
        var picker = new Microsoft.Win32.OpenFileDialog { Filter = Target.Name + " (*.exe)|*.exe", CheckFileExists = true, Title = T("Choose") };
        if (picker.ShowDialog(this) == true) await Work(() => { if (!WindowsPlatform.IsCompatible(picker.FileName, settings.SelectedApplication)) throw new InvalidOperationException("InvalidApplication"); SaveDraft(picker.FileName); return Task.CompletedTask; }, "Saved");
    }
    private async Task Work(Func<Task> action, string success)
    {
        if (busy) return;
        SaveEditorDraft();
        busy = true; status.Text = T("Working"); foreach (var button in actions) button.IsEnabled = false;
        options.IsEnabled = host.IsEnabled = port.IsEnabled = sourceChoice.IsEnabled = false;
        RefreshAuxiliaryWindows();
        try { await action(); notice = success; }
        catch (Exception ex) { notice = ex is Win32Exception ? "LaunchFailed" : ex.Message; if (!smoke) MessageBox.Show(this, T(notice), "Local Route Launcher"); }
        finally { busy = false; Build(); RestoreDraft(); SetupTray(); await Poll(); RefreshAuxiliaryWindows(); }
    }
    private async void Check() => await Work(async () =>
    {
        SaveDraft(); RequireApp(); var endpoint = Endpoint(Profile(settings.SelectedApplication));
        var probeTask = ProxyProbe.Check(endpoint, CancellationToken.None, settings.SelectedApplication);
        var resolveTask = endpoint.ResolveAsync();
        var rows = await WindowsPlatform.Processes(); var roots = WindowsPlatform.Roots(settings.ApplicationPath, rows);
        bool configured = roots.Count > 0 && roots.All(r => endpoint.MatchesArguments(WindowsPlatform.SplitArguments(r.CommandLine)));
        List<WindowsPlatform.Connection>? active = null;
        var family = ProcessFamily.Collect(roots.Select(r => r.Pid), rows);
        var backends = rows.Where(r => family.Contains(r.Pid) && r.Path.Contains("language_server", StringComparison.OrdinalIgnoreCase)).Select(r => r.Pid).ToHashSet();
        try { active = WindowsPlatform.Connections(family); } catch { /* Report unavailable observations separately. */ }
        var probe = await probeTask;
        var resolved = await resolveTask;
        var checkedAt = DateTimeOffset.Now;
        lastCheckedAt = checkedAt;
        translateReport = () =>
        {
            backendStatus = backends.Count == 0 ? T("NotChecked") : Rc("待目标应用发起实际请求", "Waiting for the target app to make a request");
            arguments = T(configured ? "Configured" : "Unconfirmed");
            transport = probe.Success ? probe.Detail : T(probe.Detail);
            connections = active == null ? T("Unconfirmed") : string.Format(T("Observed"), active.Count(c => endpoint.Matches(c.Remote, c.Port, resolved)), active.Count);
            var connectionDetail = active == null ? T("ConnectionsUnavailable") : string.Join("\n", active.Select(c => $"PID {c.Pid}: {c.Remote}:{c.Port}"));
            connectionDetail += "\n\n" + T("Backend") + ":\n" + (backends.Count == 0 || active == null ? T("Unconfirmed") : string.Join("\n", backends.Order().Select(pid => $"PID {pid}: {active.Count(c => c.Pid == pid && endpoint.Matches(c.Remote, c.Port, resolved))}"))) + "\n" + T("BackendLimit");
            report = $"Local Route Launcher {Program.Version} · {Target.Name}\n{checkedAt:g}\n{endpoint.Url}\n\n{T("Transport")}: {transport}\n{T("Arguments")}: {arguments}\n{T("Connections")}: {connections}\n{connectionDetail}\n\n{T("Snapshot")}\n{T("CheckDone")}";
        };
        translateReport();
    }, "CheckDone");
    private const string RepositoryUrl = "https://github.com/oliver804/Local-Route-Launcher";
    // GitHub mark from Primer Octicons (MIT); see THIRD_PARTY_NOTICES.md.
    private const string GitHubPath = "M6.766 11.328c-2.063-.25-3.516-1.734-3.516-3.656 0-.781.281-1.625.75-2.188-.203-.515-.172-1.609.063-2.062.625-.078 1.468.25 1.968.703.594-.187 1.219-.281 1.985-.281.765 0 1.39.094 1.953.265.484-.437 1.344-.765 1.969-.687.218.422.25 1.515.046 2.047.5.593.766 1.39.766 2.203 0 1.922-1.453 3.375-3.547 3.64.531.344.89 1.094.89 1.954v1.625c0 .468.391.734.86.547C13.781 14.359 16 11.53 16 8.03 16 3.61 12.406 0 7.984 0 3.563 0 0 3.61 0 8.031a7.88 7.88 0 0 0 5.172 7.422c.422.156.828-.125.828-.547v-1.25c-.219.094-.5.156-.75.156-1.031 0-1.64-.562-2.078-1.609-.172-.422-.36-.672-.719-.719-.187-.015-.25-.093-.25-.187 0-.188.313-.328.625-.328.453 0 .844.281 1.25.86.313.452.64.655 1.031.655s.641-.14 1-.5c.266-.265.47-.5.657-.656";
    private void OpenRepository()
    {
        try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(RepositoryUrl) { UseShellExecute = true }); }
        catch { notice = "OperationFailed"; status.Text = T(notice); }
    }
    private Button RepositoryButton()
    {
        var button = new Button {
            Style = roundedButtonStyle, Content = new System.Windows.Shapes.Path { Data = Geometry.Parse(GitHubPath), Fill = muted, Width = 17, Height = 17, Stretch = Stretch.Uniform },
            Padding = new Thickness(0), Width = 32, Height = 32, Background = Brushes.Transparent,
            BorderThickness = new Thickness(0), ToolTip = "GitHub"
        };
        System.Windows.Automation.AutomationProperties.SetName(button, "GitHub");
        button.Click += (_, _) => OpenRepository();
        return button;
    }
    private void SetupTray()
    {
        tray?.Dispose();
        using var iconStream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Launcher.ico");
        tray = new Forms.NotifyIcon { Text = "Local Route Launcher", Icon = iconStream == null ? System.Drawing.SystemIcons.Application : new System.Drawing.Icon(iconStream), Visible = true };
        var menu = new Forms.ContextMenuStrip { RightToLeft = AppLanguages.IsRightToLeft(settings.ResolvedLanguage) ? Forms.RightToLeft.Yes : Forms.RightToLeft.No };
        menu.Items.Add(T("Show"), null, (_, _) => Reveal());
        foreach (var target in TargetApp.All)
        {
            var item = new Forms.ToolStripMenuItem(target.Name + " · " + T(Running(target.Id) ? "Running" : "NotRunning")) { Enabled = !busy };
            item.DropDownItems.Add(Route(target.Id, Profile(target.Id))).Enabled = false;
            item.DropDownItems.Add(Strings.Get("Launch", settings.ResolvedLanguage).Replace("ChatGPT", target.Name), null, async (_, _) => { if (busy) return; SelectApp(target.Id); await Work(LaunchCurrent, "Launched"); });
            item.DropDownItems.Add(Strings.Get("Stop", settings.ResolvedLanguage).Replace("ChatGPT", target.Name), null, async (_, _) => { if (busy) return; SelectApp(target.Id); await Work(async () => { RequireApp(); await WindowsPlatform.Stop(settings.ApplicationPath); }, "Stopped"); });
            menu.Items.Add(item);
        }
        menu.Items.Add(new Forms.ToolStripSeparator());
        var languages = new Forms.ToolStripMenuItem(T("Language") + " / Language") { Enabled = !busy };
        foreach (var code in new[] { "system" }.Concat(AppLanguages.Codes))
        {
            var label = code == "system" ? T("System") : AppLanguages.Labels[Array.IndexOf(AppLanguages.Codes, code)];
            var item = new Forms.ToolStripMenuItem(label) { Checked = settings.Language == code };
            item.Click += (_, _) => { if (busy) return; settings = settings with { Language = code }; SavePreferences(); };
            languages.DropDownItems.Add(item);
        }
        menu.Items.Add(languages);
        var appearance = new Forms.ToolStripMenuItem(T("Appearance")) { Name = "appearance", Enabled = !busy };
        foreach (var mode in new[] { "system", "light", "dark" })
        {
            var label = T(mode == "system" ? "System" : mode == "light" ? "Light" : "Dark");
            var item = new Forms.ToolStripMenuItem(label) { Checked = settings.Theme == mode };
            item.Click += (_, _) => { if (busy) return; settings = settings with { Theme = mode }; SavePreferences(); };
            appearance.DropDownItems.Add(item);
        }
        menu.Items.Add(appearance);
        menu.Items.Add("GitHub", null, (_, _) => OpenRepository());
        menu.Items.Add(T("Check"), null, (_, _) => { Reveal(); Check(); });
        if (UpdateAvailable) menu.Items.Add(T("UpdateAvailable"), null, async (_, _) => await DownloadUpdate());
        var checkTargetUpdates = new Forms.ToolStripMenuItem(CheckTargetUpdateLabel);
        checkTargetUpdates.Click += async (_, _) => await CheckTargetUpdates();
        menu.Items.Add(checkTargetUpdates);
        menu.Items.Add(T("Quit"), null, (_, _) => { if (!busy) Quit(); });
        tray.ContextMenuStrip = menu; tray.DoubleClick += (_, _) => Reveal();
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) ShowTrayPanel(); };
    }
    private void OnClosing(object? sender, CancelEventArgs e) { if (quitting) return; e.Cancel = true; ShowInTaskbar = false; Hide(); }
    public void Reveal() { ShowInTaskbar = true; Show(); WindowState = WindowState.Normal; Activate(); }
    public void Quit() { quitting = true; tray?.Dispose(); Close(); Application.Current.Shutdown(); }
    private sealed class UniformGridCompat : System.Windows.Controls.Primitives.UniformGrid { public UniformGridCompat(int columns = 2) { Columns = columns; Rows = 1; } }
}
