# Studdy Buddy

[Спринт в Jira](https://yanaart311.atlassian.net/jira/software/projects/SB/boards/3/backlog) · [Макет](https://www.figma.com/design/bEO3fwdXRSdDGCm4iAjXiS/Studdy-Buddy--6-team?node-id=3005-8985) · [Правила PR](CONTRIBUTING.md) · [Настройки](docs/configuration.md)

| Компонент | Материалы |
|---|---|
| Сервер | [Архитектура и БД](docs/architecture.md) · [OpenAPI](contracts/openapi.yaml) |
| Клиент | [ADR iOS](docs/adr/002-ios.md) · [Сценарии](docs/design/decisions.md) · [Эскизы](docs/design/states.svg) |
| Проверки | [GitHub Actions](.github/workflows/sprint.yml) · [Протокол](docs/sprint-1.md) |

## Сервер с чистого окружения

Нужны Git, .NET SDK 10 с поддержкой .slnx, PostgreSQL 16. Для автоматической тестовой БД нужен Docker, иначе задайте отдельную STUDDY_TEST_DB. Ниже команды для bash из корня клона. До слияния используйте ветку SB-23-readme.

```bash
git clone https://github.com/OfficeKlerk/kursach.git
cd kursach
git switch SB-23-readme
dotnet tool restore
dotnet build
```

Создайте роль и пустую БД через администратора PostgreSQL (если роль существует, используйте её). Пароль вводится интерактивно.

```bash
createuser -U postgres --pwprompt studdy
createdb -U postgres -O studdy studdy
read -rsp 'Пароль studdy: ' DB_PASS
export ConnectionStrings__StuddyBuddy="Host=127.0.0.1;Database=studdy;Username=studdy;Password=$DB_PASS"
unset DB_PASS
export Jwt__Key="$(openssl rand -hex 32)"
export ASPNETCORE_ENVIRONMENT=Development
mkdir -p src/backend/storage
export Storage__Root="$PWD/src/backend/storage"
dotnet ef database update --project src/backend
dotnet run --project src/backend --urls http://127.0.0.1:5081
```

В PowerShell вместо export задайте переменные через $env:Имя. Для ключа подойдёт [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)) в PowerShell 7. Для сложных паролей используйте экранирование Npgsql. Не добавляйте реальные значения в файлы репозитория.

Для симулятора на Mac настройте доверие к сертификату разработки и запустите вместо последней команды:

```bash
dotnet dev-certs https --trust
dotnet run --project src/backend --urls https://localhost:7081
```

HTTP предназначен только для локальной диагностики на loopback. Удалённый стенд пока не опубликован. После SB-19 и SB-43 укажите подтверждённый HTTPS-адрес в Staging.local.xcconfig и здесь. Не отключайте проверку TLS.

## Проверка

```bash
curl -i http://127.0.0.1:5081/health/live
curl -i http://127.0.0.1:5081/health/ready
curl -i 'http://127.0.0.1:5081/api/v1/study-modes?limit=1'
curl -i 'http://127.0.0.1:5081/api/v1/study-modes?limit=0'
curl -i http://127.0.0.1:5081/api/v1/demo/00000000-0000-0000-0000-000000000001
dotnet test
npx --yes @redocly/cli@2.12.0 lint contracts/openapi.yaml --extends minimal
```

Ждём 200, 200, страницу с nextCursor, 400 с errors.limit и 401. Передайте nextCursor в параметре cursor второй страницы. GET /health дублирует ready. Без БД или доступного для записи каталога ready возвращает 503, live остаётся 200. Не выключайте общую БД для теста, отказ смоделирован в ApiTests.

Без Docker перед dotnet test задайте STUDDY_TEST_DB со строкой отдельной PostgreSQL и правом создавать схемы. Каждый тест удаляет свою случайную схему. Для линтера нужен Node 22. Вход, профиль и файлы описаны в контракте для следующих спринтов. Демонстрационные GET /demo/{owner} и POST /demo доступны только в Development под /api/v1. JWT HS256, iss StuddyBuddy, aud StuddyBuddy.iOS, sub UUID. POST принимает JSON с полем value и UUID в Idempotency-Key. Дедупликация демо действует до 15 минут в памяти одного процесса. Для операций записи в продукте потребуется транзакционное хранение ключа.

## iOS на Mac

Нужны Xcode 16+ с Swift 6, установленный симулятор iPhone с iOS 17+, SwiftLint и доступ к Swift Package Manager. Для проверки контракта без приложения выполните `bash scripts/check-contract.sh`. Скрипт копирует YAML во временный пакет, генерирует и компилирует Swift-клиент, проверяет ID операции.

Для запуска приложения нужен проект из SB-13 в ios/. В текущем срезе есть только конфигурации. После получения проекта:

1. Откройте .xcodeproj из ios/ в Xcode, дождитесь разрешения SPM. Проверьте привязку Debug к ios/Config/Debug.xcconfig.
2. Запустите HTTPS-сервер, выберите общую схему приложения и iPhone Simulator. Нажмите Run. Для физического устройства задайте адрес доступного HTTPS-стенда вместо localhost.
3. Выполните `bash scripts/test-ios.sh` из корня. Если схема отличается от имени проекта, задайте IOS_SCHEME. Скрипт запускает SwiftLint, сборку и тесты. Включите тесты локальных пакетов в общую схему.
