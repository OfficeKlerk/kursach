using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using StuddyBuddy.Api.Modules.Search;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed partial class ApiTests(PostgresFixture postgres) : Database(postgres)
{
    private readonly string key = Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(32));
    private WebApplicationFactory<Program> Server(string? connection = null, string? storage = null,
        string environment = "Development") =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.UseEnvironment(environment).UseSetting("Jwt:Key", key)
                .UseSetting("Storage:Root", storage ?? Path.GetTempPath())
                .UseSetting("ConnectionStrings:StuddyBuddy", connection ?? ConnectionString));

    private sealed record Page(StudyMode[] Items, string? NextCursor);

    [Fact]
    public async Task ReapplyingMigrationPreservesExactlyTwoModes()
    {
        await using var db = Context();
        await db.Database.MigrateAsync();
        Assert.False(db.Database.HasPendingModelChanges());
        await using var server = Server();
        using var client = server.CreateClient();
        Assert.Equal(new Health("ok"), await client.GetFromJsonAsync<Health>("/health"));
        var first = await client.GetFromJsonAsync<Page>("/api/v1/study-modes?limit=1");
        Assert.Equal(new StudyMode("exchange", "Обмен знаниями"), Assert.Single(first!.Items));
        Assert.NotNull(first.NextCursor);
        var second = await client.GetFromJsonAsync<Page>("/api/v1/study-modes?limit=1&cursor=" + first.NextCursor);
        Assert.Equal(new StudyMode("together", "Учиться вместе"), Assert.Single(second!.Items));
        Assert.Null(second.NextCursor);
    }

    private static async Task<JsonElement> Problem(HttpResponseMessage response, int status, string code)
    {
        Assert.Equal(status, (int)response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
        var body = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(code, body.GetProperty("code").GetString());
        Assert.Equal(response.Headers.GetValues("X-Trace-Id").Single(), body.GetProperty("traceId").GetString());
        return body;
    }

    [Fact]
    public async Task MissingSchemaReturnsSafeErrors()
    {
        await using var db = Context();
        await db.Database.ExecuteSqlRawAsync("DROP TABLE \"StudyModes\" CASCADE");
        await using var server = Server();
        using var client = server.CreateClient();
        await Problem(await client.GetAsync("/health"), 503, "database_unavailable");
        await Problem(await client.GetAsync("/api/v1/study-modes"), 500, "internal_error");
    }

    [Theory]
    [InlineData("limit", "0")]
    [InlineData("limit", "101")]
    [InlineData("cursor", "!")]
    [InlineData("cursor", "")]
    [InlineData("cursor", "AA")]
    [InlineData("cursor", "_w")]
    [InlineData("limit", "1&limit=2")]
    public async Task InvalidPage(string field, string value)
    {
        await using var server = Server();
        using var client = server.CreateClient();
        var body = await Problem(await client.GetAsync($"/api/v1/study-modes?{field}={value}"), 400, "invalid_request");
        Assert.True(body.GetProperty("errors").TryGetProperty(field, out _));
    }

    [Fact]
    public async Task CursorSurvivesDeletionOfTheLastItem()
    {
        await using var server = Server();
        using var client = server.CreateClient();
        var first = await client.GetFromJsonAsync<Page>("/api/v1/study-modes?limit=1");
        await using var db = Context();
        await db.StudyModes.Where(mode => mode.Code == "exchange").ExecuteDeleteAsync();
        var next = await client.GetFromJsonAsync<Page>("/api/v1/study-modes?cursor=" + first!.NextCursor);
        Assert.Equal("together", Assert.Single(next!.Items).Code);
    }

    [Fact]
    public async Task ThrottlingDoesNotMaskHealth()
    {
        await using var server = Server();
        using var client = server.CreateClient();
        for (var i = 0; i < 120; i++)
        {
            using var invalid = await client.GetAsync("/api/v1/study-modes?limit=0");
            Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        }
        await Problem(await client.GetAsync("/api/v1/study-modes"), 429, "rate_limited");
        foreach (var route in new[] { "/health", "/health/live", "/health/ready" })
            Assert.Equal(new Health("ok"), await client.GetFromJsonAsync<Health>(route));
    }

    [Fact]
    public async Task OwnerAndRetries()
    {
        await using var server = Server();
        using var client = server.CreateClient();
        var owner = Guid.NewGuid();
        var path = "/api/v1/demo/" + owner;
        await Problem(await client.GetAsync(path), 401, "unauthorized");
        var jwt = new JwtSecurityToken("StuddyBuddy", "StuddyBuddy.iOS", [new Claim("sub", owner.ToString())],
            expires: DateTime.UtcNow.AddMinutes(15), signingCredentials: new SigningCredentials(
                new SymmetricSecurityKey(System.Text.Encoding.UTF8.GetBytes(key)), SecurityAlgorithms.HmacSha256));
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtSecurityTokenHandler().WriteToken(jwt));
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync(path)).StatusCode);
        await Problem(await client.GetAsync("/api/v1/demo/" + Guid.NewGuid()), 404, "not_found");
        client.DefaultRequestHeaders.Add("Idempotency-Key", Guid.NewGuid().ToString());
        Task<HttpResponseMessage> Send(string value) => client.PostAsJsonAsync("/api/v1/demo", new { value });
        var pair = await Task.WhenAll(Send("a"), Send("a"));
        Assert.All(pair, r => r.EnsureSuccessStatusCode());
        Assert.Equal(await pair[0].Content.ReadAsStringAsync(), await pair[1].Content.ReadAsStringAsync());
        await Problem(await Send("b"), 409, "conflict");
    }

    [Fact]
    public async Task MissingSeedsDoNotMeanTheProcessIsDown()
    {
        await using var db = Context();
        await db.StudyModes.ExecuteDeleteAsync();
        await using var server = Server();
        using var client = server.CreateClient();
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/health/live")).StatusCode);
        await Problem(await client.GetAsync("/health/ready"), 503, "database_not_ready");
        await Problem(await client.GetAsync("/health"), 503, "database_not_ready");
    }

    [Fact]
    public async Task ReadinessChecksStorageAndDatabaseIndependently()
    {
        await using var healthy = Server();
        using var client = healthy.CreateClient();
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/health/ready")).StatusCode);
        await using var offline = Server("Host=127.0.0.1;Port=1;Timeout=1;Database=offline;Username=test");
        using var down = offline.CreateClient();
        Assert.Equal(HttpStatusCode.OK, (await down.GetAsync("/health/live")).StatusCode);
        await Problem(await down.GetAsync("/health/ready"), 503, "database_unavailable");
        await Problem(await down.GetAsync("/health"), 503, "database_unavailable");
        await using var missing = Server(storage: Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString()));
        using var noFiles = missing.CreateClient();
        await Problem(await noFiles.GetAsync("/health/ready"), 503, "storage_unavailable");
    }
}
