using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace StuddyBuddy.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class ProfilesAndRequests : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string[]>(
                name: "Traits",
                table: "Profiles",
                type: "text[]",
                nullable: false,
                defaultValue: Array.Empty<string>());

            migrationBuilder.AddColumn<string>(
                name: "OfferedDescription",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Topic",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Wishes",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "OfferedSubject",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "OfferedSubjectKey",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SubjectKey",
                table: "SearchRequests",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "About",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Age",
                table: "Profiles",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Availability",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<DateOnly>(
                name: "BirthDate",
                table: "Profiles",
                type: "date",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Campus",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "CertificateId",
                table: "Profiles",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Course",
                table: "Profiles",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Direction",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Employer",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Format",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Gender",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "JobTitle",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Level",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "Telegram",
                table: "Profiles",
                type: "text",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "ProfileAchievements",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    AccountId = table.Column<Guid>(type: "uuid", nullable: false),
                    Position = table.Column<int>(type: "integer", nullable: false),
                    Title = table.Column<string>(type: "text", nullable: false),
                    Description = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ProfileAchievements", x => x.Id);
                    table.ForeignKey(
                        name: "FK_ProfileAchievements_Profiles_AccountId",
                        column: x => x.AccountId,
                        principalTable: "Profiles",
                        principalColumn: "AccountId",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.Sql("""
                INSERT INTO "ProfileAchievements" ("Id", "AccountId", "Position", "Title")
                SELECT gen_random_uuid(), p."AccountId", a.ordinality - 1, a.title
                FROM "Profiles" p, unnest(p."Achievements") WITH ORDINALITY AS a(title, ordinality);
                """);
            migrationBuilder.DropColumn(name: "Achievements", table: "Profiles");

            migrationBuilder.CreateTable(
                name: "Uploads",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    AccountId = table.Column<Guid>(type: "uuid", nullable: false),
                    IdempotencyKey = table.Column<Guid>(type: "uuid", nullable: false),
                    ContentType = table.Column<string>(type: "text", nullable: false),
                    Digest = table.Column<string>(type: "text", nullable: false),
                    Size = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Uploads", x => x.Id);
                    table.ForeignKey(
                        name: "FK_Uploads_Accounts_AccountId",
                        column: x => x.AccountId,
                        principalTable: "Accounts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_SearchRequests_ModeCode_SubjectKey_OfferedSubjectKey",
                table: "SearchRequests",
                columns: new[] { "ModeCode", "SubjectKey", "OfferedSubjectKey" });

            migrationBuilder.CreateIndex(
                name: "IX_Profiles_PhotoKey",
                table: "Profiles",
                column: "PhotoKey");

            migrationBuilder.CreateIndex(
                name: "IX_ProfileAchievements_AccountId",
                table: "ProfileAchievements",
                column: "AccountId");

            migrationBuilder.CreateIndex(
                name: "IX_Uploads_AccountId_IdempotencyKey",
                table: "Uploads",
                columns: new[] { "AccountId", "IdempotencyKey" },
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string[]>(
                name: "Achievements",
                table: "Profiles",
                type: "text[]",
                nullable: false,
                defaultValue: Array.Empty<string>());
            migrationBuilder.Sql("""
                UPDATE "Profiles" p SET "Achievements" = ARRAY(
                    SELECT a."Title" FROM "ProfileAchievements" a
                    WHERE a."AccountId" = p."AccountId" ORDER BY a."Position"
                );
                """);
            migrationBuilder.DropTable(
                name: "ProfileAchievements");

            migrationBuilder.DropTable(
                name: "Uploads");

            migrationBuilder.DropIndex(
                name: "IX_SearchRequests_ModeCode_SubjectKey_OfferedSubjectKey",
                table: "SearchRequests");

            migrationBuilder.DropIndex(
                name: "IX_Profiles_PhotoKey",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "OfferedDescription",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "Topic",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "Wishes",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "OfferedSubject",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "OfferedSubjectKey",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "SubjectKey",
                table: "SearchRequests");

            migrationBuilder.DropColumn(
                name: "About",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Age",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Availability",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "BirthDate",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Campus",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "CertificateId",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Course",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Direction",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Employer",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Format",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Gender",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "JobTitle",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Level",
                table: "Profiles");

            migrationBuilder.DropColumn(
                name: "Telegram",
                table: "Profiles");

            migrationBuilder.DropColumn(name: "Traits", table: "Profiles");
        }
    }
}
