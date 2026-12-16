namespace StuddyBuddy.Api.Modules.Accounts;

public sealed class Account
{
    public Guid Id { get; init; }
    public required string Email { get; set; }
    public string? PasswordHash { get; set; }
    public DateTimeOffset CreatedAt { get; init; } = DateTimeOffset.UtcNow;
}
