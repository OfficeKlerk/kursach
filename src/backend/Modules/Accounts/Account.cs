namespace StuddyBuddy.Api.Modules.Accounts;

public sealed class Account
{
    public Guid Id { get; init; }
    public required string Email { get; set; }
    public string? PasswordHash { get; set; }
    public bool EmailVerified { get; set; }
    public string? ConsentVersion { get; set; }
    public DateTimeOffset? ConsentedAt { get; set; }
    public int FailedLogins { get; set; }
    public DateTimeOffset? BlockedUntil { get; set; }
    public DateTimeOffset CreatedAt { get; init; } = DateTimeOffset.UtcNow;
}
