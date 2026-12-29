using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Modules.Accounts;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed partial class ApiTests
{
    private const string Api = "/api/v1/";

    private async Task<(HttpClient Client, Guid Id)> Student(WebApplicationFactory<Program> server)
    {
        var id = Guid.NewGuid();
        await using var db = Context();
        db.Accounts.Add(new Account { Id = id, Email = $"{id:N}@example.org" });
        await db.SaveChangesAsync();
        var client = server.CreateClient();
        client.BaseAddress = new Uri(client.BaseAddress!, Api);
        await Authenticate(client, id);
        return (client, id);
    }

    private static object Form(string name, string username, Guid? photo = null, Guid? certificate = null) => new
    {
        displayName = name, photoId = photo, certificateId = certificate,
        education = new { institution = "ВШЭ", course = 2, direction = "Программная инженерия",
            level = "bachelor", employer = "Студия", jobTitle = "Дизайнер" },
        skills = new[] { " Swift ", "swift", "SQL" }, interests = new[] { "Спорт" },
        achievements = new[] { new { title = "Хакатон", description = "Финал" } },
        gender = "female", traits = new[] { "Добрый", "Открытый" }, birthDate = "2001-04-15",
        format = "both", campus = "Москва", about = "Учусь и помогаю другим", contacts = new { telegram = username }
    };

    private static async Task<JsonElement> Put(HttpClient client, string path, object body)
    {
        using var response = await client.PutAsJsonAsync(path, body);
        Assert.True(response.IsSuccessStatusCode, $"{path} {response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return await response.Content.ReadFromJsonAsync<JsonElement>();
    }

    private static Task<JsonElement> Apply(HttpClient client, string subject, string? offered = null) =>
        Put(client, "me/request", new { modeCode = offered == null ? "together" : "exchange",
            subject, offeredSubject = offered, taskDescription = "Подготовиться к экзамену",
            topic = offered == null ? "Тема" : null, wishes = "По утрам",
            offeredDescription = offered == null ? null : "Помогу решить задачи" });

    [Fact]
    public async Task ProfileAndRequestArePrivateEditableAndValidatedBeforeWrite()
    {
        await using var server = Server();
        using var anonymous = server.CreateClient();
        await Problem(await anonymous.GetAsync(Api + "me"), 401, "unauthorized");
        var (client, id) = await Student(server);
        var me = await client.GetFromJsonAsync<JsonElement>("me");
        Assert.Equal(id, me.GetProperty("id").GetGuid());
        Assert.False(me.TryGetProperty("displayName", out _));
        Assert.Empty(me.GetProperty("skills").EnumerateArray());
        await Problem(await client.PutAsJsonAsync("me/request", new { modeCode = "together", subject = "SQL", taskDescription = "А" }),
            409, "profile_required");
        await Put(client, "me/onboarding", Form("Соня", "@test_user"));
        await Put(client, "me/onboarding", Form("София", "new_user"));
        await Problem(await client.PutAsJsonAsync("me/onboarding", Form("  ", "user")), 400, "invalid_request");
        await Problem(await client.PutAsJsonAsync("me/onboarding", new { displayName = "А", education = new { institution = "" } }),
            400, "invalid_request");
        await Problem(await client.PutAsJsonAsync("me/request", new { modeCode = "exchange", subject = "SQL", taskDescription = "А" }),
            400, "invalid_request");
        var exchange = await Apply(client, "Математика", "Физика");
        Assert.Equal("Помогу решить задачи", exchange.GetProperty("offeredDescription").GetString());
        await Apply(client, "Алгоритмы");
        var stored = await client.GetFromJsonAsync<JsonElement>("me");
        Assert.Equal("София", stored.GetProperty("displayName").GetString());
        Assert.Equal("new_user", stored.GetProperty("contacts").GetProperty("telegram").GetString());
        Assert.Equal("2001-04-15", stored.GetProperty("birthDate").GetString());
        Assert.Equal("bachelor", stored.GetProperty("education").GetProperty("level").GetString());
        Assert.Equal("Студия", stored.GetProperty("education").GetProperty("employer").GetString());
        Assert.Equal(2, stored.GetProperty("skills").GetArrayLength());
        Assert.Equal("Финал", Assert.Single(stored.GetProperty("achievements").EnumerateArray()).GetProperty("description").GetString());
        Assert.Equal("Алгоритмы", stored.GetProperty("request").GetProperty("subject").GetString());
        var request = await client.GetFromJsonAsync<JsonElement>("me/request");
        Assert.Equal("together", request.GetProperty("modeCode").GetString());
        Assert.False(request.TryGetProperty("offeredSubject", out _));
        Assert.False(request.TryGetProperty("offeredDescription", out _));
        Assert.Equal("Тема", request.GetProperty("topic").GetString());
        Assert.Equal("По утрам", request.GetProperty("wishes").GetString());
        await Problem(await client.PutAsJsonAsync("me/request", new { modeCode = "together", subject = "SQL",
            taskDescription = "Задачи", offeredDescription = "Лишнее поле" }), 400, "invalid_request");
    }

    [Fact]
    public async Task ContactsAreOmittedBeforeMutualChoiceAndForThirdParties()
    {
        await using var server = Server();
        var (first, alice) = await Student(server);
        var (second, bob) = await Student(server);
        var (third, _) = await Student(server);
        await Put(first, "me/onboarding", Form("А", "alice_user"));
        await Put(second, "me/onboarding", Form("Б", "bob_user"));
        await Put(third, "me/onboarding", Form("В", "eve_user"));
        await Apply(first, "Математика");
        await Apply(second, "математика");
        await Apply(third, "Информатика");
        var results = await first.GetFromJsonAsync<JsonElement>("candidates?format=online&skill=Swift");
        var card = Assert.Single(results.GetProperty("items").EnumerateArray());
        Assert.Equal(bob, card.GetProperty("id").GetGuid());
        foreach (var field in new[] { "contacts", "email", "birthDate", "certificateId", "emailVerified" })
            Assert.False(card.TryGetProperty(field, out _));
        var like = new { kind = "interested" };
        var firstChoice = await Put(first, $"users/{bob}/choice", like);
        Assert.False(firstChoice.GetProperty("matched").GetBoolean());
        Assert.False(firstChoice.TryGetProperty("contacts", out _));
        var oneWay = await second.GetFromJsonAsync<JsonElement>($"users/{alice}");
        Assert.False(oneWay.TryGetProperty("contacts", out _));
        var reciprocal = await Put(second, $"users/{alice}/choice", like);
        Assert.True(reciprocal.GetProperty("matched").GetBoolean());
        Assert.Equal("alice_user", reciprocal.GetProperty("contacts").GetProperty("telegram").GetString());
        var again = await Put(first, $"users/{bob}/choice", like);
        Assert.Equal(reciprocal.GetProperty("chatId").GetGuid(), again.GetProperty("chatId").GetGuid());
        var paired = await first.GetFromJsonAsync<JsonElement>($"users/{bob}");
        Assert.Equal("bob_user", paired.GetProperty("contacts").GetProperty("telegram").GetString());
        var outsider = await third.GetFromJsonAsync<JsonElement>($"users/{bob}");
        Assert.False(outsider.TryGetProperty("contacts", out _));
        var matches = await first.GetFromJsonAsync<JsonElement>("matches");
        var pair = Assert.Single(matches.GetProperty("items").EnumerateArray());
        Assert.Equal(bob, pair.GetProperty("id").GetGuid());
        Assert.Equal("bob_user", pair.GetProperty("contacts").GetProperty("telegram").GetString());
        Assert.Equal(reciprocal.GetProperty("matchId").GetGuid(), pair.GetProperty("matchId").GetGuid());
    }

    [Fact]
    public async Task ExchangeNeedsComplementarySubjectsAndPaginationSurvivesChoice()
    {
        await using var server = Server();
        var (first, _) = await Student(server);
        var (second, _) = await Student(server);
        var (third, _) = await Student(server);
        foreach (var client in new[] { first, second, third })
            await Put(client, "me/onboarding", Form("Студент", "user_name"));
        await Apply(first, "Python", "SQL");
        await Apply(second, "Python", "SQL");
        await Apply(third, "SQL", "Физика");
        Assert.Empty((await first.GetFromJsonAsync<JsonElement>("candidates")).GetProperty("items").EnumerateArray());
        await Apply(second, "SQL", "python");
        await Apply(third, "sql", "Python");
        foreach (var filter in new[] { "gender=male", "educationLevel=master", "offeredSubject=SQL" })
            Assert.Empty((await first.GetFromJsonAsync<JsonElement>("candidates?" + filter)).GetProperty("items").EnumerateArray());
        var page = await first.GetFromJsonAsync<JsonElement>(
            "candidates?limit=1&gender=female&educationLevel=bachelor&offeredSubject=pYthoN");
        var item = Assert.Single(page.GetProperty("items").EnumerateArray());
        var target = item.GetProperty("id").GetGuid();
        await Put(first, $"users/{target}/choice", new { kind = "skipped" });
        var next = await first.GetFromJsonAsync<JsonElement>("candidates?limit=1&cursor=" + page.GetProperty("nextCursor").GetString());
        Assert.NotEqual(target, Assert.Single(next.GetProperty("items").EnumerateArray()).GetProperty("id").GetGuid());
        Assert.False(next.TryGetProperty("nextCursor", out _));
        await Apply(first, "SQL");
        Assert.Empty((await first.GetFromJsonAsync<JsonElement>("candidates")).GetProperty("items").EnumerateArray());
    }

    [Fact]
    public async Task InitialAchievementsKeepOrderAndAreNotPublishedAsPersonalityTraits()
    {
        await using var db = Context();
        await db.Database.MigrateAsync("Initial");
        var id = Guid.NewGuid();
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "Accounts" ("Id", "Email", "CreatedAt") VALUES ({id}, 'legacy@example.org', now());
            INSERT INTO "Profiles" ("AccountId", "DisplayName", "Education", "Skills", "Interests", "Achievements")
            VALUES ({id}, 'Иван', 'ВШЭ', ARRAY[]::text[], ARRAY[]::text[], ARRAY['Олимпиада','Школа']);
            """);
        await db.Database.MigrateAsync();
        var profile = await db.Profiles.Include(p => p.Achievements).SingleAsync();
        Assert.Empty(profile.Traits);
        Assert.Equal(new[] { "Олимпиада", "Школа" }, profile.Achievements.OrderBy(x => x.Position).Select(x => x.Title));
    }

    [Fact]
    public async Task CatalogsSupportStablePageBoundariesAndRejectInvalidInput()
    {
        await using var server = Server();
        var (client, _) = await Student(server);
        foreach (var category in new[] { "skills", "subjects", "interests", "directions" })
        {
            var url = $"catalog/{category}?limit=1";
            var page = await client.GetFromJsonAsync<JsonElement>(url);
            var first = Assert.Single(page.GetProperty("items").EnumerateArray());
            Assert.NotEmpty(first.GetProperty("name").GetString()!);
            var next = await client.GetFromJsonAsync<JsonElement>(url + "&cursor=" + page.GetProperty("nextCursor").GetString());
            var second = Assert.Single(next.GetProperty("items").EnumerateArray());
            Assert.NotEqual(first.GetProperty("id").GetGuid(), second.GetProperty("id").GetGuid());
        }
        await Problem(await client.GetAsync("catalog/skills?cursor=-1"), 400, "invalid_request");
        await Problem(await client.GetAsync("catalog/interests?limit=101"), 400, "invalid_request");
    }

    private static async Task<HttpResponseMessage> UploadFile(HttpClient client, string mime, Guid key, byte[] contents)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "files");
        request.Headers.Add("Idempotency-Key", key.ToString());
        request.Headers.Add("X-File-Content-Type", mime);
        request.Content = new ByteArrayContent(contents);
        request.Content.Headers.ContentType = new("application/octet-stream");
        return await client.SendAsync(request);
    }

    [Fact]
    public async Task PrivateCertificatesAndDraftPhotosStayPrivateWhenAProfileIsPublished()
    {
        var temp = Directory.CreateTempSubdirectory("studdy-files-");
        try
        {
            await using var server = Server(storage: temp.FullName);
            var (owner, ownerId) = await Student(server);
            var (other, otherId) = await Student(server);
            var key = Guid.NewGuid();
            var png = Convert.FromBase64String(
                "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=");
            var pdf = "%PDF-1.6\n%%EOF"u8.ToArray();
            await Problem(await UploadFile(owner, "image/png", key, pdf), 415, "unsupported_file");
            using var uploaded = await UploadFile(owner, "image/png", key, png);
            uploaded.EnsureSuccessStatusCode();
            var photo = (await uploaded.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
            using var retry = await UploadFile(owner, "image/png", key, png);
            Assert.Equal(photo, (await retry.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid());
            await Problem(await UploadFile(owner, "application/pdf", key, pdf), 409, "conflict");
            using var result = await UploadFile(owner, "application/pdf", Guid.NewGuid(), pdf);
            var certificate = (await result.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
            Assert.Equal(pdf, await owner.GetByteArrayAsync($"files/{certificate}"));
            await Problem(await other.GetAsync($"files/{photo}"), 404, "not_found");
            await Problem(await other.PutAsJsonAsync("me/onboarding", Form("А", "abc", photo)), 400, "invalid_request");
            await Problem(await other.PutAsJsonAsync("me/onboarding", Form("А", "abc", certificate: certificate)), 400, "invalid_request");
            await Problem(await owner.PutAsJsonAsync("me/onboarding", Form("Б", "abc", certificate)), 400, "invalid_request");
            var me = await Put(owner, "me/onboarding", Form("Б", "buddy123", photo, certificate));
            Assert.Equal(certificate, me.GetProperty("certificateId").GetGuid());
            await Problem(await other.GetAsync($"files/{photo}"), 404, "not_found");
            await Apply(owner, "SQL");
            Assert.Equal(png, await other.GetByteArrayAsync($"files/{photo}"));
            await Problem(await other.GetAsync($"files/{certificate}"), 404, "not_found");
            await Problem(await other.DeleteAsync($"files/{photo}"), 404, "not_found");
            await Problem(await owner.DeleteAsync($"files/{photo}"), 409, "photo_in_use");
            await Put(other, "me/onboarding", Form("А", "other123"));
            await Apply(other, "SQL");
            await Put(owner, $"users/{otherId}/choice", new { kind = "interested" });
            await Put(other, $"users/{ownerId}/choice", new { kind = "interested" });
            var card = await other.GetFromJsonAsync<JsonElement>($"users/{ownerId}");
            Assert.False(card.TryGetProperty("certificateId", out _));
            Assert.False(card.TryGetProperty("birthDate", out _));
            await Problem(await other.GetAsync($"files/{certificate}"), 404, "not_found");
            await Put(owner, "me/onboarding", Form("Б", "buddy123"));
            await Problem(await other.GetAsync($"files/{photo}"), 404, "not_found");
            Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"files/{photo}")).StatusCode);
            Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"files/{certificate}")).StatusCode);
            Assert.Empty(temp.EnumerateFiles("*", SearchOption.AllDirectories));
        }
        finally
        {
            temp.Delete(recursive: true);
        }
    }
}
