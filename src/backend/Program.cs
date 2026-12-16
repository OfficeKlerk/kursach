using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;
using StuddyBuddy.Api.Modules.Search;

var builder = WebApplication.CreateBuilder(args);
var connection = builder.Configuration.GetConnectionString("StuddyBuddy")
    ?? throw new InvalidOperationException("Задайте ConnectionStrings__StuddyBuddy.");
builder.Services.AddDbContext<AppDbContext>(options => options.UseNpgsql(connection));
var app = builder.Build();
if (args.Contains("--migrate"))
{
    using var scope = app.Services.CreateScope();
    await scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.MigrateAsync();
    return;
}

app.UseExceptionHandler(error => error.Run(async http =>
{
    http.Response.StatusCode = 500;
    await http.Response.WriteAsJsonAsync(new ApiError("internal_error", "Ошибка сервера."));
}));

app.MapGet("/health", async (AppDbContext db, CancellationToken ct) =>
{
    try
    {
        if (await db.StudyModes.AnyAsync(ct)) return Results.Ok(new Health("ok"));
    }
    catch (Exception ex) when (ex is System.Data.Common.DbException or TimeoutException)
    {
        // Never expose connection details to callers.
    }
    return Results.Json(new ApiError("database_unavailable", "База данных недоступна или не готова."),
        statusCode: 503);
}).WithName("GetHealth").Produces<Health>().Produces<ApiError>(503);

app.MapGet("/api/v1/study-modes", async (AppDbContext db, CancellationToken ct) =>
    await db.StudyModes.AsNoTracking().OrderBy(x => x.Code).ToListAsync(ct))
    .WithName("GetStudyModes").Produces<List<StudyMode>>().Produces<ApiError>(500);

app.Run();

public sealed record Health(string Status);
public sealed record ApiError(string Code, string Description);
public partial class Program;
