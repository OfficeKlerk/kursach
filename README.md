# Studdy Buddy

[Архитектура сервера и схема данных](docs/architecture.md) · SB-4, SB-6, SB-7, SB-8

Для запуска нужны .NET SDK 10 и PostgreSQL 16. Создайте пустую локальную базу и задайте в окружении переменную `ConnectionStrings__StuddyBuddy` со строкой подключения Npgsql. Для тестов задайте `STUDDY_TEST_DB` со строкой подключения к тестовой БД и правом создавать схемы.

Из корня репозитория выполните команды ниже.

```sh
dotnet tool restore
dotnet build
dotnet ef database update --project src/backend
dotnet test
dotnet run --project src/backend --urls http://127.0.0.1:5081
```

Запрос `GET /health` проверяет готовность базы, а `GET /api/v1/study-modes` возвращает режимы «Учиться вместе» и «Обмен знаниями». Каждый тест создаёт изолированную схему PostgreSQL, применяет миграции и удаляет свою схему после проверки.
