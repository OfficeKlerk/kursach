using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using StuddyBuddy.Api.Data;

namespace StuddyBuddy.Api.Modules.Accounts;

internal static class AccountAccess
{
    internal sealed record Register(string Email, string Password, bool Consent, string ConsentVersion);
    internal sealed record Login(string Email, string Password);
    internal sealed record Mail(string Email);
    internal sealed record Confirmation(string Email, string Code);
    internal sealed record Refresh(string RefreshToken);
    internal sealed record Reset(string ResetToken, string NewPassword);
    internal sealed record Change(string Password, string NewPassword);

    internal static void AddAccountAccess(this IServiceCollection services)
    {
        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<IAccessMail, SmtpAccessMail>();
        services.AddSingleton<IPasswordHasher<Account>, PasswordHasher<Account>>();
        services.AddSingleton<TimingGuard>();
        services.AddScoped<SessionTokens>();
        services.AddScoped<AccessService>();
    }

    internal static void MapAccountAccess(this WebApplication app)
    {
        var auth = app.MapGroup("/api/v1/auth").AddEndpointFilter(async (context, next) =>
        {
            var http = context.HttpContext;
            http.Response.Headers.CacheControl = "no-store";
            var db = http.RequestServices.GetRequiredService<AppDbContext>();
            await using var tx = await db.Database.BeginTransactionAsync(http.RequestAborted);
            try
            {
                var response = await next(context);
                // Invalid codes and passwords are counted, too. Never retain a failed mail challenge.
                await db.SaveChangesAsync(http.RequestAborted);
                await tx.CommitAsync(http.RequestAborted);
                return response;
            }
            catch (DbUpdateException ex) when (ex.InnerException is PostgresException
                { SqlState: PostgresErrorCodes.UniqueViolation, ConstraintName: "IX_Accounts_NormalizedEmail" })
            {
                return Errors.Make(http, 409, "email_taken");
            }
            catch (MailDeliveryException)
            {
                // For anonymous resend/forgot, an outage must not reveal that an account exists.
                return http.Request.Path == "/api/v1/auth/register"
                    ? Errors.Make(http, 500, "mail_unavailable") : Results.NoContent();
            }
        });
        auth.MapPost("/register", (Register body, AccessService service, HttpContext http) =>
            service.RegisterAsync(body, http)).WithName("register");
        auth.MapPost("/login", (Login body, AccessService service, HttpContext http) =>
            service.LoginAsync(body, http)).WithName("login");
        auth.MapPost("/email/verify", (Confirmation body, AccessService service, HttpContext http) =>
            service.VerifyAsync(body, false, http)).WithName("verifyEmail");
        auth.MapPost("/email/resend", (Mail body, AccessService service, HttpContext http) =>
            service.SendAsync(body, false, http)).WithName("resendEmail");
        auth.MapPost("/password/forgot", (Mail body, AccessService service, HttpContext http) =>
            service.SendAsync(body, true, http)).WithName("forgotPassword");
        auth.MapPost("/password/verify-code", (Confirmation body, AccessService service, HttpContext http) =>
            service.VerifyAsync(body, true, http)).WithName("verifyCode");
        auth.MapPost("/password/reset", (Reset body, AccessService service, HttpContext http) =>
            service.ResetAsync(body, http)).WithName("resetPassword");
        auth.MapPost("/password/change", (Change body, AccessService service, HttpContext http) =>
            service.ChangeAsync(body, http)).WithName("changePassword").RequireAuthorization("member");

        auth.MapPost("/refresh", async Task<IResult> (Refresh body, SessionTokens tokens, HttpContext http) =>
        {
            if (string.IsNullOrWhiteSpace(body.RefreshToken))
                return Errors.Field(http, "refreshToken", "Требуется токен обновления.");
            var session = await tokens.RotateAsync(body.RefreshToken, http.RequestAborted);
            return session == null ? Errors.Make(http, 401, "unauthorized") : Results.Ok(session);
        }).WithName("rotateSession");
        auth.MapPost("/logout", async Task<IResult> (Refresh body, SessionTokens tokens, HttpContext http) =>
        {
            if (string.IsNullOrWhiteSpace(body.RefreshToken))
                return Errors.Field(http, "refreshToken", "Требуется токен обновления.");
            return await tokens.EndAsync(http.User, body.RefreshToken, http.RequestAborted) == 1
                ? Results.NoContent() : Errors.Make(http, 401, "unauthorized");
        }).WithName("logout").RequireAuthorization("member");
    }
}
