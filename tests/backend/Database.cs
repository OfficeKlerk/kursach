using Microsoft.EntityFrameworkCore;
using Npgsql;
using StuddyBuddy.Api.Data;
using Xunit;

namespace StuddyBuddy.Tests;

// Every test owns one generated schema. No existing application tables are modified.
public abstract class Database : IAsyncLifetime
{
    private readonly string schema = "test_" + Guid.NewGuid().ToString("N");
    private readonly string connection = Environment.GetEnvironmentVariable("STUDDY_TEST_DB")
        ?? throw new InvalidOperationException("Set STUDDY_TEST_DB to a PostgreSQL test database.");

    protected string ConnectionString => new NpgsqlConnectionStringBuilder(connection)
        { SearchPath = schema, Pooling = false }.ConnectionString;

    protected AppDbContext Context() =>
        new(new DbContextOptionsBuilder<AppDbContext>().UseNpgsql(ConnectionString).Options);

    public async Task InitializeAsync()
    {
        await Execute($"CREATE SCHEMA {schema}");
        await using var db = Context();
        await db.Database.MigrateAsync();
    }

    public Task DisposeAsync() => Execute($"DROP SCHEMA IF EXISTS {schema} CASCADE");

    private async Task Execute(string sql)
    {
        await using var conn = new NpgsqlConnection(connection);
        await conn.OpenAsync();
        await using var cmd = new NpgsqlCommand(sql, conn);
        await cmd.ExecuteNonQueryAsync();
    }
}
