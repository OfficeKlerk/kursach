using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using StuddyBuddy.Api.Modules.Accounts;
using StuddyBuddy.Api.Modules.Search;
using StuddyBuddy.Api.Modules.Profiles;
using StuddyBuddy.Api.Modules.Chats;
using StuddyBuddy.Api.Modules.Matching;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using Microsoft.AspNetCore.WebUtilities;
using Serilog;
using System.Text;
using System.Threading.RateLimiting;

var builder = WebApplication.CreateBuilder(args);
var connection = builder.Configuration.GetConnectionString("StuddyBuddy")
    ?? throw new InvalidOperationException("Set ConnectionStrings__StuddyBuddy.");
builder.Services.AddDbContext<AppDbContext>(options => options.UseNpgsql(connection));
builder.Services.AddScoped<ChatService>();
builder.Services.AddScoped<MatchingService>();
builder.Services.AddSerilog(log => log.MinimumLevel.Warning()
    .MinimumLevel.Override("Audit", Serilog.Events.LogEventLevel.Information)
    // Keep diagnostics, but never dump exception messages, query parameters or bearer tokens.
    .Filter.ByIncludingOnly(e => e.Properties.TryGetValue("SourceContext", out var source)
        && source.ToString() is "\"Audit\"" or "\"Microsoft.Extensions.Hosting.Internal.Host\"")
    .WriteTo.Console(outputTemplate: "{Timestamp:o} {Level:u3} {Message:lj}{NewLine}"));

var secret = builder.Configuration["Jwt:Key"];
if (!args.Contains("--migrate") && (secret == null || Encoding.UTF8.GetByteCount(secret) < 32))
    throw new InvalidOperationException("Set Jwt__Key (at least 32 random bytes).");
builder.Services.AddAccountAccess();
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(options =>
{
    options.MapInboundClaims = false;
    options.Events = new JwtBearerEvents { OnTokenValidated = SessionTokens.ValidateAsync };
    options.IncludeErrorDetails = false;
    options.TokenValidationParameters = new()
    {
        ValidIssuer = "StuddyBuddy", ValidAudience = "StuddyBuddy.iOS",
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(secret!)),
        ValidAlgorithms = [SecurityAlgorithms.HmacSha256], ClockSkew = TimeSpan.Zero
    };
});
builder.Services.AddAuthorizationBuilder()
    .AddPolicy("member", policy => policy.RequireAuthenticatedUser().RequireClaim("sub"))
    .AddPolicy("moderator", policy => policy.RequireAuthenticatedUser().RequireClaim("role", "moderator"));
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = 429;
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(ctx =>
        RateLimitPartition.GetFixedWindowLimiter(ctx.User.FindFirst("sub") is { } subject
            ? $"user:{subject.Value}" : $"ip:{ctx.Connection.RemoteIpAddress}",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = 120, Window = TimeSpan.FromMinutes(1) }));
});
builder.Services.AddMemoryCache(options => options.SizeLimit = 4096);
builder.Services.Configure<Microsoft.AspNetCore.Routing.RouteHandlerOptions>(o => o.ThrowOnBadRequest = false);
var app = builder.Build();
if (args.Contains("--migrate"))
{
    using var scope = app.Services.CreateScope();
    await scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.MigrateAsync();
    return;
}

