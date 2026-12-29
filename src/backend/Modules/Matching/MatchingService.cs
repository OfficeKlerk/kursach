using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using StuddyBuddy.Api.Modules.Chats;

namespace StuddyBuddy.Api.Modules.Matching;

public sealed record MatchResult(Guid MatchId, Guid ChatId);

public sealed class MatchingService(AppDbContext db, ChatService chats)
{
    public async Task<MatchResult?> ChooseAsync(Guid actor, Guid target, ChoiceKind kind,
        CancellationToken ct = default)
    {
        if (actor == target) throw new ArgumentException("Нельзя выбрать себя.", nameof(target));
        if (!Enum.IsDefined(kind)) throw new ArgumentOutOfRangeException(nameof(kind));

        var (first, second) = actor.CompareTo(target) < 0 ? (actor, target) : (target, actor);
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        // Both directions use the same lock, even before either choice exists.
        var key = $"{first:N}:{second:N}";
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT pg_advisory_xact_lock(hashtextextended({key}, 0))", ct);

        var existing = await (
            from match in db.Matches
            join chat in db.Chats on match.Id equals chat.MatchId
            where match.FirstId == first && match.SecondId == second
            select new MatchResult(match.Id, chat.Id)).SingleOrDefaultAsync(ct);
        if (existing != null) return existing;

        var choice = await db.Choices.FindAsync([actor, target], ct);
        if (choice is null)
        {
            choice = new Choice { ActorId = actor, TargetId = target };
            db.Choices.Add(choice);
        }
        choice.Kind = kind;
        choice.UpdatedAt = DateTimeOffset.UtcNow;

        MatchResult? result = null;
        if (kind == ChoiceKind.Interested && await db.Choices.AnyAsync(
            x => x.ActorId == target && x.TargetId == actor && x.Kind == ChoiceKind.Interested, ct))
        {
            var match = new Match { Id = Guid.NewGuid(), FirstId = first, SecondId = second };
            db.Matches.Add(match);
            var chat = chats.CreateForMatch(match.Id);
            result = new(match.Id, chat.Id);
        }

        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return result;
    }
}
