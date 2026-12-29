using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using StuddyBuddy.Api.Modules.Accounts;
using StuddyBuddy.Api.Modules.Matching;
using StuddyBuddy.Api.Modules.Search;

namespace StuddyBuddy.Api.Modules.Profiles;

internal static class ProfileEndpoints
{
    internal sealed record EducationInput(string? Institution, string? Direction, int? Course,
        string? Level, string? JobTitle, string? Employer);
    internal sealed record AchievementInput(string? Title, string? Description);
    internal sealed record ContactInput(string? Telegram);
    internal sealed record OnboardingInput(string? DisplayName, int? Age, string? About,
        DateOnly? BirthDate, string? Gender, string[]? Traits, Guid? CertificateId,
        string? Availability, string? Format, string? Campus, Guid? PhotoId,
        EducationInput? Education, string[]? Skills, string[]? Interests,
        AchievementInput[]? Achievements, ContactInput? Contacts);

    public static void MapBuddyEndpoints(this RouteGroupBuilder api)
    {
        var member = api.MapGroup("").RequireAuthorization("member");
        member.AddEndpointFilter(async (context, next) =>
        {
            var http = context.HttpContext;
            http.Response.Headers.CacheControl = "private, no-store";
            if (!Guid.TryParse(http.User.FindFirst("sub")?.Value, out var id))
                return Results.Unauthorized();
            var db = http.RequestServices.GetRequiredService<AppDbContext>();
            var account = await db.Accounts.FindAsync([id], http.RequestAborted);
            if (account is not { EmailVerified: true }) return Results.Unauthorized();
            http.Items[typeof(Account)] = account;
            return await next(context);
        });
        member.MapGet("/me", GetMe).WithName("getMe");
        member.MapPut("/me/onboarding", SaveOnboarding).WithName("saveOnboarding");
        member.MapGet("/users/{id}", GetUser).WithName("getUser");
        member.MapGet("/catalog/skills", (HttpContext http) => Catalog.List(http, "skills")).WithName("listSkills");
        member.MapGet("/catalog/interests", (HttpContext http) => Catalog.List(http, "interests")).WithName("listInterests");
        member.MapGet("/catalog/subjects", (HttpContext http) => Catalog.List(http, "subjects")).WithName("listSubjects");
        member.MapGet("/catalog/directions", (HttpContext http) => Catalog.List(http, "directions")).WithName("listDirections");
        member.MapFileEndpoints();
        member.MapSearchEndpoints();
    }

    private static Account Member(HttpContext http) => (Account)http.Items[typeof(Account)]!;
    internal static Guid Actor(this HttpContext http) => Member(http).Id;

