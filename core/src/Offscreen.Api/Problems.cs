using Microsoft.AspNetCore.Http;

namespace Offscreen.Api;

internal static class Problems
{
    // Clients translate the code; the detail is for logs and developers.
    public static IResult Create(string code, string detail, int status) =>
        Results.Problem(detail, statusCode: status, extensions: [new("error", code)]);
}
