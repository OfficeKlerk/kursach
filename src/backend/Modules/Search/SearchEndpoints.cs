using System.Text;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using StuddyBuddy.Api.Modules.Matching;
using StuddyBuddy.Api.Modules.Profiles;
using static StuddyBuddy.Api.Modules.Profiles.ProfileEndpoints;

namespace StuddyBuddy.Api.Modules.Search;

internal static class SearchEndpoints
{
    internal sealed record RequestInput(string? ModeCode, string? Subject, string? TaskDescription, string? OfferedSubject,
        string? Topic, string? Wishes, string? OfferedDescription);
    internal sealed record ChoiceInput(string? Kind);

    internal static void MapSearchEndpoints(this RouteGroupBuilder group)
    {
        group.MapGet("/me/request", GetRequest).WithName("getRequest");
        group.MapPut("/me/request", SaveRequest).WithName("saveRequest");
        group.MapGet("/candidates", Candidates).WithName("listCandidates");
        group.MapPut("/users/{id}/choice", Choose).WithName("makeChoice");
        group.MapGet("/matches", Matches).WithName("listMatches");
    }

    internal static RequestInput ToBody(this SearchRequest request) =>
        new(request.ModeCode, request.Subject, request.TaskDescription, request.OfferedSubject,
            request.Topic, request.Wishes, request.OfferedDescription);

    private static async Task<IResult> GetRequest(HttpContext http, AppDbContext db, CancellationToken ct)
    {
        var request = await db.SearchRequests.FindAsync([http.Actor()], ct);
        return request == null ? Errors.Make(http, 404, "not_found") : Json(request.ToBody());
    }

    private static string Key(string value) => value.Trim().Normalize(NormalizationForm.FormC).ToUpperInvariant();

    private static async Task<IResult> SaveRequest(HttpContext http, RequestInput body, AppDbContext db, CancellationToken ct)
    {
        var actor = http.Actor();
        if (body.ModeCode is not ("together" or "exchange"))
            return Errors.Field(http, "modeCode", "Выберите режим заявки.");
        if (Clean(body.Subject) is not { Length: <= 120 } subject)
            return Errors.Field(http, "subject", "Укажите предмет до 120 символов.");
        if (Clean(body.TaskDescription) is not { Length: <= 2000 } task)
            return Errors.Field(http, "taskDescription", "Опишите задачу, до 2000 символов.");
        var offered = Clean(body.OfferedSubject);
        if (body.ModeCode == "exchange" && offered is not { Length: <= 120 })
            return Errors.Field(http, "offeredSubject", "Укажите, чем можете помочь в ответ.");
        if (body.ModeCode == "together" && offered != null)
            return Errors.Field(http, "offeredSubject", "Для совместной учёбы нужен один предмет.");

        var topic = Clean(body.Topic);
        var wishes = Clean(body.Wishes);
        var offeredDescription = Clean(body.OfferedDescription);
        if (topic != null && (body.ModeCode != "together" || topic.Length > 200))
            return Errors.Field(http, "topic", "Тема до 200 символов доступна для совместной учёбы.");
        if (offeredDescription != null && (body.ModeCode != "exchange" || offeredDescription.Length > 2000))
            return Errors.Field(http, "offeredDescription", "Опишите, что вы можете объяснить при обмене, до 2000 символов.");
        if (wishes?.Length > 1000)
            return Errors.Field(http, "wishes", "Укажите пожелания до 1000 символов.");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockOwner(actor, ct);
        if (!await db.Profiles.AnyAsync(p => p.AccountId == actor, ct))
            return Errors.Make(http, 409, "profile_required");
        var request = await db.SearchRequests.FindAsync([actor], ct);
        if (request == null)
        {
            request = new SearchRequest { AccountId = actor, ModeCode = body.ModeCode, Subject = subject, TaskDescription = task };
            db.SearchRequests.Add(request);
        }
        request.ModeCode = body.ModeCode;
        request.Subject = subject;
        request.SubjectKey = Key(subject);
        request.OfferedSubject = offered;
        request.OfferedSubjectKey = offered == null ? null : Key(offered);
        request.TaskDescription = task;
        request.Topic = topic;
        request.Wishes = wishes;
        request.OfferedDescription = offeredDescription;
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return Json(request.ToBody());
    }

    // A student requesting A in exchange for B needs a partner offering A and asking for B.
    private static IQueryable<SearchRequest> Compatible(AppDbContext db, SearchRequest mine)
    {
        var subject = Key(mine.Subject);
        var mode = mine.ModeCode;
        var active = db.SearchRequests.AsNoTracking().Where(r => r.ModeCode == mode && r.AccountId != mine.AccountId);
        if (mode == "together") return active.Where(r => (r.SubjectKey ?? r.Subject.ToUpper()) == subject);
        if (mine.OfferedSubject == null) return active.Where(_ => false);
        var offered = Key(mine.OfferedSubject);
        return active.Where(r => r.OfferedSubjectKey == subject && r.SubjectKey == offered);
    }

