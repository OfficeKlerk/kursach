namespace StuddyBuddy.Api.Modules.Search;

public sealed record StudyMode(string Code, string Title);

public sealed class SearchRequest
{
    public Guid AccountId { get; init; }
    public required string ModeCode { get; set; }
    public required string Subject { get; set; }
    public required string TaskDescription { get; set; }
}
