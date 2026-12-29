using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using StuddyBuddy.Api.Data;

namespace StuddyBuddy.Api.Modules.Accounts;

public sealed class LoginSession
{
    public Guid Id { get; init; }
    public Guid AccountId { get; init; }
    public Guid AccessId { get; set; }
    public required string RefreshHash { get; set; }
    public DateTimeOffset ExpiresAt { get; init; }
}

public sealed record Session(string AccessToken, string RefreshToken, int ExpiresIn, DateTimeOffset ExpiresAt);

internal sealed class SessionTokens(AppDbContext db, IConfiguration configuration, TimeProvider clock)
{
    private const int Lifetime = 900;

    internal static string RandomToken() => WebEncoders.Base64UrlEncode(RandomNumberGenerator.GetBytes(32));
    internal static string Hash(string token) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    internal static async Task ValidateAsync(TokenValidatedContext context)
    {
        var user = context.Principal!;
        var services = context.HttpContext.RequestServices;
        var now = services.GetRequiredService<TimeProvider>().GetUtcNow();
        if (!Guid.TryParse(user.FindFirstValue("sub"), out var accountId)
            || !Guid.TryParse(user.FindFirstValue("sid"), out var sessionId)
            || !Guid.TryParse(user.FindFirstValue("jti"), out var accessId)
            || !await services.GetRequiredService<AppDbContext>().LoginSessions.AnyAsync(
                s => s.Id == sessionId && s.AccountId == accountId && s.AccessId == accessId && s.ExpiresAt > now,
                context.HttpContext.RequestAborted))
            context.Fail("Session expired or revoked.");
    }

    internal async Task<Session> StartAsync(Guid accountId, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        await db.LoginSessions.Where(s => s.AccountId == accountId && s.ExpiresAt <= now).ExecuteDeleteAsync(ct);
        var session = new LoginSession
        {
            Id = Guid.NewGuid(), AccountId = accountId, RefreshHash = "", ExpiresAt = now.AddDays(30)
        };
        db.LoginSessions.Add(session);
        return await IssueAsync(session, ct);
    }

    internal async Task<Session?> RotateAsync(string refresh, CancellationToken ct)
    {
        // The enclosing transaction lets exactly one concurrent request consume the old token.
        var session = await db.LoginSessions.FromSqlInterpolated(
            $"""SELECT * FROM "LoginSessions" WHERE "RefreshHash" = {Hash(refresh)} FOR UPDATE""")
            .SingleOrDefaultAsync(ct);
        return session == null || session.ExpiresAt <= clock.GetUtcNow() ? null : await IssueAsync(session, ct);
    }

    internal Task<int> EndAsync(ClaimsPrincipal user, string refresh, CancellationToken ct)
    {
        var id = Guid.Parse(user.FindFirstValue("sid")!);
        var digest = Hash(refresh);
        return db.LoginSessions.Where(s => s.Id == id && s.RefreshHash == digest).ExecuteDeleteAsync(ct);
    }

    private async Task<Session> IssueAsync(LoginSession session, CancellationToken ct)
    {
        var refresh = RandomToken();
        session.RefreshHash = Hash(refresh);
        session.AccessId = Guid.NewGuid();
        await db.SaveChangesAsync(ct);
        var now = clock.GetUtcNow();
        var expires = DateTimeOffset.FromUnixTimeSeconds(now.ToUnixTimeSeconds() + Lifetime);
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(configuration["Jwt:Key"]!));
        var jwt = new JwtSecurityToken("StuddyBuddy", "StuddyBuddy.iOS", [
            new Claim("sub", session.AccountId.ToString()), new Claim("sid", session.Id.ToString()),
            new Claim("jti", session.AccessId.ToString())
        ], now.UtcDateTime, expires.UtcDateTime, new SigningCredentials(key, SecurityAlgorithms.HmacSha256));
        return new Session(new JwtSecurityTokenHandler().WriteToken(jwt), refresh, Lifetime, expires);
    }
}