    private static async Task<IResult> Candidates(HttpContext http, AppDbContext db, CancellationToken ct)
    {
        var actor = http.Actor();
        var query = http.Request.Query;
        if (!int.TryParse(query["limit"].FirstOrDefault() ?? "20", out var limit) || limit is < 1 or > 100)
            return Errors.Field(http, "limit", "Укажите от 1 до 100.");
        var cursor = Guid.Empty;
        if (query.ContainsKey("cursor") && !Guid.TryParse(query["cursor"], out cursor))
            return Errors.Field(http, "cursor", "Некорректное продолжение списка.");
        var format = Clean(query["format"]);
        if (format is not (null or "online" or "offline" or "both"))
            return Errors.Field(http, "format", "Выберите формат занятий.");
        var gender = Clean(query["gender"]);
        if (gender is not (null or "female" or "male"))
            return Errors.Field(http, "gender", "Проверьте значение.");
        var level = Clean(query["educationLevel"]);
        if (level is not (null or "school" or "bachelor" or "master"))
            return Errors.Field(http, "educationLevel", "Проверьте уровень образования.");
        var mine = await db.SearchRequests.FindAsync([actor], ct);
        if (mine == null) return Errors.Make(http, 409, "request_required");
        var compatible = Compatible(db, mine);
        if (Clean(query["subject"]) is { } subject)
        {
            var key = Key(subject);
            compatible = compatible.Where(r => r.SubjectKey == key || r.OfferedSubjectKey == key);
        }
        if (Clean(query["offeredSubject"]) is { } offered)
        {
            var key = Key(offered);
            compatible = compatible.Where(r => r.OfferedSubjectKey == key);
        }
        var profiles = db.Profiles.AsNoTracking().Include(p => p.Achievements)
            .Where(p => !db.Choices.Any(c => c.ActorId == actor && c.TargetId == p.AccountId));
        if (gender != null) profiles = profiles.Where(p => p.Gender == gender);
        if (level != null) profiles = profiles.Where(p => p.Level == level);
        if (cursor != Guid.Empty) profiles = profiles.Where(p => p.AccountId.CompareTo(cursor) > 0);
        if (format != null && format != "both") profiles = profiles.Where(p => p.Format == format || p.Format == "both");
        if (Clean(query["campus"]) is { } campus) profiles = profiles.Where(p => p.Campus == campus);
        if (Clean(query["skill"]) is { } skill) profiles = profiles.Where(p => p.Skills.Contains(skill));
        var page = await (from p in profiles
                          join r in compatible on p.AccountId equals r.AccountId
                          orderby p.AccountId
                          select new { Profile = p, Request = r }).Take(limit + 1).ToListAsync(ct);
        return Json(new
        {
            items = page.Take(limit).Select(x => Card(x.Profile, x.Request)),
            nextCursor = page.Count > limit ? page[limit - 1].Profile.AccountId.ToString() : null
        });
    }

    private static async Task<IResult> Choose(HttpContext http, Guid id, ChoiceInput body, AppDbContext db,
        MatchingService matching, CancellationToken ct)
    {
        var actor = http.Actor();
        if (actor == id) return Errors.Field(http, "id", "Выберите другого студента.");
        if (body.Kind is not ("interested" or "skipped" or "deferred" or "hidden"))
            return Errors.Field(http, "kind", "Неизвестный вариант выбора.");
        var mine = await db.SearchRequests.FindAsync([actor], ct);
        if (mine == null) return Errors.Make(http, 409, "request_required");
        var existing = await db.ForMember(actor).AnyAsync(x => x.Partner == id, ct);
        if (!existing && !await Compatible(db, mine).AnyAsync(r => r.AccountId == id, ct))
            return Errors.Make(http, 404, "not_found");
        var kind = Enum.Parse<ChoiceKind>(body.Kind, ignoreCase: true);
        var pair = await matching.ChooseAsync(actor, id, kind, ct);
        if (pair == null) return Json(new { matched = false });
        var telegram = await db.Profiles.Where(p => p.AccountId == id).Select(p => p.Telegram).SingleOrDefaultAsync(ct);
        return Json(new { matched = true, pair.MatchId, pair.ChatId, contacts = telegram == null ? null : new { telegram } });
    }

    internal sealed class MemberPair
    {
        public Guid Partner { get; init; }
        public required MatchResult Pair { get; init; }
        public DateTimeOffset CreatedAt { get; init; }
    }

    internal static IQueryable<MemberPair> ForMember(this AppDbContext db, Guid actor) =>
        from m in db.Matches
        join c in db.Chats on m.Id equals c.MatchId
        where m.FirstId == actor || m.SecondId == actor
        select new MemberPair
        {
            Partner = m.FirstId == actor ? m.SecondId : m.FirstId,
            Pair = new MatchResult(m.Id, c.Id),
            CreatedAt = m.CreatedAt
        };

    private static async Task<IResult> Matches(HttpContext http, AppDbContext db, CancellationToken ct)
    {
        var matches = await (from pair in db.ForMember(http.Actor())
                             join p in db.Profiles.AsNoTracking().Include(p => p.Achievements) on pair.Partner equals p.AccountId
                             join r in db.SearchRequests.AsNoTracking() on p.AccountId equals r.AccountId
                             orderby pair.CreatedAt descending
                             select new { Profile = p, Request = r, pair.Pair }).ToListAsync(ct);
        return Json(new { items = matches.Select(x => Card(x.Profile, x.Request, pair: x.Pair)) });
    }
}
