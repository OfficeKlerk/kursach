using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.IdentityModel.Tokens;
using StuddyBuddy.Api.Modules.Accounts;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed partial class ApiTests
{
    private const string Auth = "/api/v1/auth/";
    private const string Email = "learner@example.org";
    private const string Password = "Example password 1";
    private static readonly object Registration = new { email = "  LEARNER@example.org ", password = Password,
        consent = true, consentVersion = "v1" };

    private sealed class Mailbox : IAccessMail
    {
        public List<(string Address, string Code, bool Recovery)> Messages { get; } = [];
        public bool Offline { get; set; }
        public Task SendAsync(string address, string code, bool recovery, CancellationToken ct)
        {
            if (Offline) throw new System.Net.Mail.SmtpException("Temporarily offline");
            Messages.Add((address, code, recovery));
            return Task.CompletedTask;
        }
    }

    private WebApplicationFactory<Program> WithMailbox(Mailbox mailbox) =>
        Server().WithWebHostBuilder(builder => builder.ConfigureServices(s => s.AddSingleton<IAccessMail>(mailbox)));

    // Create a session for an existing test fixture without relying on mail or a known password.
    private async Task Authenticate(HttpClient client, Guid accountId)
    {
        await using var db = Context();
        var account = await db.Accounts.SingleAsync(x => x.Id == accountId);
        account.EmailVerified = true;
        var session = new LoginSession
        {
            Id = Guid.NewGuid(), AccountId = accountId, AccessId = Guid.NewGuid(),
            RefreshHash = Guid.NewGuid().ToString(), ExpiresAt = DateTimeOffset.UtcNow.AddDays(1)
        };
        db.LoginSessions.Add(session);
        await db.SaveChangesAsync();
        var jwt = new JwtSecurityToken("StuddyBuddy", "StuddyBuddy.iOS", [
            new Claim("sub", accountId.ToString()), new Claim("sid", session.Id.ToString()),
            new Claim("jti", session.AccessId.ToString())
        ], expires: DateTime.UtcNow.AddMinutes(15), signingCredentials: new SigningCredentials(
            new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)), SecurityAlgorithms.HmacSha256));
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtSecurityTokenHandler().WriteToken(jwt));
    }

    private static async Task<Session> SessionFrom(HttpResponseMessage response)
    {
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.True(response.Headers.CacheControl?.NoStore);
        var session = (await response.Content.ReadFromJsonAsync<Session>())!;
        Assert.Equal(900, session.ExpiresIn);
        Assert.False(string.IsNullOrEmpty(session.AccessToken));
        Assert.False(string.IsNullOrEmpty(session.RefreshToken));
        return session;
    }

    private static async Task<Session> CreateVerified(HttpClient client, Mailbox mail)
    {
        var sent = await client.PostAsJsonAsync(Auth + "register", Registration);
        Assert.Equal(HttpStatusCode.NoContent, sent.StatusCode);
        var message = Assert.Single(mail.Messages);
        Assert.Equal(Email, message.Address);
        Assert.False(message.Recovery);
        Assert.Matches("^[0-9]{6}$", message.Code);
        return await SessionFrom(await client.PostAsJsonAsync(Auth + "email/verify", new { email = Email, message.Code }));
    }

    [Fact]
    public async Task ConsentAndVerificationAreRequiredAndMailFailureRollsBack()
    {
        var mailbox = new Mailbox { Offline = true };
        await using var server = WithMailbox(mailbox);
        using var client = server.CreateClient();
        var bad = await client.PostAsJsonAsync(Auth + "register",
            new { email = Email, password = Password, consent = false, consentVersion = "v1" });
        var problem = await Problem(bad, 400, "invalid_request");
        Assert.True(problem.GetProperty("errors").TryGetProperty("consent", out _));
        await Problem(await client.PostAsJsonAsync(Auth + "register", Registration), 500, "mail_unavailable");
        await using var db = Context();
        Assert.False(await db.Accounts.AnyAsync());
        mailbox.Offline = false;
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(Auth + "register", Registration)).StatusCode);
        await Problem(await client.PostAsJsonAsync(Auth + "login", Registration), 400, "invalid_credentials");
        await Problem(await client.PostAsJsonAsync(Auth + "login", new { email = "unknown@example.org", password = Password }),
            400, "invalid_credentials");
        var code = Assert.Single(mailbox.Messages).Code;
        var verification = new { email = Email, code };
        await Problem(await client.PostAsJsonAsync(Auth + "password/verify-code", verification), 400, "invalid_code");
        await SessionFrom(await client.PostAsJsonAsync(Auth + "email/verify", verification));
        await Problem(await client.PostAsJsonAsync(Auth + "email/verify", verification), 400, "invalid_code");
        await Problem(await client.PostAsJsonAsync(Auth + "register", Registration), 409, "email_taken");
        var account = await db.Accounts.SingleAsync();
        Assert.True(account.EmailVerified);
        Assert.Equal("v1", account.ConsentVersion);
        Assert.NotNull(account.ConsentedAt);
        Assert.NotEqual(Password, account.PasswordHash);
        Assert.Empty(await db.EmailChallenges.ToListAsync());
    }

    [Fact]
    public async Task ResendIsThrottledAndExpiredOrExhaustedCodesCannotVerify()
    {
        var mailbox = new Mailbox();
        await using var server = WithMailbox(mailbox);
        using var client = server.CreateClient();
        var email = new { email = Email };
        var resend = Auth + "email/resend";
        var verify = Auth + "email/verify";
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(Auth + "register", Registration)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(resend, email)).StatusCode);
        var original = Assert.Single(mailbox.Messages).Code;
        var wrong = original == "000000" ? "000001" : "000000";
        for (var i = 0; i < 5; i++)
            await Problem(await client.PostAsJsonAsync(verify, new { email = Email, code = wrong }), 400, "invalid_code");
        await Problem(await client.PostAsJsonAsync(verify, new { email = Email, code = original }), 400, "invalid_code");
        await using var db = Context();
        await db.EmailChallenges.ExecuteUpdateAsync(b => b.SetProperty(c => c.SentAt, DateTimeOffset.UtcNow.AddMinutes(-2)));
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(resend, email)).StatusCode);
        Assert.Equal(2, mailbox.Messages.Count);
        await db.EmailChallenges.ExecuteUpdateAsync(b => b.SetProperty(c => c.ExpiresAt, DateTimeOffset.UtcNow.AddMinutes(-1)));
        await Problem(await client.PostAsJsonAsync(verify, new { email = Email, code = mailbox.Messages[1].Code }),
            400, "invalid_code");
    }

    [Fact]
    public async Task ConcurrentRefreshHasOneWinnerAndLogoutRevokesOnlyThatSession()
    {
        var mailbox = new Mailbox();
        await using var server = WithMailbox(mailbox);
        using var client = server.CreateClient();
        var first = await CreateVerified(client, mailbox);
        var second = await SessionFrom(await client.PostAsJsonAsync(Auth + "login", Registration));
        var refresh = new { first.RefreshToken };
        var responses = await Task.WhenAll(client.PostAsJsonAsync(Auth + "refresh", refresh),
            client.PostAsJsonAsync(Auth + "refresh", refresh));
        var current = await SessionFrom(Assert.Single(responses, r => r.IsSuccessStatusCode));
        await Problem(Assert.Single(responses, r => !r.IsSuccessStatusCode), 401, "unauthorized");
        Assert.NotEqual(current.RefreshToken, first.RefreshToken);
        Assert.NotEqual(current.AccessToken, first.AccessToken);
        client.DefaultRequestHeaders.Authorization = new("Bearer", first.AccessToken);
        await Problem(await client.PostAsJsonAsync(Auth + "logout", refresh), 401, "unauthorized");
        client.DefaultRequestHeaders.Authorization = new("Bearer", current.AccessToken);
        await Problem(await client.PostAsJsonAsync(Auth + "logout", new { second.RefreshToken }), 401, "unauthorized");
        var active = new { current.RefreshToken };
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(Auth + "logout", active)).StatusCode);
        await Problem(await client.PostAsJsonAsync(Auth + "logout", active), 401, "unauthorized");
        await Problem(await client.PostAsJsonAsync(Auth + "refresh", active), 401, "unauthorized");
        await SessionFrom(await client.PostAsJsonAsync(Auth + "refresh", new { second.RefreshToken }));
    }

    [Fact]
    public async Task PasswordRecoveryIsSingleUseAndBothPasswordFlowsRevokeExistingSessions()
    {
        var mailbox = new Mailbox();
        await using var server = WithMailbox(mailbox);
        using var client = server.CreateClient();
        var first = await CreateVerified(client, mailbox);
        var second = await SessionFrom(await client.PostAsJsonAsync(Auth + "login", Registration));
        var forgot = Auth + "password/forgot";
        Assert.Equal(HttpStatusCode.NoContent,
            (await client.PostAsJsonAsync(forgot, new { email = "missing@example.org" })).StatusCode);
        Assert.Single(mailbox.Messages);
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(forgot, new { email = Email })).StatusCode);
        var message = mailbox.Messages.Last();
        Assert.True(message.Recovery);
        var verification = new { email = Email, message.Code };
        var verified = await client.PostAsJsonAsync(Auth + "password/verify-code", verification);
        Assert.Equal(HttpStatusCode.OK, verified.StatusCode);
        var ticket = (await verified.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("resetToken").GetString();
        await Problem(await client.PostAsJsonAsync(Auth + "password/verify-code", verification), 400, "invalid_code");
        var reset = new { resetToken = ticket, newPassword = "Example password 2" };
        var pair = await Task.WhenAll(client.PostAsJsonAsync(Auth + "password/reset", reset),
            client.PostAsJsonAsync(Auth + "password/reset", reset));
        Assert.Single(pair, r => r.StatusCode == HttpStatusCode.NoContent);
        await Problem(Assert.Single(pair, r => !r.IsSuccessStatusCode), 400, "invalid_reset_token");
        foreach (var old in new[] { first, second })
        {
            client.DefaultRequestHeaders.Authorization = new("Bearer", old.AccessToken);
            await Problem(await client.PostAsJsonAsync(Auth + "logout", new { old.RefreshToken }), 401, "unauthorized");
            await Problem(await client.PostAsJsonAsync(Auth + "refresh", new { old.RefreshToken }), 401, "unauthorized");
        }
        await Problem(await client.PostAsJsonAsync(Auth + "login", Registration), 400, "invalid_credentials");
        var restored = await SessionFrom(await client.PostAsJsonAsync(Auth + "login",
            new { email = Email, password = reset.newPassword }));
        client.DefaultRequestHeaders.Authorization = new("Bearer", restored.AccessToken);
        var change = new { password = reset.newPassword, newPassword = "Example password 3" };
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync(Auth + "password/change", change)).StatusCode);
        await Problem(await client.PostAsJsonAsync(Auth + "password/change", change), 401, "unauthorized");
        await Problem(await client.PostAsJsonAsync(Auth + "refresh", new { restored.RefreshToken }), 401, "unauthorized");
        await SessionFrom(await client.PostAsJsonAsync(Auth + "login", new { email = Email, password = change.newPassword }));
    }
}
