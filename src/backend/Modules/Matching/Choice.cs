namespace StuddyBuddy.Api.Modules.Matching;

public enum ChoiceKind { Interested, Skipped, Hidden, Deferred }

public sealed class Choice
{
    public Guid ActorId { get; init; }
    public Guid TargetId { get; init; }
    public ChoiceKind Kind { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

public sealed class Match
{
    public Guid Id { get; init; }
    public Guid FirstId { get; init; }
    public Guid SecondId { get; init; }
    public DateTimeOffset CreatedAt { get; init; } = DateTimeOffset.UtcNow;
}
