# Studdy Buddy

iOS-приложение для поиска напарника по учёбе. Сервер работает на ASP.NET Core и хранит данные в PostgreSQL.

[Архитектура и схема БД](docs/architecture.md) · [Jira](https://yanaart311.atlassian.net/jira/software/projects/SB/boards/3/backlog) · [Экраны в Figma](https://www.figma.com/design/bEO3fwdXRSdDGCm4iAjXiS/Studdy-Buddy--6-team?node-id=3005-8985) · [UI Kit](https://www.figma.com/design/bEO3fwdXRSdDGCm4iAjXiS/Studdy-Buddy--6-team?node-id=10500-13582) · [GitHub Actions](https://github.com/OfficeKlerk/kursach/actions)

## Структура монорепозитория

| Путь | Содержимое |
| --- | --- |
| `src/backend/`, `tests/backend/` | [Сервер](docs/architecture.md), миграции EF Core, интеграционные тесты |
| `ios/` | [Клиент SwiftUI и границы модулей](docs/adr/002-ios.md), конфигурации Xcode |
| `contracts/openapi.yaml` | [Общий контракт](contracts/openapi.yaml). Реализованные операции помечены `x-implemented: true` |
| `scripts/`, `tools/ContractSmoke/` | Проверки для локального запуска и CI, генерация тестового клиента |

Работайте из корня репозитория. [Настройка окружений](docs/configuration.md) · [Правила изменений](CONTRIBUTING.md). При изменении API обновляйте контракт и серверные тесты в одном PR. Не редактируйте сгенерированные Swift-типы вручную.

## Быстрый запуск сервера через Docker Compose

Нужен Docker с Compose v2. В корне проекта один раз создайте локальный `.env` (Bash, OpenSSL). Если он уже существует, добавьте только недостающие переменные из `.env.example`. Пароль PostgreSQL задаётся при первой инициализации тома.

```bash
(umask 077; set -C; printf 'POSTGRES_PASSWORD=%s\nJwt__Key=%s\n' "$(openssl rand -hex 24)" "$(openssl rand -hex 32)" > .env)
docker compose up -d --build api
docker compose ps -a
curl --retry 10 --retry-connrefused http://127.0.0.1:5080/health/ready
```

Compose ждёт PostgreSQL 16, запускает `migrate` и после успешного выхода с кодом 0 поднимает API. Откройте [Swagger UI](http://127.0.0.1:5080/swagger/) или [справочник](http://127.0.0.1:5080/api/v1/study-modes). Порты привязаны к loopback, для изменения задайте `STUDDY_DB_PORT` и `STUDDY_API_PORT` в `.env`. Для отладки используйте `docker compose logs migrate api`, для остановки — `docker compose down`. Данные БД и файлы сохраняются в именованных томах. Для симулятора с локальным HTTPS можно оставить только `docker compose up -d db` и запустить API на Mac по инструкции ниже с `Port=55432` и паролем из `.env`.

`bash scripts/test-compose.sh` создаёт отдельный проект на случайных портах, проверяет повторную миграцию, готовность, Swagger и обе страницы справочника, потом удаляет только его тестовые ресурсы. Нужны Bash, OpenSSL, curl и jq.

## Запуск сервера с нуля

Понадобятся Git, .NET SDK 10, запущенный PostgreSQL 16 и его утилиты `createuser` и `createdb` в PATH. Для установки зависимостей нужен доступ к NuGet. Docker для этого способа запуска не требуется.

### 1. Получить проект

```sh
git clone https://github.com/OfficeKlerk/kursach.git
cd kursach
dotnet --list-sdks
dotnet tool restore
dotnet build
```

В списке SDK должна быть версия 10.0.x. Локальный инструмент EF Core закреплён в `.config/dotnet-tools.json`. Все следующие команды выполняются из корня репозитория.

### 2. Подготовить PostgreSQL

Один раз создайте локальную роль и две пустые базы. Замените `postgres` на имя администратора вашей установки, если оно отличается. Если роль или базы уже созданы, пропустите соответствующие команды.

```sh
createuser -h 127.0.0.1 -U postgres --pwprompt studdy
createdb -h 127.0.0.1 -U postgres -O studdy studdy
createdb -h 127.0.0.1 -U postgres -O studdy studdy_test
```

Для роли `studdy` задайте отдельный случайный пароль из латинских букв и цифр. Примеры ниже рассчитаны на такой пароль и порт 5432. Тесты создают и удаляют собственные схемы в `studdy_test`. Не используйте для них рабочую базу.

### 3. Настроить терминал

Выберите один блок. Переменные действуют в текущем сеансе. После открытия нового терминала повторите этот шаг. Для запуска API обязательны ключ JWT и доступный на запись каталог хранилища.

**macOS или Linux, Bash** (на macOS сначала выполните `bash`)

```bash
read -rsp 'Пароль роли studdy: ' DB_PASS
echo
export ConnectionStrings__StuddyBuddy="Host=127.0.0.1;Database=studdy;Username=studdy;Password=$DB_PASS"
export STUDDY_TEST_DB="Host=127.0.0.1;Database=studdy_test;Username=studdy;Password=$DB_PASS"
unset DB_PASS
export ASPNETCORE_ENVIRONMENT=Development
export Jwt__Key="$(openssl rand -hex 32)"
export Storage__Root="$HOME/.studdy-buddy/storage"
mkdir -p "$Storage__Root"
```

**Windows, PowerShell 7.2+**

```powershell
$dbPass = Read-Host 'Пароль роли studdy' -MaskInput
$env:ConnectionStrings__StuddyBuddy = "Host=127.0.0.1;Database=studdy;Username=studdy;Password=$dbPass"
$env:STUDDY_TEST_DB = "Host=127.0.0.1;Database=studdy_test;Username=studdy;Password=$dbPass"
Remove-Variable dbPass
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:Jwt__Key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$env:Storage__Root = Join-Path $HOME '.studdy-buddy/storage'
New-Item -ItemType Directory -Force $env:Storage__Root | Out-Null
```

Сервер читает переменные окружения напрямую. Файл `.env` автоматически не загружается. Не публикуйте пароли, токены и строки подключения. [Шаблоны настроек и инструкция SB-20](https://github.com/OfficeKlerk/kursach/pull/6).

### 4. Применить миграции, проверить и запустить

```sh
dotnet ef database update --project src/backend
dotnet test
dotnet run --project src/backend --urls http://127.0.0.1:5081
```

Оставьте процесс запущенным. Во втором терминале выполните команды ниже. В Windows используйте `curl.exe`. Для остановки сервера нажмите Ctrl+C в первом терминале.

```sh
curl -i http://127.0.0.1:5081/health
curl -i http://127.0.0.1:5081/api/v1/study-modes
```

Оба запроса должны вернуть HTTP 200. Первый возвращает `{"status":"ok"}`, второй содержит режимы `exchange` и `together`.

| Симптом | Что проверить |
|---|---|
| Не найден dotnet-ef | Выполните `dotnet tool restore` из каталога с `StuddyBuddy.slnx` |
| Ошибка подключения | Сверьте порт, роль, пароль и имя базы в том же терминале, где запущен сервер |
| Тесты не создают схемы | Проверьте `STUDDY_TEST_DB` и право роли создавать схемы в тестовой базе |
| `/health` возвращает 503 | Проверьте доступность PostgreSQL, миграции и наличие начальных данных. С SB-10 также проверьте доступ на запись в `Storage__Root` |

### Swagger UI и сверка контракта

При `ASPNETCORE_ENVIRONMENT=Development` откройте `/swagger/index.html` по адресу работающего API. В списке по умолчанию доступны реализованные операции (`/swagger/v1/swagger.json`), второй пункт списка показывает полный проект контракта (`/swagger/v1/contract.json`). Для запросов используется текущий адрес сервера. В Production эти пути возвращают 404.

Источник для Swift и Swagger один: `contracts/openapi.yaml`. После добавления публичного маршрута пометьте операцию `x-implemented: true`, задайте то же имя через `WithName` и пересоберите сервер. `dotnet test` сопоставляет метод, путь и идентификатор с таблицей маршрутов Production и проверяет статусы, формат и поля реальных ответов. Демонстрационные обработчики доступны только в Development.

### Дополнительные проверки по версии сервера

Проверьте пагинацию, обработку ошибок и доступность зависимостей:

- [SB-9, PR #3](https://github.com/OfficeKlerk/kursach/pull/3) — `GET /api/v1/study-modes?limit=1` возвращает `items` и `nextCursor`. Передайте курсор в следующем запросе как `cursor`. При `limit=0` ожидается 400 с `errors.limit`. В Development запрос `GET /api/v1/demo/00000000-0000-0000-0000-000000000001` без токена возвращает 401.
- [SB-10, PR #5](https://github.com/OfficeKlerk/kursach/pull/5) — `GET /health/live` проверяет процесс, `GET /health/ready` и `GET /health` проверяют базу и файловое хранилище. При отказе зависимости ожидаются 200 для live и 503 для ready. Проверяйте отказы только в изолированном окружении.

## iOS и OpenAPI

[Архитектура iOS](https://github.com/OfficeKlerk/kursach/pull/2) · [Контракт API](https://github.com/OfficeKlerk/kursach/pull/4)

**Проверка Swift-клиента без приложения.** На Mac с Node.js 22, Swift 6 и Xcode 16+ выполните:

```bash
npx --yes @redocly/cli@2.12.0 lint contracts/openapi.yaml --extends minimal
bash scripts/check-contract.sh
```

Скрипт собирает пакет во временном каталоге и проверяет сгенерированный клиент. Работающий сервер для этого не нужен.

**Запуск приложения на Mac.** Откройте `ios/StuddyBuddy.xcodeproj`. Общая схема `StuddyBuddy` содержит приложение и тесты. SwiftPM подключает 11 локальных модулей из `ios/Packages/StuddyBuddyKit`. Отдельный запуск тестов пакета: `swift test --package-path ios/Packages/StuddyBuddyKit`.

1. Установите Xcode 16+ с симулятором iPhone под iOS 17+ и SwiftLint. Выберите Xcode в настройках Command Line Tools.
2. Подготовьте локальный HTTPS на том же Mac через `dotnet dev-certs https --trust`. Для симулятора проверьте доверие к сертификату отдельно. Запустите Mailpit, задайте SMTP и включите API по [инструкции входа](docs/access.md). Коды приходят в [тестовый почтовый ящик](http://127.0.0.1:8025).
3. Выберите симулятор и нажмите Run. В Debug приложение берёт адрес `https://localhost:7081/api/v1` из `ios/Config/Debug.xcconfig`. После запуска приложение проверит сессию в Keychain. Новый пользователь увидит приветствие. После входа откроется анкета или главная с последней заявкой. Если сеть недоступна при загрузке профиля, нажмите «Повторить».
4. Для проверки через терминал выполните `bash scripts/test-ios.sh`. Если имя общей схемы отличается от имени проекта, передайте его через `IOS_SCHEME`. Результат включает SwiftLint, сборку и тесты на симуляторе.

### Как проверить вход, профиль и подбор

![Приветствие, анкета, выбор режима и обмен знаниями](docs/ios-overview.png)

На иллюстрации показаны экраны SwiftUI, отрисованные в macOS на вымышленных данных. [Исходный макет](https://www.figma.com/design/bEO3fwdXRSdDGCm4iAjXiS/Studdy-Buddy--6-team?node-id=3005-8985).

1. Создайте тестовый аккаунт, введите код из письма и заполните четыре шага анкеты. Имя и место учёбы обязательны. Добавьте Telegram, фото и PDF. Закройте приложение, запустите снова и откройте «Профиль». Проверьте сохранённые данные. Карандаш открывает редактор, шестерёнка — смену пароля и выход.
2. Создайте заявку «Учиться вместе», проверьте предпросмотр и нажмите «Найти напарника». Для изменения откройте текущую заявку на главной, измените описание и повторите поиск. Для смены режима нажмите «Сменить режим» в форме заявки.
3. Под вторым аккаунтом заполните анкету и выберите тот же предмет. В «Обмене знаниями» подберите встречные предметы, например Python за SQL и SQL за Python. Примеры запросов и правила видимости описаны [в справке API](docs/profile.md).
4. Выберите «Интересно» только у одного участника. Убедитесь, что контакты ещё скрыты. После ответного выбора обновите «Мэтчи» на первом устройстве. Участники видят Telegram друг друга, если он заполнен. Почта, точная дата рождения и PDF остаются приватными.
5. Выйдите, нажмите «Войти» и «Забыли пароль?». Получите новый код, смените пароль и войдите повторно. Старый пароль и прежние сессии должны перестать работать.

[Сквозной тест с двумя пользователями](tools/BuddySmoke/README.md) запускает настоящий Swift-клиент, API, PostgreSQL и локальный SMTP без изменения настроек доверия устройства. Операции по почте доступны в этой сборке. Настройки внешних провайдеров описаны в [SB-43](docs/registrations.md). Приложение показывает вкладки «Мэтчи», «Главная» и «Профиль». Для связи после мэтча используется Telegram.

**Общий стенд.** Подтверждённого URL в репозитории пока нет. После развёртывания укажите HTTPS-адрес API с префиксом `/api/v1` в `ios/Config/Staging.local.xcconfig` по образцу SB-20. На физическом iPhone localhost указывает на сам телефон.

## Ревью и CI

[Правила разработки](https://github.com/OfficeKlerk/kursach/pull/1) · [Проверка секретов](https://github.com/OfficeKlerk/kursach/pull/6) · [Сборка и тесты](https://github.com/OfficeKlerk/kursach/pull/7)

Для слияния в `master` нужны одобрение второго участника, закрытые обсуждения и успешные проверки `gitleaks` и `sprint-gate`. CI выбирает задания по изменённым файлам. При правке только README сборка сервера, симулятор и генерация клиента могут быть пропущены.

При проверке инструкции с чистого клона укажите в PR версию коммита, ОС, результат `dotnet test`, ответы двух базовых маршрутов и результат запуска iOS, если проект доступен. Для неудачного шага приложите команду и текст ошибки без секретов.
