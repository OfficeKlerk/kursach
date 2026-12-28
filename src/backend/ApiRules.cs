using Microsoft.Extensions.Caching.Memory;
using Microsoft.AspNetCore.WebUtilities;

internal static class Errors
{
    public static IResult Make(HttpContext http, int status, string code,
        Dictionary<string, string[]>? errors = null)
    {
        var extensions = new Dictionary<string, object?>
        {
            ["code"] = code, ["traceId"] = http.TraceIdentifier
        };
        if (errors != null) extensions["errors"] = errors;
        return Results.Problem(statusCode: status, title: ReasonPhrases.GetReasonPhrase(status),
            type: "about:blank", extensions: extensions);
    }

    public static IResult Field(HttpContext http, string field, string message) =>
        Make(http, 400, "invalid_request", new() { [field] = [message] });
}

internal static class Access
{
    public static bool Owns(HttpContext http, Guid owner) =>
        Guid.TryParse(http.User.FindFirst("sub")?.Value, out var subject) && subject == owner;
}

// Development-only demonstration. Durable writes need a unique key in the owning transaction.
internal static class Demo
{
    private static readonly object Gate = new();
    public sealed record Input(string Value);
    private sealed record Entry(string Value, Guid Id);

    public static IResult Create(HttpContext http, Input input, IMemoryCache cache)
    {
        if (!Guid.TryParse(http.Request.Headers["Idempotency-Key"], out var key))
            return Errors.Field(http, "Idempotency-Key", "Expected UUID.");
        if (string.IsNullOrWhiteSpace(input.Value) || input.Value.Length > 256)
            return Errors.Field(http, "value", "Expected 1–256 characters.");
        var scope = (http.User.FindFirst("sub")!.Value, http.Request.Path, key);
        lock (Gate)
        {
            var entry = cache.Get<Entry>(scope);
            if (entry != null && entry.Value != input.Value)
                return Errors.Make(http, 409, "conflict");
            entry ??= cache.Set(scope, new Entry(input.Value, Guid.NewGuid()),
                new MemoryCacheEntryOptions().SetSize(1).SetAbsoluteExpiration(TimeSpan.FromMinutes(15)));
            return Results.Ok(new { entry.Id });
        }
    }
}
