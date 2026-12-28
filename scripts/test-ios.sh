#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project=$(find ios \( -name .build -o -name DerivedData \) -prune -o -name '*.xcodeproj' -print -quit)
if [[ -z "$project" ]]; then
  echo 'SB-13: отсутствует Xcode-проект в ios/. Проверка приложения невозможна.' >&2
  exit 1
fi
scheme=${IOS_SCHEME:-$(basename "$project" .xcodeproj)}
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
print(next(d["udid"] for r,ds in json.load(sys.stdin)["devices"].items() if ".iOS-" in r for d in ds if d["name"].startswith("iPhone")))')
swiftlint lint --strict ios
xcodebuild -project "$project" -scheme "$scheme" -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath "${RUNNER_TEMP:-$(mktemp -d)}/StuddyBuddy.xcresult" build test
