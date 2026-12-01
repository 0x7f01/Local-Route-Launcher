using System.Security.Cryptography;
using System.Text;
using Renci.SshNet;
using Renci.SshNet.Common;

namespace LocalRouteLauncher;

internal sealed record ServerCredentials(bool KeyFile, string Password, string KeyPath, string SudoPassword)
{
    public void Validate()
    {
        if ((!KeyFile && Password.Length == 0) || (KeyFile && !File.Exists(KeyPath)) ||
            new[] { Password, SudoPassword }.Any(x => x.Length > 3950 || x.Contains('\r') || x.Contains('\n') || x.Contains('\0')))
            throw new ArgumentException("invalid-connection");
    }
}

internal sealed class ServerOperationError(string code, bool rolledBack = false) : Exception(code)
{
    public string Code { get; } = code;
    public bool RolledBack { get; } = rolledBack;
}

internal enum ServerDeploymentStage { Preflight, Install, Configure, Start, Verify }

internal enum ServerAction { Preflight, Deploy, Access, Update, Status, Start, Restart, Stop, Uninstall, Commit, Rollback }

internal sealed record ServerReply(string[] Events)
{
    public bool Has(string value) => Events.Contains(value);
    public string? Value(string name) => Events.FirstOrDefault(x => x.StartsWith(name + ":", StringComparison.Ordinal))?[(name.Length + 1)..];
}

internal static class RemoteServerClient
{
    private static ConnectionInfo Connection(string host, int port, string user, AuthenticationMethod method)
    {
        var info = new ConnectionInfo(host, port, user, method) { Timeout = TimeSpan.FromSeconds(8) };
        foreach (var key in info.HostKeyAlgorithms.Keys.Where(k => k != "ssh-ed25519").ToArray())
            info.HostKeyAlgorithms.Remove(key);
        return info;
    }

    public static async Task<string> Fingerprint(string host, int port, string user)
    {
        using var method = new NoneAuthenticationMethod(user);
        using var client = new SshClient(Connection(host, port, user, method));
        string? fingerprint = null;
        client.HostKeyReceived += (_, args) =>
        {
            if (args.HostKeyName == "ssh-ed25519") fingerprint = "SHA256:" + args.FingerPrintSHA256;
            args.CanTrust = false;
        };
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        try { await client.ConnectAsync(timeout.Token); }
        catch (Exception ex) when (ex is SshException or OperationCanceledException or System.Net.Sockets.SocketException) { }
        return fingerprint ?? throw new ServerOperationError("fingerprint");
    }

    private static string Quote(string value) => "'" + value.Replace("'", "'\\''", StringComparison.Ordinal) + "'";

