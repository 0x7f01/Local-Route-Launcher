using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Microsoft.Win32;

namespace LocalRouteLauncher;

public sealed partial class MainWindow
{
    private bool showingRemote;
    private ComboBox sourceChoice = null!;
    private readonly Dictionary<string, Guid?> sourceDrafts = [];
    private readonly Dictionary<Guid, (DateTimeOffset Time, RemoteHealth Health, bool Stopped)> remoteChecks = [];
    private IReadOnlyList<RemoteServer> Servers => settings.RemoteServers ?? [];
    private sealed record SourceOption(Guid? Id, string Label);
    private enum DialogButtonKind { Secondary, Primary, Link, Danger, Selected }
    private enum NoticeTone { Neutral, Good, Warning, Error }
    private int remoteDialogDepth;
    private Border? dialogBackdrop;

    private string Rc(string chinese, string english) => settings.ResolvedLanguage is "zh-CN" or "zh-TW" ? chinese : english;
    private ProxyEndpoint Endpoint(AppProfile profile)
    {
        if (profile.RemoteProxyId == null) return new ProxyEndpoint(profile.Host, profile.Port);
        return Servers.FirstOrDefault(s => s.Id == profile.RemoteProxyId)?.Endpoint ?? throw new ArgumentException("InvalidSettings");
    }

    private ComboBox ProxySourcePicker()
    {
        var choices = new List<SourceOption> { new(null, Rc("手动代理", "Manual proxy")) };
        choices.AddRange(Servers.Select(server => new SourceOption(server.Id, server.Name)));
        if (settings.RemoteProxyId is Guid selected && !choices.Any(x => x.Id == selected))
            choices.Add(new(selected, Rc("远程代理已缺失", "Remote proxy missing")));
        var menu = RemoteSelect(choices, choices.FindIndex(x => x.Id == settings.RemoteProxyId));
        menu.DisplayMemberPath = nameof(SourceOption.Label);
        System.Windows.Automation.AutomationProperties.SetName(menu, Rc("代理来源", "Proxy source"));
        return menu;
    }

    private void SaveRemoteSettings(Settings next)
    {
        if (!smoke) next.Save();
        settings = next;
    }

    private void PutRemote(RemoteServer server)
    {
        var profiles = Servers.ToList();
        int index = profiles.FindIndex(x => x.Id == server.Id);
        if (index < 0) profiles.Add(server); else profiles[index] = server;
        SaveRemoteSettings(settings with { RemoteServers = profiles });
    }

    private TextBlock RemoteText(string value, double size = 13, Brush? color = null, bool bold = false, bool mono = false)
    {
        var text = Text(value, size, bold, color);
        text.Margin = new Thickness(0);
        text.LineHeight = size * (size == 27 ? 1.2 : 1.48);
        text.LineStackingStrategy = LineStackingStrategy.BlockLineHeight;
        if (mono) { text.FontFamily = new FontFamily("Consolas"); text.FlowDirection = FlowDirection.LeftToRight; }
        return text;
    }

    private static FrameworkElement RemoteVector(string mark, Brush brush, double size = 17)
    {
        string data = mark switch
        {
            "server" => "M3 3H21V11H3Z M3 13H21V21H3Z M7 7H7.1 M11 7H17 M7 17H7.1 M11 17H17",
            "chatgpt" => "M16 13a2 2 0 0 1-2 2H8l-4 3V6a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2z M17 8h1a2 2 0 0 1 2 2v10l-3-2h-5",
            "antigravity" => "M11 3l1.8 5.2L18 10l-5.2 1.8L11 17l-1.8-5.2L4 10l5.2-1.8L11 3Z M19 13v6m-3-3h6 M4 18v3m-1.5-1.5h3",
            "antigravityIDE" => "m8 6-6 6 6 6 m8-12 6 6-6 6 m2-15-4 18",
            "+" => "M12 5v14 M5 12h14",
            "→" => "M4 12h15 m-6-6 6 6-6 6",
            "✓" => "m5 12 4 4L19 6",
            "↻" => "M20 7v5h-5 M4 17v-5h5 m-4.5 0a7.5 7.5 0 0 1 12.8-5.3L20 9 m-16 6 2.7 2.3A7.5 7.5 0 0 0 19.5 12",
            "⚿" => "M12 15a4 4 0 1 0-8 0 4 4 0 0 0 8 0Z m-1-3 8-8 m-3 3 3 3 m-1-5 3 3",
            "▶" => "M8 5v14l12-7z",
            "■" => "M6 6h12v12H6z",
            "settings" => "M4 7h5 m4 0h7 M4 12h9m4 0h3 M4 17h3m4 0h9 M13 7a2 2 0 1 0-4 0 2 2 0 1 0 4 0 M17 12a2 2 0 1 0-4 0 2 2 0 1 0 4 0 M11 17a2 2 0 1 0-4 0 2 2 0 1 0 4 0",
            "pulse" => "M2 12h4l3-7 4 14 3-7h6",
            _ => ""
        };
        var canvas = new Canvas { Width = 24, Height = 24 };
        if (data.Length == 0) return new TextBlock { Text = mark, Foreground = brush };
        bool filled = mark is "▶" or "■";
        canvas.Children.Add(new System.Windows.Shapes.Path
        {
            Data = Geometry.Parse(data), Stroke = filled ? null : brush, Fill = filled ? brush : null, StrokeThickness = 1.65,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round
        });
        return new Viewbox { Width = size, Height = size, Child = canvas, VerticalAlignment = VerticalAlignment.Center };
    }

    private Button RemoteButton(string label, Action clicked, DialogButtonKind kind = DialogButtonKind.Secondary, string? glyph = null)
    {
        var color = kind switch
        {
            DialogButtonKind.Primary => Brushes.White,
            DialogButtonKind.Link => remoteLink,
            DialogButtonKind.Danger => remoteRed,
            DialogButtonKind.Selected => accent,
            _ => ink
        };
        var content = new StackPanel { Orientation = Orientation.Horizontal };
        if (glyph != null)
        {
            var icon = RemoteVector(glyph, color, 14);
            icon.Margin = new Thickness(0, 0, 7, 0);
            content.Children.Add(icon);
        }
        content.Children.Add(RemoteText(label, kind == DialogButtonKind.Link ? 11 : 13, color, bold: true));
        var control = new Button { Style = roundedButtonStyle, Content = content,
            Padding = new Thickness(kind == DialogButtonKind.Link ? 5 : 11, 6, kind == DialogButtonKind.Link ? 5 : 11, 6),
            MinHeight = kind == DialogButtonKind.Link ? 25 : 33, FontSize = 13,
            Background = kind == DialogButtonKind.Primary ? remotePrimary : kind == DialogButtonKind.Selected ? remoteSelected :
                         kind == DialogButtonKind.Link ? Brushes.Transparent : field,
            Foreground = color, VerticalAlignment = VerticalAlignment.Center, BorderThickness = new Thickness(kind == DialogButtonKind.Link || kind == DialogButtonKind.Primary ? 0 : 1),
            BorderBrush = kind == DialogButtonKind.Danger ? remoteError : kind == DialogButtonKind.Selected ? accent : remoteLine };
        System.Windows.Automation.AutomationProperties.SetName(control, label);
        control.Click += (_, _) => clicked();
        return control;
    }

