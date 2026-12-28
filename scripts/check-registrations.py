"""Check resolved Xcode settings against one server environment without logging values."""
import json
import os
import re
import sys
from urllib.parse import urlsplit


def issues(settings, env):
    errors = []
    for client, server in [("APPLE_CLIENT_ID", "Apple__ClientId"),
                           ("YANDEX_CLIENT_ID", "Yandex__ClientId"),
                           ("VK_CLIENT_ID", "Vk__ClientId")]:
        value = settings.get(client, "").strip()
        if not value or value != env.get(server, "").strip():
            errors.append(f"{client} и {server}: заполните одинаковым ID")
    if not settings.get("PRODUCT_BUNDLE_IDENTIFIER") or (
        settings.get("APPLE_CLIENT_ID") != settings.get("PRODUCT_BUNDLE_IDENTIFIER")
    ):
        errors.append("Для нативного входа Apple сверьте Client ID с Bundle ID")
    try:
        url = urlsplit(settings.get("API_BASE_URL", ""))
        host = url.hostname or ""
        valid = (url.scheme == "https" and "." in host and not host.endswith((".invalid", ".localhost"))
                 and host != "127.0.0.1" and url.path == "/api/v1" and not url.username
                 and not url.password and not url.query and not url.fragment and url.port != 0)
    except ValueError:
        valid = False
    if not valid:
        errors.append("API_BASE_URL: нужен HTTPS-адрес стенда с путём /api/v1")
    for key in ("Apple__TeamId", "Apple__KeyId", "Apple__PrivateKey", "Smtp__Host", "Smtp__User", "Smtp__Password"):
        if not env.get(key, "").strip():
            errors.append(f"{key}: отсутствует")
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", env.get("Smtp__From", "")):
        errors.append("Smtp__From: нужен адрес отправителя")
    port = env.get("Smtp__Port", "")
    if not re.fullmatch(r"[0-9]{1,5}", port) or not 1 <= int(port) <= 65535:
        errors.append("Smtp__Port: нужен номер TCP-порта")
    return errors


def main():
    try:
        targets = json.load(sys.stdin)
        settings = next(item["buildSettings"] for item in targets if item["target"] == "StuddyBuddy")
    except (ValueError, KeyError, TypeError, StopIteration):
        sys.exit("Ожидается JSON от xcodebuild -showBuildSettings для StuddyBuddy")
    errors = issues(settings, os.environ)
    if errors:
        sys.exit("\n".join(errors))
    print("Параметры заполнены, публичные ID совпадают. Сетевые запросы не выполнялись.")


if __name__ == "__main__":
    main()
