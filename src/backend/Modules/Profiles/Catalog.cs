using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace StuddyBuddy.Api.Modules.Profiles;

internal static class Catalog
{
    // Stable identifiers for the built-in options. A form may also submit a custom name.
    private static readonly Dictionary<string, string[]> Entries = new()
    {
        ["skills"] = ["C#", "C++", "Java", "Python", "SQL", "Swift", "Английский", "Анализ данных",
            "Веб-разработка", "Дизайн", "Математика", "Подготовка презентаций", "Работа в команде"],
        ["interests"] = ["Дизайн", "Игры", "Иностранные языки", "Кино", "Книги", "Музыка",
            "Наука", "Программирование", "Путешествия", "Спорт", "Фотография"],
        ["subjects"] = ["Алгоритмы", "Английский язык", "Базы данных", "Дискретная математика",
            "Линейная алгебра", "Математический анализ", "Программирование", "Статистика",
            "Теория вероятностей", "Физика", "Экономика"],
        ["directions"] = ["Бизнес-информатика", "Дизайн", "Информатика", "Лингвистика", "Математика",
            "Менеджмент", "Программная инженерия", "Психология", "Физика", "Экономика", "Юриспруденция"]
    };

    internal static IResult List(HttpContext http, string category)
    {
        var query = http.Request.Query;
        var entries = Entries[category];
        if (!int.TryParse(query["limit"].FirstOrDefault() ?? "20", out var limit) || limit is < 1 or > 100)
            return Errors.Field(http, "limit", "Укажите от 1 до 100.");
        if (!int.TryParse(query["cursor"].FirstOrDefault() ?? "0", NumberStyles.None,
            CultureInfo.InvariantCulture, out var offset) || offset > entries.Length)
            return Errors.Field(http, "cursor", "Некорректное продолжение списка.");
        var items = entries.Skip(offset).Take(limit).Select(name => new
        {
            id = new Guid(SHA256.HashData(Encoding.UTF8.GetBytes($"{category}:{name}")).AsSpan(0, 16)),
            name
        });
        return Results.Ok(new { items, nextCursor = offset + limit < entries.Length ? (offset + limit).ToString() : null });
    }
}
