#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project=ios/StuddyBuddy.xcodeproj
if [[ ! -d "$project" ]]; then
  echo 'SB-13: отсутствует Xcode-проект в ios/. Проверка приложения невозможна.' >&2
  exit 1
fi
scheme=${IOS_SCHEME:-$(basename "$project" .xcodeproj)}
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
print(next(d["udid"] for r,ds in json.load(sys.stdin)["devices"].items() if ".iOS-" in r for d in ds if d["name"].startswith("iPhone")))')
swiftlint lint --strict ios/App ios/Tests ios/Packages/StuddyBuddyKit/{Sources,Tests}
swift test --package-path ios/Packages/StuddyBuddyKit
xcodebuild -project "$project" -scheme "$scheme" -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath "${RUNNER_TEMP:-$(mktemp -d)}/StuddyBuddy.xcresult" build test
