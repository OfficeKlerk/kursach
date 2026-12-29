# SB-43 · Регистрация приложения и почты

В Xcode задан рабочий Bundle ID `io.github.officeklerk.studdybuddy`. Он не подтверждает регистрацию у Apple. До создания приложений согласуйте с владельцем команды этот идентификатор, домен API и адрес отправителя. Если идентификатор занят, измените `STUDDY_BUNDLE_ID` для нужной конфигурации и у всех трёх провайдеров до выдачи ключей.

| Сервис | Что делает владелец проекта | Что проверить |
| --- | --- | --- |
| [Apple Developer](https://developer.apple.com/help/account/identifiers/register-an-app-id/) | Создаёт явный App ID для iOS, включает Sign in with Apple, создаёт ключ для серверного обмена кода. | Для нативного входа `APPLE_CLIENT_ID` и `Apple__ClientId` равны Bundle ID. `Apple__TeamId`, `Apple__KeyId` и `Apple__PrivateKey` доступны серверу. Ключ APNs хранится отдельно. |
| [Яндекс ID](https://www.yandex.ru/dev/id/doc/en/mobileauthsdk/ios/sdk-ios-main) | Создаёт приложение для iOS, указывает App ID Prefix и Bundle ID из Apple Developer, оформляет доступ к необходимым данным. | `YANDEX_CLIENT_ID` и `Yandex__ClientId` совпадают с выданным идентификатором приложения. |
| [VK ID](https://github.com/VKCOM/vkid-ios-sdk) | Добавляет платформу iOS с тем же Bundle ID в кабинете VK ID, сохраняет ID приложения. | `VK_CLIENT_ID` и `Vk__ClientId` совпадают. Настройки мобильного SDK берутся из его документации, серверный секрет не подставляется в iOS. |
| Домен | Подключает командный домен, делегирует DNS и создаёт запись для API по адресу развёртывания. | После развёртывания стенда `GET /health/ready` по HTTPS возвращает 200 с `status: ok`. Сертификат действителен для выбранного имени. |
| Почта | Подтверждает домен отправителя у почтового провайдера, публикует его записи SPF и DKIM, создаёт учётную запись SMTP. | Заданы `Smtp__From`, `Smtp__Host`, `Smtp__Port`, `Smtp__User`, `Smtp__Password`. Отправитель подтверждён и контрольное письмо доставлено на тестовый адрес. |

## Подключить одну среду

В `ios/Config/Staging.local.xcconfig` укажите публичные значения, выданные для стенда. Пример ниже демонстрирует синтаксис Xcode, `example.org` замените на домен проекта. Для `Release` используйте отдельный `Release.local.xcconfig`.

```xcconfig
API_BASE_URL = https:/$()/api.example.org/api/v1
APPLE_CLIENT_ID = $(STUDDY_BUNDLE_ID)
YANDEX_CLIENT_ID =
VK_CLIENT_ID =
```

Параметры сервера перечислены в [`.env.example`](../.env.example). Перед проверкой передайте их в окружение текущего процесса из хранилища секретов. Не добавляйте файлы ключей, пароли и значения конфигурации стенда в Git или в описание PR. `Yandex__ClientSecret` и `Vk__ClientSecret` нужны только при выборе серверного сценария, требующего этих секретов.

Из корня проекта на Mac с Xcode и Python 3 выполните:

```bash
xcodebuild -project ios/StuddyBuddy.xcodeproj -target StuddyBuddy \
  -configuration Staging -showBuildSettings -json | python3 scripts/check-registrations.py
```

Скрипт сверяет развёрнутые Xcode значения с серверными, проверяет адрес, порт и наличие настроек, выводит только имена проблемных параметров. Он не обращается к провайдерам. Для закрытия задачи отдельно зафиксируйте в Jira подтверждение регистрации у каждого провайдера, владения доменом и доставки письма. Для проверки входа после подключения SDK используйте `/api/v1/auth/oauth/{provider}` из [контракта](../contracts/openapi.yaml).
