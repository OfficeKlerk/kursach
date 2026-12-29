namespace StuddyBuddy.Api.Modules.Profiles;

public sealed class Profile
{
    public Guid AccountId { get; init; }
    public required string DisplayName { get; set; }
    public int? Age { get; set; }
    public DateOnly? BirthDate { get; set; }
    public string? Gender { get; set; }
    public string[] Traits { get; set; } = [];
    public Guid? CertificateId { get; set; }
    public string? Level { get; set; }
    public string? JobTitle { get; set; }
    public string? Employer { get; set; }
    public string? About { get; set; }
    public string? Availability { get; set; }
    public string? Format { get; set; }
    public string? Campus { get; set; }
    public required string Education { get; set; }
    public string? Direction { get; set; }
    public int? Course { get; set; }
    public string[] Skills { get; set; } = [];
    public string[] Interests { get; set; } = [];
    public List<ProfileAchievement> Achievements { get; } = [];
    public string? PhotoKey { get; set; }
    public string? Telegram { get; set; }
}

public sealed class ProfileAchievement
{
    public Guid Id { get; init; }
    public Guid AccountId { get; init; }
    public int Position { get; set; }
    public required string Title { get; set; }
    public string? Description { get; set; }
}

public sealed class Upload
{
    public Guid Id { get; init; }
    public Guid AccountId { get; init; }
    public Guid IdempotencyKey { get; init; }
    public required string ContentType { get; init; }
    public required string Digest { get; init; }
    public long Size { get; init; }
}
