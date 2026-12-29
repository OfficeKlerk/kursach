using StuddyBuddy.Api.Data;

namespace StuddyBuddy.Api.Modules.Chats;

public sealed class Chat
{
    public Guid Id { get; init; }
    public Guid MatchId { get; init; }
}

public sealed class ChatService(AppDbContext db)
{
    internal Chat CreateForMatch(Guid matchId)
    {
        var chat = new Chat { Id = Guid.NewGuid(), MatchId = matchId };
        db.Chats.Add(chat);
        return chat;
    }
}
