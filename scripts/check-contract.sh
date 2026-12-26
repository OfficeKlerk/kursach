#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
target=$(mktemp -d)
cp -R tools/ContractSmoke/. "$target/"
cp contracts/openapi.yaml "$target/Sources/ContractSmoke/"
swift test --package-path "$target"
