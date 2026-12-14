using System.Diagnostics;
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Network;

// What the network permission gives one extension. Calls to an extension are serialized, so the
// budget of the current call needs no lock.
internal sealed class HttpGateway(HttpClient client, HostRules hosts, ExtensionLimits limits)
{
    private const int MaxRedirects = 5;

    private long _callStarted;
    private int _requests;

    public void BeginCall()
    {
        _callStarted = Stopwatch.GetTimestamp();
        _requests = 0;
    }

    public string Get(string request)
    {
        HttpGetResponse response;
        try
        {
            response = Send(JsonSerializer.Deserialize(request, GatewayJsonContext.Default.HttpGetRequest)!.Url);
        }
        catch (OperationCanceledException)
        {
            response = new HttpGetResponse(Error: "The request timed out.");
        }
        catch (Exception exception)
        {
            // Thrown into native code, an exception would end the process.
            response = new HttpGetResponse(Error: exception.Message);
        }

        return JsonSerializer.Serialize(response, GatewayJsonContext.Default.HttpGetResponse);
    }

    private HttpGetResponse Send(string url)
    {
        if (++_requests > limits.RequestsPerCall)
        {
            return new HttpGetResponse(Error: $"More than {limits.RequestsPerCall} requests in one call.");
        }

        // The request ends before the call does, so the extension gets an error rather than being stopped.
        var remaining = limits.CallTimeout * 0.9 - Stopwatch.GetElapsedTime(_callStarted);
        if (remaining <= TimeSpan.Zero)
        {
            return new HttpGetResponse(Error: "The request timed out.");
        }

        using var deadline = new CancellationTokenSource(
            remaining < limits.RequestTimeout ? remaining : limits.RequestTimeout);
        return SendAsync(new Uri(url, UriKind.Absolute), deadline.Token).GetAwaiter().GetResult();
    }

    private async Task<HttpGetResponse> SendAsync(Uri url, CancellationToken cancellationToken)
    {
        for (var redirects = 0; redirects <= MaxRedirects; redirects++)
        {
            if (!hosts.Allows(url))
            {
                return new HttpGetResponse(Error: $"{url.GetLeftPart(UriPartial.Authority)} is not an allowed host.");
            }

            using var message = new HttpRequestMessage(HttpMethod.Get, url);
            using var response = await client.SendAsync(
                message, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
            if (response is
                {
                    StatusCode: HttpStatusCode.Moved or HttpStatusCode.Found or HttpStatusCode.SeeOther
                        or HttpStatusCode.TemporaryRedirect or HttpStatusCode.PermanentRedirect,
                    Headers.Location: { } location,
                })
            {
                url = new Uri(url, location);
                continue;
            }

            var body = await ReadAsync(response.Content, cancellationToken);
            return body is null
                ? new HttpGetResponse(Error: $"The response is larger than {limits.ResponseBytes} bytes.")
                : new HttpGetResponse((int)response.StatusCode, body);
        }

        return new HttpGetResponse(Error: "Too many redirects.");
    }

    private async Task<string?> ReadAsync(HttpContent content, CancellationToken cancellationToken)
    {
        await using var source = await content.ReadAsStreamAsync(cancellationToken);
        using var body = new MemoryStream();
        var buffer = new byte[81920];
        int read;
        while ((read = await source.ReadAsync(buffer, cancellationToken)) > 0)
        {
            if (body.Length + read > limits.ResponseBytes)
            {
                return null;
            }

            body.Write(buffer, 0, read);
        }

        return Encoding.UTF8.GetString(body.GetBuffer(), 0, (int)body.Length);
    }
}

internal sealed record HttpGetRequest(string Url);

internal sealed record HttpGetResponse(int Status = 0, string? Body = null, string? Error = null);

[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
    RespectRequiredConstructorParameters = true,
    RespectNullableAnnotations = true)]
[JsonSerializable(typeof(HttpGetRequest))]
[JsonSerializable(typeof(HttpGetResponse))]
internal sealed partial class GatewayJsonContext : JsonSerializerContext;
