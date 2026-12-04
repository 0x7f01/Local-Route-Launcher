using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Automation;

namespace LocalRouteLauncher;

public sealed partial class MainWindow
{
    private ReleaseUpdate? updateRelease;
    private bool updateChecking;
    private readonly CancellationTokenSource updateCancellation = new();
    private Window? trayWindow;
    private readonly List<Button> updateButtons = [];
    private void SetLanguage(string value) { if (busy || rebuilding) return; settings = settings with { Language = value }; SavePreferences(); }
    private void SetTheme(string value) { if (busy || rebuilding) return; settings = settings with { Theme = value }; SavePreferences(); }
    private StackPanel Toolbar()
    {
        var bar = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, IsEnabled = !busy };
        bar.Children.Add(IconMenu("languages", T("Language"), () => new[] { "system" }.Concat(AppLanguages.Codes).Select(code =>
            (code == "system" ? T("System") : AppLanguages.Labels[Array.IndexOf(AppLanguages.Codes, code)], code == settings.Language, (Action)(() => SetLanguage(code))))));
        bar.Children.Add(IconMenu("sun-moon", T("Appearance"), () => new[] { "system", "light", "dark" }.Select(mode =>
            (T(mode == "system" ? "System" : mode == "light" ? "Light" : "Dark"), mode == settings.Theme, (Action)(() => SetTheme(mode))))));
        bar.Children.Add(RepositoryButton());
        return bar;
    }
    private Button IconMenu(string glyph, string title, Func<IEnumerable<(string Label, bool Selected, Action Action)>> choices)
    {
        var button = new Button { Style = roundedButtonStyle, Content = HeaderIcon(glyph),
            ToolTip = title, Foreground = muted, Background = Brushes.Transparent, BorderThickness = new Thickness(0), Padding = new Thickness(0), Width = 32, Height = 32, Margin = new Thickness(0, 0, 4, 0) };
        AutomationProperties.SetName(button, title);
        button.Click += (_, _) => {
            var menu = new ContextMenu { PlacementTarget = button, FlowDirection = FlowDirection, Background = card, Foreground = ink };
            foreach (var choice in choices()) { var item = new MenuItem { Header = choice.Label, IsCheckable = true, IsChecked = choice.Selected }; item.Click += (_, _) => { choice.Action(); RefreshAuxiliaryWindows(); }; menu.Items.Add(item); }
            button.ContextMenu = menu; menu.IsOpen = true;
        };
        return button;
    }
    // Lucide languages / sun-moon, ISC. Same vectors, size and hit target as macOS.
    private FrameworkElement HeaderIcon(string name)
    {
        var data = name == "languages" ? "M5 8L11 14 M4 14L10 8 12 5 M2 5H14 M7 2H8 M22 22L17 12 12 22 M14 18H20" :
            "M12 2V4 M14.837 16.385a6 6 0 1 1-7.223-7.222c.624-.147.97.66.715 1.248a4 4 0 0 0 5.26 5.259c.589-.255 1.396.09 1.248.715 M16 12a4 4 0 0 0-4-4 M19 5l-1.256 1.256 M20 12h2";
        var canvas = new Canvas { Width = 24, Height = 24 };
        canvas.Children.Add(new System.Windows.Shapes.Path { Data = Geometry.Parse(data), Stroke = muted, StrokeThickness = 2,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round });
        return new Viewbox { Width = 17, Height = 17, Child = canvas };
    }
    private bool UpdateAvailable => !updateChecking && updateRelease?.AvailableDownload != null;
    private FrameworkElement UpdateGlyph()
    {
        var glyph = new Canvas { Width = 24, Height = 24 };
        glyph.Children.Add(new System.Windows.Shapes.Path { Data = Geometry.Parse("M12 16V8 M8 12l4-4 4 4 M22 12A10 10 0 1 1 2 12A10 10 0 1 1 22 12"),
            Stroke = accent, StrokeThickness = 2, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round });
        return new Viewbox { Width = 12, Height = 12, Child = glyph, Margin = new Thickness(0, 0, 4, 0) };
    }
    private Button UpdateButton()
    {
        var label = new StackPanel { Orientation = Orientation.Horizontal };
        label.Children.Add(UpdateGlyph());
        label.Children.Add(new TextBlock { Text = T("UpdateAvailable") });
        var button = new Button { Style = roundedButtonStyle, Content = label, ToolTip = T("UpdateAvailable"), Foreground = accent, Background = field, BorderThickness = new Thickness(0),
            FontSize = 10, Padding = new Thickness(6, 4, 6, 4), Margin = new Thickness(6, 0, 0, 0), Visibility = UpdateAvailable ? Visibility.Visible : Visibility.Collapsed };
        AutomationProperties.SetName(button, T("UpdateAvailable"));
        button.Click += async (_, _) => await DownloadUpdate();
        updateButtons.RemoveAll(b => !b.IsLoaded);
        updateButtons.Add(button); return button;
    }
    private async Task<ReleaseUpdate?> CheckUpdates(Func<string, CancellationToken, Task<ReleaseUpdate>>? fetch = null)
    {
        if (updateChecking || quitting || updateCancellation.IsCancellationRequested || (smoke && fetch == null)) return null;
        updateChecking = true; RefreshUpdateUI();
        try {
            var latest = await (fetch ?? ReleaseUpdate.Fetch)(Program.Version, updateCancellation.Token);
            updateCancellation.Token.ThrowIfCancellationRequested();
            updateRelease = latest;
            return latest;
        }
        catch { updateRelease = null; return null; }
        finally { updateChecking = false; if (!quitting) RefreshUpdateUI(); }
    }
    private void RefreshUpdateUI()
    {
        foreach (var button in updateButtons) button.Visibility = UpdateAvailable ? Visibility.Visible : Visibility.Collapsed;
        SetupTray();
    }
    private async Task DownloadUpdate(Func<string, CancellationToken, Task<ReleaseUpdate>>? fetch = null, Action<string>? open = null)
    {
        if (smoke && open == null) return;
        // Resolve on click; a failure or a concurrent check must never reuse the badge's old URL.
        var latest = await CheckUpdates(fetch);
        if (quitting || updateCancellation.IsCancellationRequested || latest?.AvailableDownload is not string url) return;
        try {
            if (open != null) open(url);
            else System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(url) { UseShellExecute = true });
        }
        catch { MessageBox.Show(T("OperationFailed"), "Local Route Launcher"); }
    }
    private Button AuxiliaryButton(string label, Action action)
    {
        var button = new Button { Style = roundedButtonStyle, Content = label, Padding = new Thickness(10, 7, 10, 7), Margin = new Thickness(0, 4, 8, 4), Background = field, Foreground = accent, BorderThickness = new Thickness(0) };
        button.Click += (_, _) => action(); return button;
    }
    private void RefreshAuxiliaryWindows()
    {
        if (trayWindow?.IsVisible == true) PopulateTrayPanel();
    }
    internal void VerifyAuxiliaryPanels(string output, string language, string theme)
    {
        if (!smoke) throw new InvalidOperationException("Smoke mode required");
        if (Toolbar().Children.Count != 3) throw new InvalidOperationException("Toolbar must contain three icons");
        if (UpdateButton().Visibility != Visibility.Collapsed) throw new InvalidOperationException("Idle update button must be hidden");
        ShowTrayPanel(); trayWindow!.UpdateLayout();
        if (trayWindow.ActualWidth != 380) throw new InvalidOperationException("Tray width must follow mockup");
        Program.Capture(trayWindow, System.IO.Path.Combine(output, $"tray-{language}-{theme}.png"), AppLanguages.IsRightToLeft(language));
        trayWindow.Hide();
        updateRelease = new ReleaseUpdate("v99.0.0", ReleaseUpdate.ReleasesUrl, true);
        if (UpdateButton().Visibility != Visibility.Collapsed) throw new InvalidOperationException("Release without installer must stay hidden");
        updateRelease = updateRelease with { DownloadUrl = ReleaseUpdate.Repository + "/releases/download/v99.0.0/Local-Route-Launcher-99.0.0-windows-x64-setup.exe" };
        if (UpdateButton().Visibility != Visibility.Visible) throw new InvalidOperationException("Downloadable update badge missing");
        updateRelease = null;
        updateChecking = true;
        if (UpdateButton().Visibility != Visibility.Collapsed) throw new InvalidOperationException("Checking must stay quiet");
        updateChecking = false;
    }
    private void ShowTrayPanel()
    {
        if (trayWindow?.IsVisible == true) { trayWindow.Hide(); return; }
        if (trayWindow == null) {
            trayWindow = new Window { Width = 380, SizeToContent = SizeToContent.Height, WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize,
                ShowInTaskbar = false, Topmost = true, Icon = Icon };
            trayWindow.Deactivated += (_, _) => { if (!quitting && trayWindow?.IsVisible == true && !trayWindow.IsKeyboardFocusWithin) trayWindow.Hide(); };
        }
        PopulateTrayPanel(); trayWindow.Show(); trayWindow.UpdateLayout();
        var area = SystemParameters.WorkArea;
        trayWindow.Left = area.Right - trayWindow.ActualWidth - 12; trayWindow.Top = area.Bottom - trayWindow.ActualHeight - 12; trayWindow.Activate();
    }
    private void PopulateTrayPanel()
    {
        if (trayWindow == null) return;
        trayWindow.Background = background; trayWindow.Foreground = ink; trayWindow.FlowDirection = FlowDirection;
        var body = new StackPanel { Margin = new Thickness(20, 18, 20, 14) };
        var tools = Toolbar();
        var brand = RemoteActions(new Image { Source = Icon, Width = 35, Height = 35 }, RemoteText("Local Route\nLauncher", 14, bold: true));
        AddSpaced(body, RemoteBetween(brand, tools), 0);
        foreach (var target in TargetApp.All)
        {
            bool running = Running(target.Id);
            var left = new StackPanel();
            var name = new WrapPanel();
            name.Children.Add(RemoteText(target.Name, 13, bold: true));
            if (TargetUpdate(target) is string available) name.Children.Add(TargetUpdateButton(target, available, compact: true));
            left.Children.Add(name);
            left.Children.Add(RemoteText(Route(target.Id, Profile(target.Id)), 10, accent, bold: true, mono: true));
            var action = RemoteButton(running ? Rc("停止", "Stop") : Rc("启动", "Start"), async () =>
            {
                if (busy) return;
                var wasRunning = Running(target.Id);
                SelectApp(target.Id);
                await Work(async () =>
                {
                    if (wasRunning) { RequireApp(); await WindowsPlatform.Stop(settings.ApplicationPath); }
                    else await LaunchCurrent();
                }, wasRunning ? "Stopped" : "Launched");
                RefreshAuxiliaryWindows();
            }, running ? DialogButtonKind.Secondary : DialogButtonKind.Primary);
            action.IsEnabled = !busy;
            var runningText = RemoteText(T(running ? "Running" : "NotRunning"), 11, remoteFaint);
            var row = new Border
            {
                Padding = new Thickness(0, 8, 0, 8), BorderBrush = remoteLine,
                BorderThickness = new Thickness(0, target.Id == TargetApp.All.First().Id ? 0 : 1, 0, 0),
                Child = RemoteBetween(left, RemoteActions(runningText, action))
            };
            body.Children.Add(row);
        }
        body.Children.Add(new Border { Height = 1, Background = remoteLine });
        AddSpaced(body, RemoteBetween(RemoteActions(RemoteText("v" + Program.Version, 10, remoteFaint), UpdateButton()), RemoteActions(
            RemoteButton(T("Show"), () => { trayWindow.Hide(); Reveal(); }),
            RemoteButton(T("Quit"), () => { if (!busy) Quit(); }))), 11);
        trayWindow.Content = new Border { BorderBrush = remoteLine, BorderThickness = new Thickness(1), Child = body };
    }
}
