namespace StuddyBuddy.Api.Modules.Profiles;

public sealed class Profile
{
    public Guid AccountId { get; init; }
    public required string DisplayName { get; set; }
    public required string Education { get; set; }
    public string[] Skills { get; set; } = [];
    public string[] Interests { get; set; } = [];
    public string[] Achievements { get; set; } = [];
    public string? PhotoKey { get; set; }
}