    private static StackPanel RemoteActions(params UIElement[] controls)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var control in controls)
        {
            if (row.Children.Count > 0) row.Children.Add(new Border { Width = 8 });
            row.Children.Add(control);
        }
        return row;
    }

    private static DockPanel RemoteBetween(UIElement left, UIElement right)
    {
        var row = new DockPanel();
        DockPanel.SetDock(right, Dock.Right);
        row.Children.Add(right); row.Children.Add(left);
        return row;
    }

    private static Grid RemoteColumns(params FrameworkElement[] children)
    {
        var grid = new Grid();
        for (int i = 0; i < children.Length; i++)
        {
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            children[i].Margin = new Thickness(i == 0 ? 0 : 4, 0, i == children.Length - 1 ? 0 : 4, 0);
            Grid.SetColumn(children[i], i);
            grid.Children.Add(children[i]);
        }
        return grid;
    }

    private Border RemoteTile(string label, string value, bool mono = false, bool endpoint = false)
    {
        var stack = new StackPanel();
        var title = RemoteText(label, 10.5, remoteFaint); title.Margin = new Thickness(0, 0, 0, 3);
        stack.Children.Add(title);
        var detail = RemoteText(value, 12, endpoint ? accent : ink, bold: true, mono: mono);
        detail.TextWrapping = TextWrapping.NoWrap; detail.TextTrimming = TextTrimming.CharacterEllipsis; detail.ToolTip = value;
        stack.Children.Add(detail);
        return new Border { Background = remoteTile, CornerRadius = new CornerRadius(9), Padding = new Thickness(11, 9, 11, 9), Child = stack };
    }

    private Border RemoteNotice(string text, NoticeTone tone = NoticeTone.Neutral, string? heading = null)
    {
        var colors = tone switch
        {
            NoticeTone.Good => (accent, remoteSelected),
            NoticeTone.Warning => (remoteAmber, remoteWarning),
            NoticeTone.Error => (remoteRed, remoteError),
            _ => (muted, field)
        };
        var content = new StackPanel();
        if (heading != null) content.Children.Add(RemoteText(heading, 13, colors.Item1, bold: true));
        content.Children.Add(RemoteText(text, 13, colors.Item1));
        return new Border { Background = colors.Item2, BorderBrush = remoteLine, BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(9), Padding = new Thickness(11, 9, 11, 9), Child = content };
    }

    private Border RemoteChip(string label, NoticeTone tone)
    {
        var color = tone == NoticeTone.Good ? accent : tone == NoticeTone.Warning ? remoteAmber : muted;
        var chip = RemoteActions(new System.Windows.Shapes.Ellipse { Width = 6, Height = 6, Fill = color, VerticalAlignment = VerticalAlignment.Center },
            RemoteText(label, 10.5, color, bold: true));
        return new Border { Background = tone == NoticeTone.Good ? remoteSelected : tone == NoticeTone.Warning ? remoteWarning : remoteTile,
            Padding = new Thickness(8, 3, 8, 3), CornerRadius = new CornerRadius(30), HorizontalAlignment = HorizontalAlignment.Left,
            VerticalAlignment = VerticalAlignment.Center, Child = chip };
    }

    private (string Title, NoticeTone Tone) RemoteStatus(Guid id)
    {
        if (!remoteChecks.TryGetValue(id, out var check)) return (Rc("尚未检查", "Not checked"), NoticeTone.Neutral);
        if (check.Stopped) return (Rc("服务已停止", "Service stopped"), NoticeTone.Neutral);
        return check.Health.Forwarding ? (Rc("代理可用", "Reachable"), NoticeTone.Good) : (Rc("需要检查", "Needs attention"), NoticeTone.Warning);
    }

    private FrameworkElement RemoteServerIcon() => new Border
    {
        Width = 39, Height = 39, CornerRadius = new CornerRadius(11), Background = remoteSelected,
        Child = RemoteVector("server", accent, 21)
    };

    private void BuildRemotePane()
    {
        var header = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
        header.Children.Add(RemoteText(Rc("远程代理", "Remote proxy"), 27, bold: true));
        header.Children.Add(RemoteText(Rc("部署和管理自己的 GOST 服务器", "Deploy and manage your own GOST servers"), 12, muted));
        Button DeployButton() => RemoteButton(Rc("部署服务器", "Deploy server"), ConnectServerDialog, DialogButtonKind.Primary, "+");
        panel.Children.Add(Servers.Count == 0 ? header : RemoteBetween(header, DeployButton()));
        if (Servers.Count == 0)
        {
            var empty = Card();
            var centered = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            centered.Children.Add(RemoteServerIcon());
            AddSpaced(centered, RemoteText(Rc("连接你的第一台服务器", "Connect your first server"), 15, bold: true), 13);
            AddSpaced(centered, RemoteText(Rc("在 VPS 上部署 GOST，供各应用独立选用。", "Deploy GOST on a VPS and select it independently for each app."), 13, muted), 9);
            var deploy = DeployButton(); deploy.HorizontalAlignment = HorizontalAlignment.Center;
            AddSpaced(centered, deploy, 9);
            empty.Children.Add(new Grid { Height = 238, Children = { centered } });
            return;
        }
        foreach (var server in Servers)
        {
            var box = Card();
            var identity = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            identity.Children.Add(RemoteText(server.Name, 17, bold: true));
            identity.Children.Add(RemoteText($"{server.Host} · Ubuntu 24.04 LTS · GOST {server.Version}", 11, muted));
            var (statusLabel, tone) = RemoteStatus(server.Id);
            box.Children.Add(RemoteBetween(RemoteActions(RemoteServerIcon(), identity), RemoteChip(statusLabel, tone)));
            AddSpaced(box, RemoteColumns(
                RemoteTile(Rc("HTTPS 代理入口", "HTTPS endpoint"), server.Endpoint.Url, mono: true, endpoint: true),
                RemoteTile(Rc("访问控制", "Access control"), server.Allow, mono: true)), 13);
            if (server.SocksPort is int socks)
                AddSpaced(box, RemoteText($"SOCKS5 · socks5://{new ProxyEndpoint(server.Host, socks.ToString()).Authority} · " +
                    Rc("仅允许指定来源", "Restricted sources only"), 11, remoteFaint, mono: true), 6);
            var bindings = new StackPanel();
            bindings.Children.Add(RemoteText(Rc("使用此代理的应用", "Assigned apps"), 11, remoteFaint));
            var users = TargetApp.All.Where(app => Profile(app.Id).RemoteProxyId == server.Id).ToArray();
            if (users.Length == 0) AddSpaced(bindings, RemoteText(Rc("尚未分配", "None assigned"), 13, muted), 7);
            else AddSpaced(bindings, RemoteActions(users.Select(app => (UIElement)RemoteChip(app.Name, NoticeTone.Good)).ToArray()), 7);
            AddSpaced(box, RemoteBetween(bindings, RemoteActions(
                RemoteButton(Rc("检查代理", "Check proxy"), () => HealthServerDialog(server), glyph: "↻"),
                RemoteButton(Rc("管理", "Manage"), () => ManageServerDialog(server)),
                RemoteButton(Rc("分配应用", "Assign apps"), () => AssignServerDialog(server), DialogButtonKind.Primary))), 13);
            AddSpaced(box, new Border { Height = 1, Background = remoteLine }, 11);
            AddSpaced(box, RemoteBetween(
                RemoteText(Rc("VPS 服务独立运行 · SSH 用于部署和维护", "The VPS runs independently · SSH is used for setup and maintenance"), 11, remoteFaint),
                RemoteText(remoteChecks.TryGetValue(server.Id, out var check) ? Rc("最近验证 ", "Last verified ") + check.Time.ToString("T") : "", 11, remoteFaint)), 11);
        }
    }

    private static void AddSpaced(Panel parent, UIElement content, double top = 8)
    {
        if (top > 0) parent.Children.Add(new Border { Height = top });
        parent.Children.Add(content);
    }

    private ComboBox RemoteSelect(IEnumerable<object> choices, int index = 0) => new()
    {
        ItemsSource = choices, SelectedIndex = index, MinHeight = 34, Padding = new Thickness(9, 6, 9, 6),
        Foreground = ink, Background = field, BorderBrush = remoteLine,
        HorizontalContentAlignment = HorizontalAlignment.Stretch
    };

    private FrameworkElement RemoteField(string label, Control control)
    {
        var fieldPanel = new StackPanel();
        fieldPanel.Children.Add(RemoteText(label, 11.5, muted));
        AddSpaced(fieldPanel, control, 4);
        System.Windows.Automation.AutomationProperties.SetName(control, label);
        return fieldPanel;
    }

    private TextBox RemoteInput(string value, bool mono = false, bool readOnly = false) => new()
    {
        Text = value, IsReadOnly = readOnly, MinHeight = 34, Padding = new Thickness(9, 6, 9, 6), FontSize = 13,
        FontFamily = mono ? new FontFamily("Consolas") : FontFamily, Foreground = ink, Background = field,
        BorderBrush = remoteLine, BorderThickness = new Thickness(1), FlowDirection = mono ? FlowDirection.LeftToRight : FlowDirection
    };

    private PasswordBox RemoteSecret(string value) => new()
    {
        Password = value, MinHeight = 34, Padding = new Thickness(9, 6, 9, 6), Foreground = ink, Background = field,
        BorderBrush = remoteLine, BorderThickness = new Thickness(1), FlowDirection = FlowDirection.LeftToRight
    };

    private Window PrototypeDialog()
    {
        var window = new Window
        {
            Owner = this, Width = 600, SizeToContent = SizeToContent.Height, MaxHeight = Math.Min(640, Math.Max(420, ActualHeight - 26)),
            WindowStartupLocation = WindowStartupLocation.CenterOwner, WindowStyle = WindowStyle.None, AllowsTransparency = true,
            ResizeMode = ResizeMode.NoResize, Background = Brushes.Transparent, Foreground = ink, ShowInTaskbar = false,
            FontFamily = FontFamily, FontSize = 13, FlowDirection = FlowDirection
        };
        window.SizeChanged += (_, _) =>
        {
            if (!window.IsVisible) return;
            window.Left = Left + (ActualWidth - window.ActualWidth) / 2;
            window.Top = Top + (ActualHeight - window.ActualHeight) / 2;
        };
        window.PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) { e.Handled = true; window.Close(); } };
        return window;
    }

    private void ShowPrototypeDialog(Window dialog)
    {
        remoteDialogDepth++;
        if (dialogBackdrop != null) dialogBackdrop.Visibility = Visibility.Visible;
        try { dialog.ShowDialog(); }
        finally
        {
            remoteDialogDepth--;
            if (dialogBackdrop != null && remoteDialogDepth == 0) dialogBackdrop.Visibility = Visibility.Collapsed;
        }
    }

    private void FrameDialog(Window dialog, string title, string subtitle, StackPanel body, UIElement? left, UIElement right, int step = 0)
    {
        dialog.Title = title;
        var frame = new DockPanel();
        var head = new StackPanel();
        head.Children.Add(RemoteText(title, 21, bold: true));
        AddSpaced(head, RemoteText(subtitle, 11.5, muted), 3);
        if (step > 0)
        {
            string[] labels = [Rc("连接服务器", "Connect server"), Rc("代理配置", "Configure proxy"),
                Rc("部署验证", "Deploy and verify"), Rc("分配应用", "Assign apps")];
            AddSpaced(head, RemoteColumns(labels.Select((label, index) =>
            {
                bool active = index + 1 == step;
                var items = new StackPanel();
                items.Children.Add(RemoteText($"{index + 1} {label}", 10.5, active ? accent : remoteFaint, bold: true));
                AddSpaced(items, new Border { Height = 2, Background = active ? accent : index + 1 < step ? remoteSelected : remoteLine }, 6);
                return (FrameworkElement)items;
            }).ToArray()), 12);
        }
        var header = new Border { Child = head, BorderBrush = remoteLine, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(20, 17, 20, 13) };
        DockPanel.SetDock(header, Dock.Top); frame.Children.Add(header);
        var footer = new Border { Child = RemoteBetween(left ?? new Border(), right), BorderBrush = remoteLine, BorderThickness = new Thickness(0, 1, 0, 0),
            Padding = new Thickness(20, 11, 20, 11) };
        DockPanel.SetDock(footer, Dock.Bottom); frame.Children.Add(footer);
        body.Margin = new Thickness(20, 14, 20, 16);
        frame.Children.Add(new ScrollViewer { Content = body, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled });
        dialog.Content = new Border
        {
            Background = background, BorderBrush = remoteLine, BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(16), Child = frame
        };
    }

    private Func<ServerCredentials> CredentialFields(Panel body, bool sudo, ServerCredentials? saved = null)
    {
        var keyMode = saved?.KeyFile == true;
        var path = RemoteInput(saved?.KeyPath ?? "", mono: true);
        var secret = RemoteSecret(saved?.Password ?? "");
        var sudoSecret = RemoteSecret(saved?.SudoPassword ?? "");
        var passwordPanel = new StackPanel();
        var keyPanel = new StackPanel();
        var method = new StackPanel();
        void Render()
        {
            method.Children.Clear();
            method.Children.Add(RemoteText(Rc("登录方式", "Authentication"), 11.5, muted));
            AddSpaced(method, RemoteActions(
                RemoteButton(Rc("密码", "Password"), () => { if (keyMode) { keyMode = false; secret.Clear(); Render(); } },
                    keyMode ? DialogButtonKind.Secondary : DialogButtonKind.Selected),
                RemoteButton("SSH Key", () => { if (!keyMode) { keyMode = true; secret.Clear(); Render(); } },
                    keyMode ? DialogButtonKind.Selected : DialogButtonKind.Secondary, "⚿")), 4);
            passwordPanel.Children.Clear(); keyPanel.Children.Clear();
            if (secret.Parent is Panel previous) previous.Children.Remove(secret);
            if (keyMode)
            {
                var keySource = RemoteSelect([Rc("本地私钥文件", "Local private key")]);
                keyPanel.Children.Add(RemoteField(Rc("密钥来源", "Key source"), keySource));
                if (path.Parent is Panel previousPath) previousPath.Children.Remove(path);
                var choose = RemoteButton(Rc("选择文件", "Choose file"), () =>
                {
                    var picker = new OpenFileDialog { CheckFileExists = true, Title = Rc("选择本地 SSH 私钥", "Choose a local SSH private key") };
                    var owner = Window.GetWindow(path);
                    if ((owner == null ? picker.ShowDialog() : picker.ShowDialog(owner)) == true) path.Text = picker.FileName;
                });
                choose.VerticalAlignment = VerticalAlignment.Bottom;
                AddSpaced(keyPanel, RemoteBetween(RemoteField(Rc("私钥路径", "Private key path"), path), choose));
                AddSpaced(keyPanel, RemoteField(Rc("私钥口令（可选）", "Key passphrase (optional)"), secret));
            }
            else
            {
                passwordPanel.Children.Add(RemoteField(Rc("SSH 密码", "SSH password"), secret));
                AddSpaced(passwordPanel, RemoteText(Rc("密码仅用于本次部署。", "The password is used for this operation."), 11, remoteFaint), 4);
            }
        }
        Render();
        body.Children.Add(method);
        AddSpaced(body, passwordPanel); body.Children.Add(keyPanel);
        if (sudo) AddSpaced(body, RemoteField(Rc("sudo 密码（需要时填写）", "sudo password (if required)"), sudoSecret));
        return () => new ServerCredentials(keyMode, secret.Password, path.Text, sudo ? sudoSecret.Password : "");
    }
    private string RemoteFailure(Exception error)
    {
        string code = error is ServerOperationError fault ? fault.Code : error is ArgumentException ? "invalid-fields" : "connection";
        var description = code switch
        {
            "save-deployed" => Rc("服务器已部署，但本地配置保存失败。请检查本地配置目录权限。", "The server deployed, but its local configuration could not be saved. Check the local configuration directory."),
            "timeout" => Rc("SSH 操作超时。请检查服务器和网络。", "The SSH operation timed out. Check the server and network."),
            "invalid-fields" or "invalid-connection" or "invalid-configuration" => Rc("请检查服务器信息、登录凭据、证书地址、允许来源和端口。", "Check the server details, credentials, TLS identity, allowed source and ports."),
            "fingerprint" => Rc("无法读取 SSH ED25519 指纹。请检查网络和 SSH 端口。", "Unable to read the SSH ED25519 fingerprint. Check the network and SSH port."),
            "host-key" => Rc("SSH 指纹已变化。请通过云厂商控制台核对服务器身份。", "The SSH fingerprint changed. Verify the server identity through your provider."),
            "auth" => Rc("SSH 认证失败。请检查密码或私钥。", "SSH authentication failed. Check the password or private key."),
            "managed" => Rc("这台服务器已有受管 GOST 实例。", "This server already has a managed GOST instance."),
            "system" or "architecture" => Rc("需要 Ubuntu 24.04 LTS、systemd 和 x86_64 或 arm64。", "Ubuntu 24.04 LTS, systemd and x86_64 or arm64 are required."),
            "permission" => Rc("部署需要 root 或 sudo 权限。", "Deployment requires root or sudo access."),
            "port" => Rc("代理端口或证书验证端口 80 被占用。", "A proxy port or certificate challenge port 80 is in use."),
            "certificate" => Rc("签发证书失败。请检查 DNS、公网 IP、Certbot 和公网 TCP 80。", "Issuing the certificate failed. Check DNS, the public IP, Certbot and public TCP port 80."),
            "download" => Rc("下载或校验 GOST 失败。请检查 VPS 能否访问 GitHub。", "GOST download or verification failed. Check GitHub access from the VPS."),
            "firewall" => Rc("无法验证 nftables 访问规则。请检查允许来源和系统支持。", "Could not validate the nftables access rules. Check the allowed source and system support."),
            "busy" => Rc("服务器正在处理另一项操作。", "Another operation is already in progress."),
            "proxy-failed" => Rc("HTTPS 验证未通过，变更已回滚。请检查证书、云安全组和允许来源。", "HTTPS verification failed and the change was rolled back. Check the certificate, cloud firewall and allowed source."),
            "recovery" => Rc("无法确认远程操作结果。恢复 SSH 后请检查服务；未提交的安装会尝试自动回滚。", "The result is unconfirmed. Reconnect to inspect the service. An uncommitted installation attempts automatic rollback."),
            _ => Rc("服务器操作未完成。请检查 SSH、服务器状态和访问规则。", "The server operation did not finish. Check SSH access, server status and access rules.")
        };
        return error is ServerOperationError { RolledBack: true } ?
            description + Rc("已撤销本次代理服务和访问规则。", " The server rolled back this change.") : description;
    }


    private enum WizardPhase { Plan, Working, Failed, Verified }

    private void ConnectServerDialog()
    {
        var dialog = PrototypeDialog();
        int step = 1;
        var phase = WizardPhase.Plan;
        var stage = ServerDeploymentStage.Preflight;
        bool working = false, trusted = false, ipCertificate = false, socksEnabled = false;
        string name = "", host = "", sshPort = "22", user = "", domain = "", publicIp = "", port = "443", allow = "", socksPort = "1080";
        string? fingerprint = null, error = null;
        var credentials = new ServerCredentials(false, "", "", "");
        var ssh = (Host: "", Port: 22, User: "");
        RemoteServer? candidate = null;
        dialog.Closing += (_, e) => e.Cancel = working;

        void Render()
        {
            var body = new StackPanel();
            UIElement left;
            Button right;
            if (step == 1)
            {
                if (error != null) AddSpaced(body, RemoteNotice(error, NoticeTone.Error), 0);
                if (fingerprint == null)
                {
                    var nameField = RemoteInput(name);
                    var hostField = RemoteInput(host, mono: true);
                    var portField = RemoteInput(sshPort, mono: true);
                    var userField = RemoteInput(user, mono: true);
                    AddSpaced(body, RemoteColumns(RemoteField(Rc("服务器名称", "Server name"), nameField),
                        RemoteField(Rc("服务器 IP 或主机名", "Server IP or hostname"), hostField)), error == null ? 0 : 8);
                    AddSpaced(body, RemoteColumns(RemoteField(Rc("SSH 端口", "SSH port"), portField),
                        RemoteField(Rc("SSH 用户名", "SSH username"), userField)), 10);
                    AddSpaced(body, new Border { Height = 8 }, 0);
                    var read = CredentialFields(body, sudo: true, saved: credentials);
                    left = RemoteButton(Rc("取消", "Cancel"), dialog.Close);
                    right = RemoteButton(Rc("检查服务器", "Check server"), async () =>
                    {
                        (name, host, sshPort, user, credentials) = (nameField.Text, hostField.Text, portField.Text, userField.Text, read());
                        await Work(async () =>
                        {
                            ssh = RemoteServer.Address(host, sshPort, user);
                            credentials.Validate();
                            if (name.Trim().Length is < 1 or > 80) throw new ArgumentException();
                            if (Servers.Any(s => s.Host == ssh.Host && s.SshPort == ssh.Port)) throw new ServerOperationError("managed");
                            fingerprint = await RemoteServerClient.Fingerprint(ssh.Host, ssh.Port, ssh.User);
                            trusted = false;
                        });
                    }, DialogButtonKind.Primary, "→");
                }
                else
                {
                    AddSpaced(body, RemoteNotice(Rc("从云厂商控制台或服务器可信记录核对下面的 ED25519 指纹。",
                        "Compare the ED25519 fingerprint with your provider's console or another trusted record."),
                        NoticeTone.Warning, Rc("首次连接 · 核对主机指纹", "First connection · verify the host fingerprint")), error == null ? 0 : 8);
                    AddSpaced(body, RemoteColumns(RemoteTile(Rc("服务器", "Server"), $"{ssh.Host}:{ssh.Port}", mono: true),
                        RemoteTile(Rc("登录用户", "Login user"), ssh.User, mono: true)));
                    AddSpaced(body, RemoteBox(fingerprint));
                    var trust = RemoteCheckBox(Rc("我已通过可信来源核对指纹", "I verified the fingerprint through a trusted source"), trusted);
                    AddSpaced(body, trust);
                    left = RemoteButton(Rc("返回", "Back"), () => { fingerprint = null; trusted = false; error = null; Render(); });
                    right = RemoteButton(Rc("信任并测试登录", "Trust and test login"), async () =>
                    {
                        if (!trusted || fingerprint == null) return;
                        var verified = fingerprint;
                        await Work(async () =>
                        {
                            var reply = await RemoteServerClient.Perform(ServerAction.Preflight, ssh.Host, ssh.Port, ssh.User, verified, credentials);
                            if (reply.Has("managed")) throw new ServerOperationError("managed");
                            if (allow.Length == 0 && reply.Value("source") is string source)
                            {
                                try { allow = RemoteServer.AllowedSource(source); } catch (ArgumentException) { }
                            }
                            step = 2;
                        });
                    }, DialogButtonKind.Primary);
                    right.IsEnabled = trusted;
                    trust.Checked += (_, _) => { trusted = true; right.IsEnabled = true; };
                    trust.Unchecked += (_, _) => { trusted = false; right.IsEnabled = false; };
                }
            }
            else if (step == 2)
            {
                body.Children.Add(RemoteBetween(RemoteChip(Rc("SSH 登录已验证", "SSH login verified"), NoticeTone.Good),
                    RemoteText(Rc("Ubuntu 24.04 LTS · 可用管理权限", "Ubuntu 24.04 LTS · administrative access available"), 11, remoteFaint)));
                if (error != null) AddSpaced(body, RemoteNotice(error, NoticeTone.Error));
                var tls = RemoteSelect([Rc("使用域名证书", "Use domain certificate"), Rc("使用公网 IP 证书", "Use public IP certificate")], ipCertificate ? 1 : 0);
                var portField = RemoteInput(port, mono: true);
                AddSpaced(body, RemoteColumns(RemoteField(Rc("TLS 地址", "TLS identity"), tls),
                    RemoteField(Rc("HTTPS 代理端口", "HTTPS proxy port"), portField)), 8);
                bool hasIp = RemoteServer.PlainIP(ssh.Host, out _);
                var domainField = RemoteInput(domain, mono: true);
                var ipField = RemoteInput(hasIp ? ssh.Host : publicIp, mono: true, readOnly: hasIp);
                var identity = new StackPanel();
                var domainRow = RemoteField(Rc("代理域名", "Proxy domain"), domainField);
                var ipRow = RemoteField(Rc("代理 IP", "Proxy IP"), ipField);
                identity.Children.Add(domainRow); identity.Children.Add(ipRow);
                AddSpaced(body, identity);
                var allowField = RemoteInput(allow, mono: true);
                AddSpaced(body, RemoteField(Rc("允许的客户端出口 IP / CIDR", "Allowed client egress IP / CIDR"), allowField));
                AddSpaced(body, RemoteText(Rc("填写你当前网络的公网出口。更换网络后可在「管理」中更新。",
                    "Enter your current public IP. Update it under Manage when your network changes."), 11, remoteFaint), 4);
                var socks = RemoteCheckBox(Rc("同时启用受源地址限制的 SOCKS5 入口", "Also enable a source-restricted SOCKS5 listener"), socksEnabled);
                AddSpaced(body, socks);
                var socksField = RemoteInput(socksPort, mono: true);
                var socksRow = RemoteField(Rc("SOCKS5 端口", "SOCKS5 port"), socksField);
                AddSpaced(body, socksRow, 4);
                var hint = new StackPanel(); AddSpaced(body, hint);
                void SyncFields()
                {
                    ipCertificate = tls.SelectedIndex == 1; socksEnabled = socks.IsChecked == true;
                    domainRow.Visibility = ipCertificate ? Visibility.Collapsed : Visibility.Visible;
                    ipRow.Visibility = ipCertificate ? Visibility.Visible : Visibility.Collapsed;
                    socksRow.Visibility = socksEnabled ? Visibility.Visible : Visibility.Collapsed;
                    hint.Children.Clear();
                    hint.Children.Add(RemoteNotice(ipCertificate
                        ? Rc("公网 IP 证书需要频繁自动续签。部署会配置自动续签和重载。", "A public IP certificate requires frequent renewal. Deployment configures renewal and reload.")
                        : Rc("部署会检查域名是否指向这台 VPS，并为 HTTPS 入口配置证书和续签。", "Deployment checks the domain and configures an HTTPS certificate and renewal.")));
                }
                SyncFields();
                tls.SelectionChanged += (_, _) => SyncFields();
                socks.Checked += (_, _) => SyncFields(); socks.Unchecked += (_, _) => SyncFields();
                void SaveDraftInputs() => (domain, publicIp, port, allow, socksPort) = (domainField.Text, ipField.Text, portField.Text, allowField.Text, socksField.Text);
                left = RemoteButton(Rc("返回", "Back"), () =>
                {
                    SaveDraftInputs(); fingerprint = null; trusted = false; step = 1; error = null; Render();
                });
                right = RemoteButton(Rc("查看部署计划", "Review deployment plan"), () =>
                {
                    SaveDraftInputs();
                    try
                    {
                        candidate = RemoteServer.Create(Guid.NewGuid(), name, ssh.Host, ssh.Port.ToString(), ssh.User, fingerprint!,
                            ipCertificate ? publicIp : domain, port, allow, socksEnabled ? socksPort : null, ipCertificate);
                        step = 3; phase = WizardPhase.Plan; error = null;
                    }
                    catch (Exception ex) { error = RemoteFailure(ex); }
                    Render();
                }, DialogButtonKind.Primary, "→");
            }
            else if (step == 3)
            {
                var plan = candidate!;
                body.Children.Add(RemoteColumns(RemoteTile(Rc("HTTPS 代理入口", "HTTPS endpoint"), plan.Endpoint.Url, mono: true, endpoint: true),
                    RemoteTile(Rc("允许来源", "Allowed source"), plan.Allow, mono: true)));
                if (phase == WizardPhase.Plan)
                {
                    AddSpaced(body, RemoteNotice(Rc("将在 VPS 上安装 GOST v3、创建专用 systemd 服务和代理访问规则，再从当前设备验证 TLS 与代理转发。",
                        "Installs GOST v3, creates a dedicated systemd service and access rules, then verifies TLS and forwarding from this device.")));
                    AddSpaced(body, RemoteText(Rc("SSH 登录方式", "SSH authentication") + " · " + (credentials.KeyFile ? "SSH Key" : Rc("密码", "Password")) +
                        "　　SOCKS5 · " + (socksEnabled ? Rc("受限开放", "Restricted") : Rc("关闭", "Off")), 11, remoteFaint));
                    AddSpaced(body, RemoteText(Rc("证书签发与续签需要 VPS 公网 TCP 80。继续即同意使用 Let’s Encrypt 签发证书。", "Certificate issuance and renewal require public TCP port 80. Proceed to use Let’s Encrypt to issue the certificate."), 11, remoteFaint), 4);
                }
                else
                {
                    AddSpaced(body, DeploymentProgress(phase, stage), 9);
                    if (phase == WizardPhase.Failed && error != null) AddSpaced(body, RemoteNotice(error, NoticeTone.Error));
                    if (phase == WizardPhase.Verified)
                        AddSpaced(body, RemoteNotice(Rc("HTTPS 代理已验证。GOST 由 VPS 持续运行，SSH 会话已结束。",
                            "The HTTPS proxy is verified. GOST continues to run on the VPS, and the SSH session has ended."), NoticeTone.Good));
                }
                left = phase switch
                {
                    WizardPhase.Working => RemoteText(Rc("部署进行中", "Deployment in progress"), 11, remoteFaint),
                    WizardPhase.Verified => RemoteButton(Rc("稍后分配", "Assign later"), dialog.Close),
                    _ => RemoteButton(phase == WizardPhase.Failed ? Rc("返回配置", "Back to configuration") : Rc("返回", "Back"),
                        () => { step = 2; phase = WizardPhase.Plan; error = null; Render(); })
                };
                right = phase switch
                {
                    WizardPhase.Working => RemoteButton(Rc("正在部署…", "Deploying…"), () => { }, DialogButtonKind.Primary),
                    WizardPhase.Verified => RemoteButton(Rc("选择应用", "Choose apps"), () => { step = 4; Render(); }, DialogButtonKind.Primary, "→"),
                    WizardPhase.Failed => RemoteButton(Rc("重试部署", "Retry deployment"), Deploy, DialogButtonKind.Primary, "↻"),
                    _ => RemoteButton(Rc("开始部署", "Deploy"), Deploy, DialogButtonKind.Primary)
                };
                right.IsEnabled = phase != WizardPhase.Working;
            }
            else
            {
                body.Children.Add(RemoteNotice(Rc("选择需要使用此代理的应用。正在运行的应用保留当前连接，重启后应用新设置。",
                    "Select the apps that will use this proxy. Running apps keep their current connections until they are restarted."), NoticeTone.Good));
                var choices = AssignmentRows(body, candidate!);
                if (error != null) AddSpaced(body, RemoteNotice(error, NoticeTone.Error));
                AddSpaced(body, RemoteText(Rc("选择结果将写入各应用的代理设置。", "Your choices will be saved to each app's proxy settings."), 11, remoteFaint));
                left = RemoteButton(Rc("稍后分配", "Assign later"), dialog.Close);
                right = RemoteButton(Rc("完成并保存", "Finish and save"), () =>
                {
                    try { SaveAssignments(candidate!, choices); dialog.Close(); }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { error = Rc("无法保存本地设置。", "Unable to save local settings."); Render(); }
                }, DialogButtonKind.Primary, "✓");
            }
            if (working && step < 3)
            {
                body.IsEnabled = left.IsEnabled = right.IsEnabled = false;
                AddSpaced(body, RemoteText(Rc("正在检查 SSH…", "Checking SSH…"), 11, remoteFaint));
            }
            FrameDialog(dialog, Rc("部署 GOST 服务器", "Deploy a GOST server"),
                Rc("SSH 完成安装后，应用直接连接 VPS 的 HTTPS 代理入口。", "After SSH finishes setup, apps connect directly to the VPS HTTPS proxy."), body, left, right, step);
        }

        async Task Work(Func<Task> operation)
        {
            if (working) return;
            working = true; error = null; Render();
            try { await operation(); }
            catch (Exception ex)
            {
                if (step == 3) phase = WizardPhase.Failed;
                if (step == 1 && ex is ServerOperationError { Code: "auth" or "host-key" })
                {
                    trusted = false; fingerprint = null; credentials = credentials with { Password = "" };
                }
                error = RemoteFailure(ex);
            }
            finally { working = false; Render(); }
        }

        async void Deploy()
        {
            if (candidate is not RemoteServer plan || working) return;
            phase = WizardPhase.Working; stage = ServerDeploymentStage.Preflight;
            await Work(async () =>
            {
                var progress = new Progress<ServerDeploymentStage>(reported =>
                {
                    if (phase != WizardPhase.Working || (int)reported <= (int)stage) return;
                    stage = reported; Render();
                });
                var response = await RemoteServerClient.Change(ServerAction.Deploy, plan, credentials, progress);
                var verified = plan with { Version = response.Value("version") ?? "3" };
                try { PutRemote(verified); }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    throw new ServerOperationError("save-deployed");
                }
                remoteChecks[verified.Id] = (DateTimeOffset.Now, RemoteHealth.Verified, false);
                candidate = verified; credentials = new ServerCredentials(false, "", "", "");
                phase = WizardPhase.Verified;
                Build(); RestoreDraft();
            });
        }

        Render();
        ShowPrototypeDialog(dialog);
        Build(); RestoreDraft(); SetupTray();
    }

    private CheckBox RemoteCheckBox(string label, bool selected = false) => new()
    {
        Content = RemoteText(label, 12, muted), IsChecked = selected, Foreground = muted, VerticalContentAlignment = VerticalAlignment.Center
    };

    private Border RemoteBox(string value, double maxHeight = double.PositiveInfinity)
    {
        var text = RemoteInput(value, mono: true, readOnly: true);
        text.FontSize = 11; text.Background = card; text.Padding = new Thickness(10);
        text.TextWrapping = TextWrapping.Wrap;
        text.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        text.MaxHeight = maxHeight;
        return new Border { Child = text, CornerRadius = new CornerRadius(8) };
    }

    private FrameworkElement DeploymentProgress(WizardPhase phase, ServerDeploymentStage stage)
    {
        string[] labels = [Rc("检查系统、权限和端口", "Check the system, permissions and ports"), Rc("安装并校验 GOST v3", "Install and verify GOST v3"),
            Rc("配置 TLS 和访问规则", "Configure TLS and access control"), Rc("启动 systemd 服务", "Start the systemd service"),
            Rc("从本机验证 HTTPS 代理", "Verify the HTTPS proxy from this device")];
        int done = phase == WizardPhase.Verified ? labels.Length : (int)stage;
        var block = new StackPanel();
        var meter = new ProgressBar { Height = 5, Background = remoteLine, Foreground = remotePrimary, Minimum = 0,
            Maximum = labels.Length, Value = done, BorderThickness = new Thickness(0) };
        System.Windows.Automation.AutomationProperties.SetName(meter, Rc("部署进度", "Deployment progress"));
        block.Children.Add(meter);
        var log = new StackPanel();
        for (int i = 0; i < labels.Length; i++)
        {
            bool current = i == done && phase == WizardPhase.Working;
            bool failed = i == done && phase == WizardPhase.Failed;
            AddSpaced(log, RemoteText((failed ? "×" : i < done ? "✓" : current ? "›" : "·") + "   " + labels[i], 11,
                failed ? remoteRed : i < done ? accent : current ? remoteLink : muted), i == 0 ? 0 : 8);
        }
        AddSpaced(block, new Border { Background = card, CornerRadius = new CornerRadius(8), Padding = new Thickness(9), Child = log });
        return block;
    }

    private Dictionary<string, CheckBox> AssignmentRows(Panel body, RemoteServer server)
    {
        var rows = new Dictionary<string, CheckBox>();
        foreach (var app in TargetApp.All)
        {
            var choice = RemoteCheckBox(app.Name, Profile(app.Id).RemoteProxyId == server.Id);
            choice.Content = RemoteActions(RemoteVector(app.Id, ink), RemoteText(app.Name, 13, bold: true));
            var state = RemoteText(Running(app.Id) ? Rc("运行中 · 重启后生效", "Running · applies after restart") : T("NotRunning"), 11, remoteFaint);
            AddSpaced(body, new Border { Child = RemoteBetween(choice, state), BorderBrush = remoteLine, BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(8), Padding = new Thickness(10, 8, 10, 8) }, 6);
            rows.Add(app.Id, choice);
        }
        return rows;
    }

    private void SaveAssignments(RemoteServer server, Dictionary<string, CheckBox> choices)
    {
        var next = settings;
        foreach (var (id, choice) in choices)
        {
            var previous = Profile(id).RemoteProxyId;
            Guid? selected = choice.IsChecked == true ? server.Id : previous == server.Id ? null : previous;
            next = next.Select(id) with { RemoteProxyId = selected };
        }
        SaveRemoteSettings(next.Select(settings.SelectedApplication));
        foreach (var id in choices.Keys) sourceDrafts.Remove(id);
        ClearResults();
    }

    private void AssignServerDialog(RemoteServer server)
    {
        var dialog = PrototypeDialog();
        var body = new StackPanel();
        body.Children.Add(RemoteNotice(Rc("调整各应用的代理来源。取消勾选会将原先使用此服务器的应用切回已保存的手动代理。",
            "Adjust each app's proxy source. Unchecking an assigned app restores its saved manual proxy.")));
        var choices = AssignmentRows(body, server);
        var save = RemoteButton(Rc("保存分配", "Save assignments"), () =>
        {
            try { SaveAssignments(server, choices); dialog.Close(); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            { AddSpaced(body, RemoteNotice(Rc("无法保存本地设置。", "Unable to save local settings."), NoticeTone.Error)); }
        }, DialogButtonKind.Primary);
        FrameDialog(dialog, Rc("分配应用", "Assign apps"), server.Name, body, RemoteButton(Rc("取消", "Cancel"), dialog.Close), save);
        ShowPrototypeDialog(dialog);
        Build(); RestoreDraft(); SetupTray();
    }

    private bool InUse(RemoteServer server) => TargetApp.All.Any(app =>
        Profile(app.Id).RemoteProxyId == server.Id ||
        (Running(app.Id) && launchEndpoints.GetValueOrDefault(app.Id) == server.Endpoint));

    private void ManageServerDialog(RemoteServer server) => ServerDialog(server, healthInitially: false);
    private void HealthServerDialog(RemoteServer server) => ServerDialog(server, healthInitially: true);

    private void ServerDialog(RemoteServer server, bool healthInitially)
    {
        var dialog = PrototypeDialog();
        bool working = false, reassign = false;
        dialog.Closing += (_, e) => e.Cancel = working;
        void ShowManage()
        {
            var body = new StackPanel();
            var state = RemoteStatus(server.Id);
            body.Children.Add(RemoteColumns(RemoteTile(Rc("运行状态", "Service status"), state.Title),
                RemoteTile(Rc("HTTPS 代理入口", "HTTPS endpoint"), server.Endpoint.Url, mono: true, endpoint: true)));
            var sshTile = RemoteTile(Rc("SSH 管理端点", "SSH management endpoint"),
                $"{server.User}@{new ProxyEndpoint(server.Host, server.SshPort.ToString()).Authority}", mono: true);
            var verifyKey = RemoteButton("⚿", () => ShowOperation(ServerAction.Status), DialogButtonKind.Link);
            verifyKey.ToolTip = Rc("核对主机指纹", "Verify host fingerprint");
            System.Windows.Automation.AutomationProperties.SetName(verifyKey, Rc("核对主机指纹", "Verify host fingerprint"));
            AddSpaced(body, RemoteColumns(RemoteTile(Rc("允许来源", "Allowed source"), server.Allow, mono: true),
                RemoteBetween(sshTile, verifyKey)));
            var stopped = remoteChecks.TryGetValue(server.Id, out var check) && check.Stopped;
            var maintain = new WrapPanel();
            maintain.Children.Add(OperationButton(ServerAction.Access));
            maintain.Children.Add(OperationButton(ServerAction.Update));
            maintain.Children.Add(OperationButton(stopped ? ServerAction.Start : ServerAction.Restart));
            maintain.Children.Add(RemoteButton(Rc("重新验证", "Verify again"), () => _ = ShowHealth(), glyph: "↻"));
            foreach (FrameworkElement button in maintain.Children) button.Margin = new Thickness(0, 0, 8, 4);
            AddSpaced(body, maintain, 14);
            AddSpaced(body, new Border { Height = 1, Background = remoteLine });
            var stop = OperationButton(ServerAction.Stop); stop.IsEnabled = !stopped;
            AddSpaced(body, RemoteBetween(RemoteText(Rc("停止或卸载会影响正在使用此服务器的连接。",
                "Stopping or uninstalling affects connections using this server."), 11, remoteFaint), RemoteActions(stop,
                OperationButton(ServerAction.Uninstall, DialogButtonKind.Danger))));
            FrameDialog(dialog, Rc("管理服务器", "Manage server"), server.Name + " · " + server.Host, body, null,
                RemoteButton(Rc("完成", "Done"), dialog.Close, DialogButtonKind.Primary));
        }

        Button OperationButton(ServerAction operation, DialogButtonKind kind = DialogButtonKind.Secondary)
            => RemoteButton(OperationTitle(operation), () => ShowOperation(operation), kind);

        async Task ShowHealth()
        {
            var body = new StackPanel();
            body.Children.Add(RemoteColumns(RemoteTile(Rc("HTTPS 入口", "HTTPS endpoint"), server.Endpoint.Url, mono: true, endpoint: true),
                RemoteTile(Rc("验证时间", "Verified at"), "—", mono: true)));
            AddSpaced(body, RemoteText(Rc("正在检查代理…", "Checking the proxy…"), 12, muted));
            FrameDialog(dialog, Rc("代理健康检查", "Proxy health check"), server.Name, body,
                RemoteButton(Rc("管理服务器", "Manage server"), ShowManage, DialogButtonKind.Link),
                RemoteButton(Rc("完成", "Done"), dialog.Close, DialogButtonKind.Primary));
            var requested = server;
            var currentContent = dialog.Content;
            RemoteHealth result = await ProxyProbe.CheckRemote(requested.Endpoint);
            if (Servers.FirstOrDefault(item => item.Id == requested.Id) != requested) return;
            var time = DateTimeOffset.Now;
            var stopped = !result.Port && remoteChecks.TryGetValue(requested.Id, out var previous) && previous.Stopped;
            remoteChecks[requested.Id] = (time, result, stopped);
            if (!ReferenceEquals(currentContent, dialog.Content)) return;
            body.Children.Clear();
            var yes = Rc("已验证", "Verified");
            var unverified = Rc("未验证", "Unverified");
            body.Children.Add(RemoteColumns(RemoteTile(Rc("HTTPS 入口", "HTTPS endpoint"), requested.Endpoint.Url, mono: true, endpoint: true),
                RemoteTile(Rc("验证时间", "Verified at"), time.ToString("T"), mono: true)));
            AddSpaced(body, RemoteColumns(RemoteTile(Rc("端口", "Port"), result.Port ? Rc("可达", "Reachable") : Rc("不可用", "Unavailable")),
                RemoteTile("TLS", result.Tls ? Rc("有效", "Valid") : unverified), RemoteTile(Rc("代理转发", "Forwarding"), result.Forwarding ? yes : unverified)));
            AddSpaced(body, result.Forwarding
                ? RemoteNotice(Rc("从本机经代理建立了新的 HTTPS 连接。", "A new HTTPS connection was established through the proxy."), NoticeTone.Good)
                : RemoteNotice(Rc("请在「管理」中检查服务状态或访问规则。", "Check the service or access rules under Manage."), NoticeTone.Warning));
        }

        void ShowOperation(ServerAction action, string? replacement = null, string? message = null, bool failed = false)
        {
            var body = new StackPanel();
            if (message != null) AddSpaced(body, RemoteNotice(message, failed ? NoticeTone.Error : NoticeTone.Good), 0);
            string title = OperationTitle(action);
            var back = RemoteButton(Rc("返回管理", "Back to management"), ShowManage);
            Button confirm;
            if (action == ServerAction.Uninstall && InUse(server))
            {
                var bound = TargetApp.All.Where(app => Profile(app.Id).RemoteProxyId == server.Id ||
                    (Running(app.Id) && launchEndpoints.GetValueOrDefault(app.Id) == server.Endpoint)).Select(a => a.Name);
                AddSpaced(body, RemoteNotice(Rc("先为以下应用重新分配代理，并停止仍在使用此服务器的进程：",
                    "Reassign these apps and stop any processes still using the server: ") + string.Join("、", bound), NoticeTone.Warning), 0);
                confirm = RemoteButton(Rc("查看应用分配", "View app assignments"), () => { reassign = true; dialog.Close(); }, DialogButtonKind.Primary);
            }
            else if (action == ServerAction.Status && replacement == null)
            {
                confirm = RemoteButton(Rc("读取服务器指纹", "Read host fingerprint"), async () =>
                {
                    await RunOperation(async () =>
                    {
                        string actual = await RemoteServerClient.Fingerprint(server.Host, server.SshPort, server.User);
                        if (actual == server.Fingerprint)
                            ShowOperation(action, message: Rc("服务器指纹与已保存记录一致。", "The server fingerprint matches the saved key."));
                        else ShowOperation(action, replacement: actual);
                    });
                }, DialogButtonKind.Primary);
            }
            else
            {
                var allow = RemoteInput(server.Allow, mono: true);
                if (action == ServerAction.Access)
                    AddSpaced(body, RemoteField(Rc("允许的客户端出口 IP / CIDR", "Allowed client egress IP / CIDR"), allow), message == null ? 0 : 8);
                if (replacement != null) AddSpaced(body, RemoteBox(server.Fingerprint + "\n" + replacement), message == null ? 0 : 8);
                var read = CredentialFields(body, server.User != "root");
                var check = RemoteCheckBox(replacement == null
                    ? Rc("确认使用以上 SSH 凭据执行此操作", "Confirm to run using these SSH credentials")
                    : Rc("我已核对新指纹", "I verified the new fingerprint"));
                AddSpaced(body, check);
                confirm = RemoteButton(replacement == null ? Rc("确认", "Confirm ") + title : Rc("保存新指纹", "Save new fingerprint"), async () =>
                {
                    if (check.IsChecked != true) return;
                    var credentials = read();
                    await RunOperation(async () =>
                    {
                        credentials.Validate();
                        var plan = action == ServerAction.Access ? server with { Allow = RemoteServer.AllowedSource(allow.Text) } : server;
                        if (replacement != null) plan = plan with { Fingerprint = replacement };
                        var changed = action is ServerAction.Access or ServerAction.Update;
                        if (action == ServerAction.Uninstall && InUse(plan)) { ShowOperation(action); return; }
                        var reply = changed ? await RemoteServerClient.Change(action, plan, credentials) : await RemoteServerClient.Perform(action, plan, credentials);
                        if (action == ServerAction.Uninstall)
                        {
                            if (!reply.Has("removed")) throw new ServerOperationError("recovery");
                            SaveRemoteSettings(settings with { RemoteServers = Servers.Where(x => x.Id != plan.Id).ToList() });
                            remoteChecks.Remove(plan.Id); working = false; dialog.Close();
                            return;
                        }
                        if (changed || replacement != null)
                        {
                            server = plan with { Version = reply.Value("version") ?? plan.Version };
                            PutRemote(server);
                        }
                        var health = reply.Has("running") ? await ProxyProbe.CheckRemote(server.Endpoint) : RemoteHealth.Unavailable;
                        remoteChecks[server.Id] = (DateTimeOffset.Now, health, reply.Has("stopped"));
                        ShowManage();
                    });
                }, action == ServerAction.Uninstall ? DialogButtonKind.Danger : DialogButtonKind.Primary);
                confirm.IsEnabled = false;
                check.Checked += (_, _) => confirm.IsEnabled = true;
                check.Unchecked += (_, _) => confirm.IsEnabled = false;
            }
            FrameDialog(dialog, title, OperationDescription(action), body, back, confirm);

            async Task RunOperation(Func<Task> operation)
            {
                if (working) return;
                working = true;
                var original = dialog.Content as FrameworkElement;
                if (original != null) original.IsEnabled = false;
                AddSpaced(body, RemoteText(Rc("正在执行服务器操作…", "Running the server operation…"), 11, remoteFaint));
                try { await operation(); }
                catch (Exception ex) { ShowOperation(action, replacement, RemoteFailure(ex), failed: true); }
                finally { working = false; if (original != null) original.IsEnabled = true; }
            }
        }

        if (healthInitially) _ = ShowHealth(); else ShowManage();
        ShowPrototypeDialog(dialog);
        if (reassign) AssignServerDialog(server);
        else { Build(); RestoreDraft(); SetupTray(); }
    }

    private string OperationTitle(ServerAction action) => action switch
    {
        ServerAction.Access => Rc("修改访问规则", "Change allowed source"),
        ServerAction.Update => Rc("检查并更新 GOST", "Check and update GOST"),
        ServerAction.Start => Rc("启动服务", "Start service"),
        ServerAction.Restart => Rc("重启服务", "Restart service"),
        ServerAction.Stop => Rc("停止服务", "Stop service"),
        ServerAction.Uninstall => Rc("卸载代理", "Uninstall proxy"),
        _ => Rc("核对主机指纹", "Verify host fingerprint")
    };

    private string OperationDescription(ServerAction action) => action switch
    {
        ServerAction.Access => Rc("将验证新来源能够访问代理，再提交新的规则。", "Verifies access from the new source before committing the rule."),
        ServerAction.Update => Rc("将校验新版本并验证服务。更新失败时恢复上一版。", "Checks the new version and verifies the service. A failed update restores the prior version."),
        ServerAction.Start or ServerAction.Restart => Rc("现有连接可能短暂中断。", "Existing connections may be briefly interrupted."),
        ServerAction.Stop => Rc("停止后，使用此代理的应用无法建立新的代理连接。", "Apps using this proxy cannot establish new connections while it is stopped."),
        ServerAction.Uninstall => Rc("将移除本项目安装的 GOST 服务和专用访问规则。", "Removes the GOST service and access rules installed by this launcher."),
        _ => Rc("在可信渠道核对 ED25519 指纹后，再保存新记录。", "Verify the ED25519 fingerprint through a trusted source before saving it.")
    };

    private void RemoteDetailsDialog()
    {
        if (report.Length == 0) return;
        var dialog = PrototypeDialog();
        var body = new StackPanel();
        body.Children.Add(RemoteBox(report, 250));
        FrameDialog(dialog, Rc("连接详细报告", "Connection report"), Target.Name, body,
            RemoteButton(Rc("复制报告", "Copy report"), () => Clipboard.SetText(report), DialogButtonKind.Link),
            RemoteButton(Rc("完成", "Done"), dialog.Close, DialogButtonKind.Primary));
        ShowPrototypeDialog(dialog);
    }
}
