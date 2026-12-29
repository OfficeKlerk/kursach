using System.Net.Mail;
using System.Security.Claims;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using static StuddyBuddy.Api.Modules.Accounts.AccountAccess;

namespace StuddyBuddy.Api.Modules.Accounts;

// Also spend a password verification on unknown/unconfirmed addresses.
internal sealed class TimingGuard(IPasswordHasher<Account> hasher)
{
    internal string Hash { get; } = hasher.HashPassword(new Account { Email = "" }, SessionTokens.RandomToken());
}

internal sealed class MailDeliveryException : Exception;

internal sealed class AccessService(AppDbContext db, IPasswordHasher<Account> hasher, TimingGuard guard,
    SessionTokens sessions, IAccessMail mail, TimeProvider clock, IConfiguration configuration, ILoggerFactory logger)
{
    private string Key => configuration["Jwt:Key"]!;
    private DateTimeOffset Now => clock.GetUtcNow();
    private const string PasswordHint = "Введите от 8 до 128 символов.";

    private static bool ValidPassword(string? value) =>
        value is { Length: >= 8 and <= 128 } && !string.IsNullOrWhiteSpace(value);

    private static string? Normalize(string? email)
    {
        var address = email?.Trim().ToLowerInvariant();
        return address is { Length: > 0 and <= 254 } && MailAddress.TryCreate(address, out var mail)
            && mail.Address == address && mail.Host.Contains('.') && !mail.Host.EndsWith('.')
            && !address.Any(char.IsWhiteSpace) && !address.Any(char.IsControl) ? address : null;
    }

    private static IResult BadMail(HttpContext http) => Errors.Field(http, "email", "Проверьте адрес почты.");

    // All operations on codes/passwords lock the same account before reading a challenge.
    private Task<Account?> ByMailAsync(string address, CancellationToken ct) =>
        db.Accounts.FromSqlInterpolated(
            $"""SELECT * FROM "Accounts" WHERE "NormalizedEmail" = {address} FOR UPDATE""").SingleOrDefaultAsync(ct);

    private Task<Account?> ByIdAsync(Guid id, CancellationToken ct) =>
        db.Accounts.FromSqlInterpolated(
            $"""SELECT * FROM "Accounts" WHERE "Id" = {id} FOR UPDATE""").SingleOrDefaultAsync(ct);

    public async Task<IResult> RegisterAsync(Register input, HttpContext http)
    {
        var ct = http.RequestAborted;
        var address = Normalize(input.Email);
        if (address == null) return BadMail(http);
        if (!ValidPassword(input.Password)) return Errors.Field(http, "password", PasswordHint);
        if (!input.Consent || input.ConsentVersion != "v1")
            return Errors.Field(http, "consent", "Подтвердите согласие с текущими условиями.");

        var account = await ByMailAsync(address, ct);
        if (account?.EmailVerified == true) return Errors.Make(http, 409, "email_taken");
        if (account == null)
        {
            account = new Account { Id = Guid.NewGuid(), Email = address };
            db.Accounts.Add(account);
        }

        var challenge = await db.EmailChallenges.FindAsync([account.Id], ct);
        if (challenge?.SentAt > Now.AddMinutes(-1)) return Errors.Make(http, 429, "rate_limited");
        account.PasswordHash = hasher.HashPassword(account, input.Password);
        account.ConsentedAt = Now;
        account.ConsentVersion = input.ConsentVersion;
        await DeliverAsync(account, challenge, false, ct);
        return Results.NoContent();
    }

    public async Task<IResult> LoginAsync(Login input, HttpContext http)
    {
        var ct = http.RequestAborted;
        var address = Normalize(input.Email);
        if (address == null) return BadMail(http);
        if (!ValidPassword(input.Password)) return Errors.Field(http, "password", PasswordHint);
        var account = await ByMailAsync(address, ct);
        if (account?.EmailVerified != true || account.PasswordHash == null)
        {
            hasher.VerifyHashedPassword(new Account { Email = address }, guard.Hash, input.Password);
            return Errors.Make(http, 400, "invalid_credentials");
        }
        if (!CheckPassword(account, input.Password)) return Errors.Make(http, 400, "invalid_credentials");
        return Results.Ok(await sessions.StartAsync(account.Id, ct));
    }

    private bool CheckPassword(Account account, string password)
    {
        if (account.BlockedUntil > Now || account.PasswordHash == null) return false;
        var result = hasher.VerifyHashedPassword(account, account.PasswordHash, password);
        if (result == PasswordVerificationResult.Failed)
        {
            if (++account.FailedLogins >= 5)
            {
                account.BlockedUntil = Now.AddMinutes(5);
                account.FailedLogins = 0;
            }
            return false;
        }
        account.BlockedUntil = null;
        account.FailedLogins = 0;
        if (result == PasswordVerificationResult.SuccessRehashNeeded)
            account.PasswordHash = hasher.HashPassword(account, password);
        return true;
    }

    public async Task<IResult> SendAsync(Mail input, bool recovery, HttpContext http)
    {
        var ct = http.RequestAborted;
        var address = Normalize(input.Email);
        if (address == null) return BadMail(http);
        var account = await ByMailAsync(address, ct);
        if (account?.EmailVerified != recovery || account.PasswordHash == null) return Results.NoContent();
        var challenge = await db.EmailChallenges.FindAsync([account.Id], ct);
        if (challenge == null || challenge.SentAt <= Now.AddMinutes(-1))
            await DeliverAsync(account, challenge, recovery, ct);
        return Results.NoContent();
    }

    private async Task DeliverAsync(Account account, EmailChallenge? challenge, bool recovery, CancellationToken ct)
    {
        if (challenge == null)
        {
            challenge = new EmailChallenge { AccountId = account.Id };
            db.EmailChallenges.Add(challenge);
        }
        var code = challenge.Issue(recovery, Now, Key);
        await db.SaveChangesAsync(ct);
        try { await mail.SendAsync(account.Email, code, recovery, ct); }
        catch (Exception ex) when (!ct.IsCancellationRequested && ex is SmtpException or IOException
            or InvalidOperationException or FormatException or ArgumentException or OperationCanceledException)
        {
            logger.CreateLogger("Audit").LogWarning("SMTP delivery failed: {Kind}", ex.GetType().Name);
            throw new MailDeliveryException();
        }
    }

    public async Task<IResult> VerifyAsync(Confirmation input, bool recovery, HttpContext http)
    {
        var ct = http.RequestAborted;
        var address = Normalize(input.Email);
        if (address == null) return BadMail(http);
        if (input.Code is not { Length: 6 } || !input.Code.All(char.IsAsciiDigit))
            return Errors.Field(http, "code", "Введите шесть цифр из письма.");
        var account = await ByMailAsync(address, ct);
        if (account?.EmailVerified != recovery) return Errors.Make(http, 400, "invalid_code");
        var challenge = await db.EmailChallenges.FindAsync([account.Id], ct);
        if (challenge == null || !challenge.Consume(input.Code, recovery, Now, Key))
            return Errors.Make(http, 400, "invalid_code");

        if (recovery)
        {
            var ticket = SessionTokens.RandomToken();
            challenge.TicketHash = SessionTokens.Hash(ticket);
            challenge.ExpiresAt = Now.AddMinutes(10);
            return Results.Ok(new { resetToken = ticket });
        }
        account.EmailVerified = true;
        db.EmailChallenges.Remove(challenge);
        return Results.Ok(await sessions.StartAsync(account.Id, ct));
    }

    public async Task<IResult> ResetAsync(Reset input, HttpContext http)
    {
        var ct = http.RequestAborted;
        if (!ValidPassword(input.NewPassword)) return Errors.Field(http, "newPassword", PasswordHint);
        if (string.IsNullOrEmpty(input.ResetToken)) return Errors.Make(http, 400, "invalid_reset_token");
        var digest = SessionTokens.Hash(input.ResetToken);
        var id = await db.EmailChallenges.Where(c => c.TicketHash == digest)
            .Select(c => (Guid?)c.AccountId).SingleOrDefaultAsync(ct);
        if (id == null) return Errors.Make(http, 400, "invalid_reset_token");
        var account = await ByIdAsync(id.Value, ct);
        // Re-read after the lock: a concurrent request may have already consumed the ticket.
        if (account?.EmailVerified != true || !await db.EmailChallenges.AnyAsync(
            c => c.AccountId == account.Id && c.Recovery && c.TicketHash == digest && c.ExpiresAt > Now, ct))
            return Errors.Make(http, 400, "invalid_reset_token");

        await ReplacePasswordAsync(account, input.NewPassword, ct);
        return Results.NoContent();
    }

    public async Task<IResult> ChangeAsync(Change input, HttpContext http)
    {
        var ct = http.RequestAborted;
        if (!ValidPassword(input.Password)) return Errors.Field(http, "password", PasswordHint);
        if (!ValidPassword(input.NewPassword)) return Errors.Field(http, "newPassword", PasswordHint);
        var account = await ByIdAsync(Guid.Parse(http.User.FindFirstValue("sub")!), ct);
        if (account == null) return Errors.Make(http, 404, "not_found");
        if (!CheckPassword(account, input.Password)) return Errors.Make(http, 400, "invalid_credentials");
        await ReplacePasswordAsync(account, input.NewPassword, ct);
        return Results.NoContent();
    }

    private async Task ReplacePasswordAsync(Account account, string password, CancellationToken ct)
    {
        account.PasswordHash = hasher.HashPassword(account, password);
        account.FailedLogins = 0;
        account.BlockedUntil = null;
        await db.EmailChallenges.Where(c => c.AccountId == account.Id).ExecuteDeleteAsync(ct);
        await db.LoginSessions.Where(s => s.AccountId == account.Id).ExecuteDeleteAsync(ct);
    }
}
