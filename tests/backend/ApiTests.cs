using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Modules.Search;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed class ApiTests : Database
{
    private WebApplicationFactory<Program> Server() =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.UseEnvironment("Development").UseSetting("ConnectionStrings:StuddyBuddy", ConnectionString));

    [Fact]
    public async Task ReapplyingMigrationPreservesExactlyTwoModes()
    {
        await using var db = Context();
        await db.Database.MigrateAsync();
        Assert.False(db.Database.HasPendingModelChanges());
        await using var server = Server();
        using var client = server.CreateClient();
        Assert.Equal(new Health("ok"), await client.GetFromJsonAsync<Health>("/health"));
        var modes = await client.GetFromJsonAsync<StudyMode[]>("/api/v1/study-modes");
        Assert.Equal(new[] { new StudyMode("exchange", "Обмен знаниями"),
                             new StudyMode("together", "Учиться вместе") }, modes);
    }

    [Fact]
    public async Task MissingSchemaReturnsSafeErrors()
    {
        await using var db = Context();
        await db.Database.ExecuteSqlRawAsync("DROP TABLE \"StudyModes\" CASCADE");
        await using var server = Server();
        using var client = server.CreateClient();
        var status = await client.GetAsync("/health");
        Assert.Equal(HttpStatusCode.ServiceUnavailable, status.StatusCode);
        Assert.Equal("database_unavailable", (await status.Content.ReadFromJsonAsync<ApiError>())?.Code);
        var modes = await client.GetAsync("/api/v1/study-modes");
        Assert.Equal(HttpStatusCode.InternalServerError, modes.StatusCode);
        Assert.Equal(new ApiError("internal_error", "Ошибка сервера."),
            await modes.Content.ReadFromJsonAsync<ApiError>());
    }
}
