using System.Net;
using System.Net.Security;
using System.Net.Sockets;

namespace LocalRouteLauncher;
public sealed record ProbeResult(bool Success, string Detail);
public sealed record RemoteHealth(bool Port, bool Tls, bool Forwarding)
{
    public static RemoteHealth Verified { get; } = new(true, true, true);
    public static RemoteHealth Unavailable { get; } = new(false, false, false);
}
public static class ProxyProbe
{
    public static Task<ProbeResult> Check(ProxyEndpoint endpoint, CancellationToken cancellation = default, string application = "chatgpt")
        => CheckUrl(endpoint.Url, cancellation, application);

    public static Task<ProbeResult> CheckSocks(string host, int port)
        => CheckUrl("socks5://" + new ProxyEndpoint(host, port.ToString(System.Globalization.CultureInfo.InvariantCulture)).Authority, CancellationToken.None, "chatgpt");

    public static async Task<RemoteHealth> CheckRemote(ProxyEndpoint endpoint)
    {
        bool reachable = false;
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(8));
        try
        {
            using var tcp = new TcpClient();
            await tcp.ConnectAsync(endpoint.Host, endpoint.Port, timeout.Token);
            reachable = true;
            using var tls = new SslStream(tcp.GetStream());
            await tls.AuthenticateAsClientAsync(new SslClientAuthenticationOptions { TargetHost = endpoint.Host }, timeout.Token);
        }
        catch (Exception ex) when (ex is System.Security.Authentication.AuthenticationException or IOException or SocketException or OperationCanceledException)
        {
            return new(reachable, false, false);
        }
        return new(true, true, (await Check(endpoint)).Success);
    }

    private static async Task<ProbeResult> CheckUrl(string proxy, CancellationToken cancellation, string application)
    {
        using var handler = new HttpClientHandler
        {
            Proxy = new WebProxy(proxy) { BypassProxyOnLocal = false },
            UseProxy = true, AllowAutoRedirect = false, UseCookies = false
        };
        using var client = new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(12) };
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Head, TargetApp.Get(application).ProbeUrl);
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellation);
            return new(true, $"HTTP {(int)response.StatusCode}");
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException)
        { return new(false, ex is TaskCanceledException ? "Timeout" : "ConnectionFailed"); }
    }
}
