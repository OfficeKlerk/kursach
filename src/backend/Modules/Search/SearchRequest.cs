namespace StuddyBuddy.Api.Modules.Search;

public sealed record StudyMode(string Code, string Title);

public sealed class SearchRequest
{
    public Guid AccountId { get; init; }
    public required string ModeCode { get; set; }
    public required string Subject { get; set; }
    public string? OfferedSubject { get; set; }
    public string? OfferedDescription { get; set; }
    public string? Topic { get; set; }
    public string? Wishes { get; set; }
    public string? SubjectKey { get; set; }
    public string? OfferedSubjectKey { get; set; }
    public required string TaskDescription { get; set; }
}
