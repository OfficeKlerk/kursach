using Microsoft.EntityFrameworkCore;
using Npgsql;
using StuddyBuddy.Api.Data;
using Xunit;

namespace StuddyBuddy.Tests;

[CollectionDefinition("postgres")]
public sealed class PostgresCollection : ICollectionFixture<PostgresFixture>;

public sealed class PostgresFixture : IAsyncLifetime
{
    private Testcontainers.PostgreSql.PostgreSqlContainer? container;
    public string Connection { get; private set; } = Environment.GetEnvironmentVariable("STUDDY_TEST_DB") ?? "";

    public async Task InitializeAsync()
    {
        if (string.IsNullOrEmpty(Connection))
        {
            container = new Testcontainers.PostgreSql.PostgreSqlBuilder("postgres:16-alpine").Build();
            await container.StartAsync();
            Connection = container.GetConnectionString();
        }
    }

    public async Task DisposeAsync()
    {
        if (container != null) await container.DisposeAsync();
    }
}

// One server per collection; one fresh schema per test.
[Collection("postgres")]
public abstract class Database(PostgresFixture postgres) : IAsyncLifetime
{
    private readonly string schema = "test_" + Guid.NewGuid().ToString("N");
    protected string ConnectionString => new NpgsqlConnectionStringBuilder(postgres.Connection)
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
        await using var conn = new NpgsqlConnection(postgres.Connection);
        await conn.OpenAsync();
        await using var cmd = new NpgsqlCommand(sql, conn);
        await cmd.ExecuteNonQueryAsync();
    }
}
