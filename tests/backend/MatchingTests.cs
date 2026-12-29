using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Modules.Accounts;
using StuddyBuddy.Api.Modules.Chats;
using StuddyBuddy.Api.Modules.Matching;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed class MatchingTests(PostgresFixture postgres) : Database(postgres)
{
    private readonly Guid a = Guid.NewGuid();
    private readonly Guid b = Guid.NewGuid();

    private async Task CreateAccounts()
    {
        await using var db = Context();
        db.Accounts.AddRange(new Account { Id = a, Email = "a@example.org" },
                             new Account { Id = b, Email = "b@example.org" });
        await db.SaveChangesAsync();
    }

    private async Task<MatchResult?> Choose(Guid from, Guid to, ChoiceKind kind = ChoiceKind.Interested)
    {
        await using var db = Context();
        return await new MatchingService(db, new ChatService(db)).ChooseAsync(from, to, kind);
    }

    [Fact]
    public async Task ConcurrentReciprocalLikesAndRetriesShareOneChat()
    {
        await CreateAccounts();
        var results = await Task.WhenAll(Enumerable.Range(0, 12)
            .Select(i => i % 2 == 0 ? Choose(a, b) : Choose(b, a)));
        await using var db = Context();
        Assert.Equal(2, await db.Choices.CountAsync());
        var match = Assert.Single(await db.Matches.ToListAsync());
        var chat = Assert.Single(await db.Chats.ToListAsync());
        Assert.Equal(match.Id, chat.MatchId);
        var expected = new MatchResult(match.Id, chat.Id);
        Assert.Contains(expected, results);
        Assert.All(results.Where(x => x != null), x => Assert.Equal(expected, x));
        Assert.Equal(expected, await Choose(b, a));
    }

    [Theory]
    [InlineData(ChoiceKind.Deferred)]
    [InlineData(ChoiceKind.Skipped)]
    [InlineData(ChoiceKind.Hidden)]
    public async Task OnlyMutualInterestCreatesMatch(ChoiceKind kind)
    {
        await CreateAccounts();
        Assert.Null(await Choose(a, b));
        Assert.Null(await Choose(b, a, kind));
        await using var db = Context();
        Assert.False(await db.Matches.AnyAsync());
        Assert.False(await db.Chats.AnyAsync());
        Assert.NotNull(await Choose(b, a));
    }

    [Fact]
    public async Task FailedChatInsertRollsBackMatchAndSecondLike()
    {
        await CreateAccounts();
        await Choose(a, b);
        await using var db = Context();
        await db.Database.ExecuteSqlRawAsync("ALTER TABLE \"Chats\" ADD CONSTRAINT fail_insert CHECK (false)");
        await Assert.ThrowsAsync<DbUpdateException>(() => Choose(b, a));
        Assert.False(await db.Matches.AnyAsync());
        Assert.False(await db.Chats.AnyAsync());
        Assert.Equal(a, (await db.Choices.SingleAsync()).ActorId);
    }

    [Fact]
    public async Task CannotLikeSelf()
    {
        await CreateAccounts();
        await Assert.ThrowsAsync<ArgumentException>(() => Choose(a, a));
    }
}
