using System.Net;
using System.Net.Mail;
using System.Security.Cryptography;
using System.Text;

namespace StuddyBuddy.Api.Modules.Accounts;

public sealed class EmailChallenge
{
    public Guid AccountId { get; init; }
    public bool Recovery { get; set; }
    public byte[]? CodeMac { get; set; }
    public string? TicketHash { get; set; }
    public int Attempts { get; set; }
    public DateTimeOffset SentAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }

    internal string Issue(bool recovery, DateTimeOffset now, string key)
    {
        Recovery = recovery;
        Attempts = 0;
        SentAt = now;
        ExpiresAt = now.AddMinutes(10);
        TicketHash = null;
        var code = RandomNumberGenerator.GetInt32(1_000_000).ToString("D6", System.Globalization.CultureInfo.InvariantCulture);
        CodeMac = Mac(key, code);
        return code;
    }

    internal bool Consume(string code, bool recovery, DateTimeOffset now, string key)
    {
        if (Recovery != recovery || CodeMac == null || ExpiresAt <= now || Attempts >= 5) return false;
        if (!CryptographicOperations.FixedTimeEquals(CodeMac, Mac(key, code)))
        {
            Attempts++;
            return false;
        }
        CodeMac = null;
        return true;
    }

    private byte[] Mac(string key, string code) => HMACSHA256.HashData(Encoding.UTF8.GetBytes(key),
        Encoding.UTF8.GetBytes($"studdy:email:{AccountId:N}:{Recovery}:{code}"));
}

public interface IAccessMail
{
    Task SendAsync(string address, string code, bool recovery, CancellationToken ct);
}

internal sealed class SmtpAccessMail(IConfiguration config, IHostEnvironment env) : IAccessMail
{
    public async Task SendAsync(string address, string code, bool recovery, CancellationToken ct)
    {
        var host = config["Smtp:Host"];
        var from = config["Smtp:From"];
        if (string.IsNullOrWhiteSpace(host) || string.IsNullOrWhiteSpace(from))
            throw new InvalidOperationException("Set SMTP host and sender.");
        var local = env.IsDevelopment() && host is "mailpit" or "localhost" or "127.0.0.1";
        using var smtp = new SmtpClient(host, config.GetValue("Smtp:Port", 587))
        {
            EnableSsl = !local,
            UseDefaultCredentials = false
        };
        if (!string.IsNullOrWhiteSpace(config["Smtp:User"]))
            smtp.Credentials = new NetworkCredential(config["Smtp:User"], config["Smtp:Password"]);
        var subject = recovery ? "Восстановление пароля" : "Подтверждение почты";
        using var message = new MailMessage(from, address, $"{subject} · Studdy Buddy",
            $"Ваш код: {code}\n\nОн действует 10 минут. Если вы не запрашивали код, проигнорируйте это письмо.");
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(TimeSpan.FromSeconds(10));
        await smtp.SendMailAsync(message, deadline.Token);
    }
}