var audit = app.Services.GetRequiredService<ILoggerFactory>().CreateLogger("Audit");
app.Use(async (http, next) =>
{
    http.Response.Headers["X-Trace-Id"] = http.TraceIdentifier;
    try { await next(); }
    catch (OperationCanceledException) when (http.RequestAborted.IsCancellationRequested) { throw; }
    catch (Exception ex) when (!http.Response.HasStarted)
    {
        audit.LogError("Failure {Kind} trace={TraceId} stack={Stack}",
            ex.GetType().Name, http.TraceIdentifier, ex.StackTrace);
        http.Response.Clear();
        http.Response.Headers["X-Trace-Id"] = http.TraceIdentifier;
        await Errors.Make(http, 500, "internal_error").ExecuteAsync(http);
    }
    finally
    {
        audit.LogInformation("{Method} {Route} {Status} trace={TraceId}", http.Request.Method,
            (http.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText, http.Response.StatusCode, http.TraceIdentifier);
    }
});
app.UseStatusCodePages(ctx =>
{
    var status = ctx.HttpContext.Response.StatusCode;
    return Errors.Make(ctx.HttpContext, status, status switch
    {
        401 => "unauthorized", 403 => "forbidden", 404 => "not_found",
        429 => "rate_limited", _ => "invalid_request"
    }).ExecuteAsync(ctx.HttpContext);
});
app.UseAuthentication();
app.UseRateLimiter();
app.UseAuthorization();

app.MapAccountAccess();

app.MapGet("/health/live", () => new Health("ok")).WithName("liveness").DisableRateLimiting();
app.MapGet("/health/ready", Ready).WithName("readiness").DisableRateLimiting();
app.MapGet("/health", Ready).WithName("readyLegacy").DisableRateLimiting();

static async Task<IResult> Ready(HttpContext http, AppDbContext db, IConfiguration config, CancellationToken ct)
{
    using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
    timeout.CancelAfter(TimeSpan.FromSeconds(3));
    try
    {
        if (!await db.StudyModes.AnyAsync(timeout.Token))
            return Errors.Make(http, 503, "database_not_ready");
    }
    catch (Exception ex) when (ex is System.Data.Common.DbException or TimeoutException or OperationCanceledException
        || ex is InvalidOperationException { InnerException: System.Data.Common.DbException })
    {
        return Errors.Make(http, 503, "database_unavailable");
    }
    var root = config["Storage:Root"] ?? "storage";
    if (string.IsNullOrWhiteSpace(root)) return Errors.Make(http, 503, "storage_unavailable");
    try
    {
        var path = Path.Combine(root, Path.GetRandomFileName());
        await using var file = new FileStream(path, FileMode.CreateNew, FileAccess.ReadWrite,
            FileShare.None, 4096, FileOptions.Asynchronous | FileOptions.DeleteOnClose);
        await file.WriteAsync(new byte[] { 1 }, timeout.Token);
        file.Position = 0;
        var probe = new byte[1];
        if (await file.ReadAsync(probe, timeout.Token) == 1 && probe[0] == 1)
            return Results.Ok(new Health("ok"));
    }
    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or OperationCanceledException)
    {
        return Errors.Make(http, 503, "storage_unavailable");
    }
    return Errors.Make(http, 503, "storage_unavailable");
}

var api = app.MapGroup("/api/v1");
api.MapGet("/study-modes", async Task<IResult> (HttpContext http, AppDbContext db, CancellationToken ct) =>
{
    var query = http.Request.Query;
    if (query["limit"].Count > 1 || !int.TryParse(query["limit"].FirstOrDefault() ?? "20", out var limit)
        || limit is < 1 or > 100)
        return Errors.Field(http, "limit", "Expected 1–100.");
    var modes = db.StudyModes.AsNoTracking();
    if (query.TryGetValue("cursor", out var cursor))
    {
        string after;
        try
        {
            if (cursor.Count != 1 || cursor[0] is not { Length: > 0 and <= 256 } encoded)
                throw new FormatException();
            var bytes = WebEncoders.Base64UrlDecode(encoded);
            after = new UTF8Encoding(false, true).GetString(bytes);
            if (after.Contains('\0') || WebEncoders.Base64UrlEncode(bytes) != encoded)
                throw new FormatException();
        }
        catch (Exception ex) when (ex is FormatException or DecoderFallbackException)
        {
            return Errors.Field(http, "cursor", "Malformed cursor.");
        }
        // The last item may have been deleted between page requests.
        modes = modes.Where(x => string.Compare(x.Code, after) > 0);
    }
    var items = await modes.OrderBy(x => x.Code).Take(limit + 1).ToListAsync(ct);
    var nextCursor = items.Count > limit
        ? WebEncoders.Base64UrlEncode(Encoding.UTF8.GetBytes(items[limit - 1].Code)) : null;
    return Results.Ok(new { items = items.Take(limit), nextCursor });
}).WithName("listModes");

api.MapBuddyEndpoints();

if (app.Environment.IsDevelopment())
{
    await app.MapDocumentation();
    api.MapGet("/demo/{owner:guid}", (HttpContext http, Guid owner) =>
        Access.Owns(http, owner) ? Results.Ok(new { owner }) : Errors.Make(http, 404, "not_found"))
        .RequireAuthorization("member");
    api.MapPost("/demo", Demo.Create).RequireAuthorization("member");
}

app.Run();

public sealed record Health(string Status);
public partial class Program;
