using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Data;

namespace StuddyBuddy.Api.Modules.Profiles;

internal static class FileEndpoints
{
    private const int MaxBytes = 10 * 1024 * 1024;

    internal static void MapFileEndpoints(this RouteGroupBuilder group)
    {
        group.MapPost("/files", Save).WithName("uploadFile");
        group.MapGet("/files/{id}", Get).WithName("downloadFile");
        group.MapDelete("/files/{id}", Delete).WithName("deleteFile");
    }

    private static string FilePath(IConfiguration settings, Guid id) =>
        Path.GetFullPath(Path.Combine(settings["Storage:Root"] ?? "storage", "uploads", id.ToString("N")));

    private static bool Recognized(ReadOnlySpan<byte> data, string media) => media switch
    {
        "image/jpeg" => data.Length > 10 && data.StartsWith<byte>([0xff, 0xd8, 0xff]) && data.EndsWith<byte>([0xff, 0xd9]),
        "image/png" => data.Length > 44 && data.StartsWith<byte>([137, 80, 78, 71, 13, 10, 26, 10])
            && data.Slice(12, 4).SequenceEqual("IHDR"u8) && data.Slice(data.Length - 8, 4).SequenceEqual("IEND"u8),
        "image/heic" => data.Length > 24 && (data.Slice(4, 8).SequenceEqual("ftypheic"u8)
            || data.Slice(4, 8).SequenceEqual("ftypheix"u8)),
        "application/pdf" => data.StartsWith("%PDF-"u8) && data[^Math.Min(1024, data.Length)..].IndexOf("%%EOF"u8) >= 0,
        _ => false
    };

    private static async Task<IResult> Save(HttpContext http, AppDbContext db, IConfiguration settings, CancellationToken ct)
    {
        var request = http.Request;
        var actor = http.Actor();
        if (!Guid.TryParse(request.Headers["Idempotency-Key"], out var key))
            return Errors.Field(http, "Idempotency-Key", "Требуется UUID.");
        var media = request.Headers["X-File-Content-Type"].ToString();
        if (request.ContentType != "application/octet-stream") return Errors.Make(http, 415, "unsupported_file");
        if (request.ContentLength > MaxBytes) return Errors.Make(http, 413, "file_too_large");

        using var buffer = new MemoryStream();
        var chunk = new byte[65536];
        while (await request.Body.ReadAsync(chunk, ct) is var length && length > 0)
        {
            if (buffer.Length + length > MaxBytes) return Errors.Make(http, 413, "file_too_large");
            buffer.Write(chunk, 0, length);
        }
        var data = buffer.GetBuffer().AsMemory(0, (int)buffer.Length);
        if (!Recognized(data.Span, media)) return Errors.Make(http, 415, "unsupported_file");
        var digest = Convert.ToHexString(SHA256.HashData(data.Span));

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockOwner(actor, ct);
        var existing = await db.Uploads.SingleOrDefaultAsync(f => f.AccountId == actor && f.IdempotencyKey == key, ct);
        if (existing != null)
            return existing.Digest != digest || existing.ContentType != media
                ? Errors.Make(http, 409, "conflict")
                : Results.Ok(new { existing.Id, existing.ContentType, existing.Size });

        var file = new Upload { Id = Guid.NewGuid(), AccountId = actor, ContentType = media, IdempotencyKey = key,
            Size = data.Length, Digest = digest };
        var path = FilePath(settings, file.Id);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        await using (var stream = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        {
            try { await stream.WriteAsync(data, ct); }
            catch { File.Delete(path); throw; }
        }
        try
        {
            db.Uploads.Add(file);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }
        catch
        {
            File.Delete(path);
            throw;
        }
        return Results.Ok(new { file.Id, file.ContentType, file.Size });
    }

    private static async Task<IResult> Get(HttpContext http, AppDbContext db, Guid id, IConfiguration settings, CancellationToken ct)
    {
        var file = await db.Uploads.FindAsync([id], ct);
        if (file == null) return Errors.Make(http, 404, "not_found");
        var actor = http.Actor();
        if (file.AccountId != actor && (!file.ContentType.StartsWith("image/", StringComparison.Ordinal) ||
            !await db.Profiles.AnyAsync(p => p.AccountId == file.AccountId && p.PhotoKey == id.ToString()
                && db.SearchRequests.Any(r => r.AccountId == p.AccountId), ct)))
            return Errors.Make(http, 404, "not_found");
        var path = FilePath(settings, id);
        if (!File.Exists(path)) return Errors.Make(http, 404, "not_found");
        http.Response.Headers.XContentTypeOptions = "nosniff";
        return Results.File(path, "application/octet-stream");
    }

    private static async Task<IResult> Delete(HttpContext http, AppDbContext db, Guid id, IConfiguration settings, CancellationToken ct)
    {
        var actor = http.Actor();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockOwner(actor, ct);
        var file = await db.Uploads.SingleOrDefaultAsync(f => f.Id == id && f.AccountId == actor, ct);
        if (file == null) return Errors.Make(http, 404, "not_found");
        if (await db.Profiles.AnyAsync(p => p.PhotoKey == id.ToString() || p.CertificateId == id, ct))
            return Errors.Make(http, 409, "photo_in_use");
        db.Uploads.Remove(file);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        File.Delete(FilePath(settings, id));
        return Results.NoContent();
    }
}
