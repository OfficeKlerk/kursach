using Microsoft.EntityFrameworkCore;
using StuddyBuddy.Api.Modules.Accounts;
using StuddyBuddy.Api.Modules.Chats;
using StuddyBuddy.Api.Modules.Matching;
using StuddyBuddy.Api.Modules.Profiles;
using StuddyBuddy.Api.Modules.Search;

namespace StuddyBuddy.Api.Data;

public sealed class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<EmailChallenge> EmailChallenges => Set<EmailChallenge>();
    public DbSet<LoginSession> LoginSessions => Set<LoginSession>();
    public DbSet<Account> Accounts => Set<Account>();
    public DbSet<Profile> Profiles => Set<Profile>();
    public DbSet<Upload> Uploads => Set<Upload>();
    public DbSet<StudyMode> StudyModes => Set<StudyMode>();
    public DbSet<SearchRequest> SearchRequests => Set<SearchRequest>();
    public DbSet<Choice> Choices => Set<Choice>();
    public DbSet<Match> Matches => Set<Match>();
    public DbSet<Chat> Chats => Set<Chat>();

    protected override void OnModelCreating(ModelBuilder model)
    {
        var accounts = model.Entity<Account>();
        accounts.Property<string>("NormalizedEmail")
            .HasComputedColumnSql("lower(btrim(\"Email\"))", stored: true);
        accounts.HasIndex("NormalizedEmail").IsUnique();
        accounts.ToTable(t => t.HasCheckConstraint("EmailRequired", "btrim(\"Email\") <> ''"));

        var challenges = model.Entity<EmailChallenge>();
        challenges.HasKey(x => x.AccountId);
        challenges.HasOne<Account>().WithOne().HasForeignKey<EmailChallenge>(x => x.AccountId);
        challenges.HasIndex(x => x.TicketHash).IsUnique();

        var sessions = model.Entity<LoginSession>();
        sessions.HasOne<Account>().WithMany().HasForeignKey(x => x.AccountId);
        sessions.HasIndex(x => x.RefreshHash).IsUnique();

        var profiles = model.Entity<Profile>();
        profiles.HasKey(x => x.AccountId);
        profiles.HasOne<Account>().WithOne().HasForeignKey<Profile>(x => x.AccountId);

        profiles.HasMany(x => x.Achievements).WithOne().HasForeignKey(x => x.AccountId);
        model.Entity<ProfileAchievement>().ToTable("ProfileAchievements");
        var files = model.Entity<Upload>();
        files.HasOne<Account>().WithMany().HasForeignKey(x => x.AccountId);
        files.HasIndex(x => new { x.AccountId, x.IdempotencyKey }).IsUnique();
        profiles.HasIndex(x => x.PhotoKey);

        var modes = model.Entity<StudyMode>();
        modes.HasKey(x => x.Code);
        modes.HasData(new StudyMode("together", "Учиться вместе"),
                      new StudyMode("exchange", "Обмен знаниями"));

        var requests = model.Entity<SearchRequest>();
        requests.HasKey(x => x.AccountId);
        requests.HasOne<Account>().WithOne().HasForeignKey<SearchRequest>(x => x.AccountId);
        requests.HasOne<StudyMode>().WithMany().HasForeignKey(x => x.ModeCode).OnDelete(DeleteBehavior.Restrict);
        requests.HasIndex(x => new { x.ModeCode, x.Subject });
        requests.HasIndex(x => new { x.ModeCode, x.SubjectKey, x.OfferedSubjectKey });
        requests.ToTable(t => t.HasCheckConstraint("RequestFieldsRequired",
            """btrim("Subject") <> '' AND btrim("TaskDescription") <> ''"""));

        var choices = model.Entity<Choice>();
        choices.HasKey(x => new { x.ActorId, x.TargetId });
        choices.HasOne<Account>().WithMany().HasForeignKey(x => x.ActorId);
        choices.HasOne<Account>().WithMany().HasForeignKey(x => x.TargetId);
        choices.Property(x => x.Kind).HasConversion<string>();
        choices.HasIndex(x => new { x.TargetId, x.Kind });
        choices.ToTable(t =>
        {
            t.HasCheckConstraint("OtherParticipant", "\"ActorId\" <> \"TargetId\"");
            t.HasCheckConstraint("KnownChoice",
                "\"Kind\" IN ('Interested','Skipped','Hidden','Deferred')");
        });

        var matches = model.Entity<Match>();
        matches.HasOne<Account>().WithMany().HasForeignKey(x => x.FirstId);
        matches.HasOne<Account>().WithMany().HasForeignKey(x => x.SecondId);
        matches.HasIndex(x => new { x.FirstId, x.SecondId }).IsUnique();
        matches.ToTable(t => t.HasCheckConstraint("OrderedPair", "\"FirstId\" < \"SecondId\""));

        var chats = model.Entity<Chat>();
        chats.HasOne<Match>().WithOne().HasForeignKey<Chat>(x => x.MatchId);
    }
}
