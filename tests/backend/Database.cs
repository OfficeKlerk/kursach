using Microsoft.EntityFrameworkCore;
using Npgsql;
using StuddyBuddy.Api.Data;
using Xunit;

namespace StuddyBuddy.Tests;

// Every test owns one generated schema. No existing application tables are modified.
public abstract class Database : IAsyncLifetime
{
    private readonly string schema = "test_" + Guid.NewGuid().ToString("N");
    private Testcontainers.PostgreSql.PostgreSqlContainer? container;
    private string connection = Environment.GetEnvironmentVariable("STUDDY_TEST_DB") ?? "";

    protected string ConnectionString => new NpgsqlConnectionStringBuilder(connection)
        { SearchPath = schema, Pooling = false }.ConnectionString;

    protected AppDbContext Context() =>
        new(new DbContextOptionsBuilder<AppDbContext>().UseNpgsql(ConnectionString).Options);

    public async Task InitializeAsync()
    {
        if (string.IsNullOrEmpty(connection))
        {
            container = new Testcontainers.PostgreSql.PostgreSqlBuilder("postgres:16-alpine").Build();
            await container.StartAsync();
            connection = container.GetConnectionString();
        }
        await Execute($"CREATE SCHEMA {schema}");
        await using var db = Context();
        await db.Database.MigrateAsync();
    }

    public async Task DisposeAsync()
    {
        if (container != null) await container.DisposeAsync();
        else await Execute($"DROP SCHEMA IF EXISTS {schema} CASCADE");
    }

    private async Task Execute(string sql)
    {
        await using var conn = new NpgsqlConnection(connection);
        await conn.OpenAsync();
        await using var cmd = new NpgsqlCommand(sql, conn);
        await cmd.ExecuteNonQueryAsync();
    }
}