    public static async Task<ServerReply> Perform(ServerAction action, string host, int port, string user, string fingerprint,
        ServerCredentials credentials, RemoteServer? configuration = null, string? token = null, IProgress<ServerDeploymentStage>? progress = null)
    {
        credentials.Validate();
        configuration?.Validate();
        using var stream = typeof(RemoteServerClient).Assembly.GetManifestResourceStream("GostDeploy.sh")
            ?? throw new ServerOperationError("resource");
        using var scriptReader = new StreamReader(stream);
        var script = (await scriptReader.ReadToEndAsync()).Replace("\r\n", "\n", StringComparison.Ordinal);
        using var keyFile = credentials.KeyFile ? (credentials.Password.Length == 0
            ? new PrivateKeyFile(credentials.KeyPath) : new PrivateKeyFile(credentials.KeyPath, credentials.Password)) : null;
        AuthenticationMethod authentication = keyFile == null
            ? new PasswordAuthenticationMethod(user, credentials.Password)
            : new PrivateKeyAuthenticationMethod(user, keyFile);
        using var client = new SshClient(Connection(host, port, user, authentication)) { KeepAliveInterval = TimeSpan.FromSeconds(10) };
        bool mismatch = false;
        client.HostKeyReceived += (_, args) =>
        {
            args.CanTrust = args.HostKeyName == "ssh-ed25519" && ("SHA256:" + args.FingerPrintSHA256) == fingerprint;
            mismatch = !args.CanTrust;
        };
        try
        {
            using (var connectTimeout = new CancellationTokenSource(TimeSpan.FromSeconds(10)))
                await client.ConnectAsync(connectTimeout.Token);
            var arguments = new List<string> { "/bin/bash", "-c", script, "--", action.ToString().ToLowerInvariant(), token ?? Guid.NewGuid().ToString("N") };
            if (configuration != null)
            {
                arguments.AddRange([configuration.ProxyHost, configuration.ProxyPort.ToString(System.Globalization.CultureInfo.InvariantCulture),
                    configuration.Allow, (configuration.SocksPort ?? 0).ToString(System.Globalization.CultureInfo.InvariantCulture),
                    configuration.IpCertificate ? "ip" : "domain"]);
            }
            bool sudo = user != "root", sendPassword = sudo && credentials.SudoPassword.Length > 0;
            var prefix = action == ServerAction.Preflight ? "printf 'LRL:source:%s\\n' \"${SSH_CONNECTION%% *}\"; " : "";
            if (sudo) prefix += sendPassword ? "sudo -S -p '' -- " : "sudo -n -- ";
            using var command = client.CreateCommand(prefix + string.Join(" ", arguments.Select(Quote)));
            command.CommandTimeout = action is ServerAction.Deploy or ServerAction.Update ? TimeSpan.FromMinutes(9) : TimeSpan.FromSeconds(28);
            var task = command.ExecuteAsync(CancellationToken.None);
            var streamed = progress == null ? null : Task.Run(() => ReadEvents(command.OutputStream, progress));
            if (sendPassword)
            {
                using var input = command.CreateInputStream();
                var secret = Encoding.UTF8.GetBytes(credentials.SudoPassword + "\n");
                try { await input.WriteAsync(secret); }
                finally { CryptographicOperations.ZeroMemory(secret); }
            }
            await task;
            var events = streamed == null
                ? command.Result.Split('\n').Where(line => line.StartsWith("LRL:", StringComparison.Ordinal)).Select(line => line[4..].Trim()).ToArray()
                : await streamed;
            if (command.ExitStatus != 0)
            {
                if (events.Contains("recovery-required")) throw new ServerOperationError("recovery");
                var reason = events.LastOrDefault(line => line.StartsWith("error:", StringComparison.Ordinal));
                if (reason != null) throw new ServerOperationError(reason[6..], events.Contains("rolled-back"));
                throw new ServerOperationError(command.Error.Contains("sudo:", StringComparison.Ordinal) ? "permission" : "connection");
            }
            return events.Length == 0 ? throw new ServerOperationError("connection") : new ServerReply(events);
        }
        catch (SshAuthenticationException) { throw new ServerOperationError("auth"); }
        catch (Exception ex) when (ex is SshException or OperationCanceledException or System.Net.Sockets.SocketException or IOException)
        { throw new ServerOperationError(mismatch ? "host-key" : ex is SshOperationTimeoutException or OperationCanceledException ? "timeout" : "connection"); }
    }

    public static Task<ServerReply> Perform(ServerAction action, RemoteServer server, ServerCredentials credentials)
        => Perform(action, server.Host, server.SshPort, server.User, server.Fingerprint, credentials);

    private static string[] ReadEvents(Stream output, IProgress<ServerDeploymentStage> progress)
    {
        using var reader = new StreamReader(output, leaveOpen: true);
        var events = new List<string>();
        while (reader.ReadLine() is string line)
        {
            if (!line.StartsWith("LRL:", StringComparison.Ordinal)) continue;
            var value = line[4..].Trim();
            events.Add(value);
            ServerDeploymentStage? stage = value switch
            {
                "downloading" => ServerDeploymentStage.Install,
                "certifying" => ServerDeploymentStage.Configure,
                "starting" => ServerDeploymentStage.Start,
                "verify" => ServerDeploymentStage.Verify,
                _ => null
            };
            if (stage is ServerDeploymentStage reported) progress.Report(reported);
        }
        return events.ToArray();
    }

    public static async Task<ServerReply> Change(ServerAction action, RemoteServer server, ServerCredentials credentials,
        IProgress<ServerDeploymentStage>? progress = null)
    {
        var token = Guid.NewGuid().ToString("N");
        Task<ServerReply> Send(ServerAction op, RemoteServer? values = null)
            => Perform(op, server.Host, server.SshPort, server.User, server.Fingerprint, credentials, values, token, values == null ? null : progress);
        async Task<bool> Rollback()
        {
            try { return (await Send(ServerAction.Rollback)).Has("rolled-back"); }
            catch (ServerOperationError) { return false; }
        }
        try
        {
            var reply = await Send(action, server);
            if (reply.Has("up-to-date")) return reply;
        }
        catch (ServerOperationError ex) when (ex.Code is "timeout" or "connection")
        {
            if (!await Rollback()) throw new ServerOperationError("recovery");
            throw;
        }
        if (!(await ProxyProbe.Check(server.Endpoint)).Success ||
            (server.SocksPort is int socks && !(await ProxyProbe.CheckSocks(server.ProxyHost, socks)).Success))
            throw new ServerOperationError(await Rollback() ? "proxy-failed" : "recovery");
        try { return await Send(ServerAction.Commit); }
        catch (ServerOperationError)
        {
            try { return await Send(ServerAction.Commit); }
            catch (ServerOperationError) { throw new ServerOperationError("recovery"); }
        }
    }
}