    private static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web)
    {
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
    };

    internal static IResult Json(object body) => Results.Json(body, Options);
    internal static string? Clean(string? text) => string.IsNullOrWhiteSpace(text) ? null : text.Trim();

    internal static object Card(Profile? profile, SearchRequest? request, Account? owner = null, MatchResult? pair = null) =>
        new
        {
            id = owner?.Id ?? profile!.AccountId,
            email = owner?.Email,
            emailVerified = owner?.EmailVerified,
            displayName = profile?.DisplayName,
            age = profile?.BirthDate is DateOnly birth ? AgeAt(birth) : profile?.Age,
            birthDate = owner == null ? null : profile?.BirthDate,
            certificateId = owner == null ? null : profile?.CertificateId,
            gender = profile?.Gender,
            traits = profile?.Traits ?? [],
            about = profile?.About,
            availability = profile?.Availability,
            format = profile?.Format,
            campus = profile?.Campus,
            photoId = profile?.PhotoKey,
            education = profile == null ? null : new { institution = profile.Education, profile.Direction, profile.Course,
                profile.Level, profile.JobTitle, profile.Employer },
            skills = profile?.Skills ?? [],
            interests = profile?.Interests ?? [],
            achievements = profile?.Achievements.OrderBy(x => x.Position).Select(x => new { x.Id, x.Title, x.Description }).ToArray() ?? [],
            contacts = (owner != null || pair != null) && profile?.Telegram != null ? new { profile.Telegram } : null,
            request = request?.ToBody(),
            matchId = pair?.MatchId,
            chatId = pair?.ChatId
        };

    private static async Task<IResult> GetMe(HttpContext http, AppDbContext db, CancellationToken ct)
    {
        var account = Member(http);
        var profile = await db.Profiles.AsNoTracking().Include(p => p.Achievements)
            .SingleOrDefaultAsync(p => p.AccountId == account.Id, ct);
        var request = await db.SearchRequests.FindAsync([account.Id], ct);
        return Json(Card(profile, request, account));
    }

    private static async Task<IResult> GetUser(HttpContext http, Guid id, AppDbContext db, CancellationToken ct)
    {
        var actor = http.Actor();
        var pair = await db.ForMember(actor).Where(x => x.Partner == id).Select(x => x.Pair).SingleOrDefaultAsync(ct);
        var profile = await db.Profiles.AsNoTracking().Include(p => p.Achievements)
            .SingleOrDefaultAsync(p => p.AccountId == id, ct);
        var request = await db.SearchRequests.FindAsync([id], ct);
        if (profile == null || (actor != id && pair == null && request == null)) return Errors.Make(http, 404, "not_found");
        return Json(Card(profile, request, pair: pair));
    }

    private static async Task<IResult> SaveOnboarding(OnboardingInput body, AppDbContext db, HttpContext http, CancellationToken ct)
    {
        var actor = http.Actor();
        var name = Clean(body.DisplayName);
        var institution = Clean(body.Education?.Institution);
        if (name is not { Length: <= 100 }) return Errors.Field(http, "displayName", "Укажите имя до 100 символов.");
        if (institution is not { Length: <= 200 }) return Errors.Field(http, "education.institution", "Укажите учебное заведение.");
        if (body.BirthDate is DateOnly birth && AgeAt(birth) is < 1 or > 120)
            return Errors.Field(http, "birthDate", "Проверьте дату рождения.");
        if (body.Gender is not (null or "male" or "female"))
            return Errors.Field(http, "gender", "Проверьте значение.");
        if (body.Traits?.Length > 3 || !ValidTags(body.Traits))
            return Errors.Field(http, "traits", "Укажите до трёх качеств.");
        if (body.Education?.Level is not (null or "school" or "bachelor" or "master"))
            return Errors.Field(http, "education.level", "Проверьте уровень образования.");
        if (body.Education?.JobTitle?.Length > 200 || body.Education?.Employer?.Length > 200)
            return Errors.Field(http, "education", "До 200 символов в каждом поле.");
        if (body.Age is < 1 or > 120) return Errors.Field(http, "age", "Проверьте возраст.");
        if (body.Education?.Course is < 1 or > 20) return Errors.Field(http, "education.course", "Проверьте курс.");
        if (body.Education?.Direction?.Length > 200) return Errors.Field(http, "education.direction", "До 200 символов.");
        if (body.About?.Length > 2000) return Errors.Field(http, "about", "До 2000 символов.");
        if (body.Availability?.Length > 300) return Errors.Field(http, "availability", "До 300 символов.");
        if (body.Campus?.Length > 150) return Errors.Field(http, "campus", "До 150 символов.");
        if (body.Format is not (null or "online" or "offline" or "both"))
            return Errors.Field(http, "format", "Выберите формат занятий.");
        var telegram = Clean(body.Contacts?.Telegram)?.TrimStart('@');
        if (body.Contacts != null && (telegram == null || !Regex.IsMatch(telegram, "^[a-zA-Z0-9_]{3,32}$")))
            return Errors.Field(http, "contacts.telegram", "Укажите имя пользователя Telegram без ссылки.");
        if (!ValidTags(body.Skills)) return Errors.Field(http, "skills", "Проверьте список навыков.");
        if (!ValidTags(body.Interests)) return Errors.Field(http, "interests", "Проверьте список интересов.");
        var achievements = body.Achievements ?? [];
        if (achievements.Length > 30 || achievements.Any(a => Clean(a?.Title) is not { Length: <= 200 } || a?.Description?.Length > 1000))
            return Errors.Field(http, "achievements", "Укажите название каждого достижения.");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockOwner(actor, ct);
        if (body.PhotoId is Guid photo && !await db.Uploads.AnyAsync(
            f => f.Id == photo && f.AccountId == actor && f.ContentType.StartsWith("image/"), ct))
            return Errors.Field(http, "photoId", "Выберите свою загруженную фотографию.");
        if (body.CertificateId is Guid certificate && !await db.Uploads.AnyAsync(
            f => f.Id == certificate && f.AccountId == actor && f.ContentType == "application/pdf", ct))
            return Errors.Field(http, "certificateId", "Выберите свой загруженный сертификат PDF.");
        var p = await db.Profiles.Include(p => p.Achievements).SingleOrDefaultAsync(p => p.AccountId == actor, ct);
        if (p == null)
        {
            p = new Profile { AccountId = actor, DisplayName = name, Education = institution };
            db.Profiles.Add(p);
        }
        p.DisplayName = name;
        p.Education = institution;
        p.Direction = Clean(body.Education?.Direction);
        p.Course = body.Education?.Course;
        p.About = Clean(body.About);
        p.BirthDate = body.BirthDate;
        p.Age = body.BirthDate == null ? body.Age : null;
        p.Traits = Normalize(body.Traits);
        p.Gender = body.Gender;
        p.CertificateId = body.CertificateId;
        p.Level = body.Education?.Level;
        p.JobTitle = Clean(body.Education?.JobTitle);
        p.Employer = Clean(body.Education?.Employer);
        p.Campus = Clean(body.Campus);
        p.Availability = Clean(body.Availability);
        p.Format = body.Format;
        p.Telegram = telegram;
        p.PhotoKey = body.PhotoId?.ToString("D");
        p.Skills = Normalize(body.Skills);
        p.Interests = Normalize(body.Interests);
        var existing = p.Achievements.OrderBy(x => x.Position).ToArray();
        foreach (var old in existing.Skip(achievements.Length)) p.Achievements.Remove(old);
        for (var index = 0; index < achievements.Length; index++)
        {
            var item = achievements[index];
            var title = item.Title!.Trim();
            if (index >= existing.Length)
                p.Achievements.Add(new ProfileAchievement { AccountId = actor, Title = title, Position = index, Description = Clean(item.Description) });
            else
            {
                existing[index].Title = title;
                existing[index].Description = Clean(item.Description);
            }
        }
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return Json(Card(p, await db.SearchRequests.FindAsync([actor], ct), Member(http)));
    }

    private static int AgeAt(DateOnly birth)
    {
        var today = DateOnly.FromDateTime(DateTime.UtcNow);
        int years = today.Year - birth.Year;
        return birth.AddYears(years) > today ? years - 1 : years;
    }

    private static bool ValidTags(string[]? tags) =>
        tags == null || tags.Length <= 50 && tags.All(tag => Clean(tag) is { Length: <= 100 });

    private static string[] Normalize(string[]? tags) =>
        (tags ?? []).Select(x => x.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).ToArray();

    // Serialize the initial PUT with a retry, even when the profile or request row does not exist yet.
    internal static Task LockOwner(this AppDbContext db, Guid id, CancellationToken ct)
    {
        var key = $"profile:{id:N}";
        return db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock(hashtextextended({key}, 0))", ct);
    }
}
