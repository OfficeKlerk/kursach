#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
target=$(mktemp -d)
trap 'rm -rf -- "$target"' EXIT
cp -R tools/ContractSmoke/{Package.swift,Sources,Tests} "$target/"
if [[ -f tools/ContractSmoke/Package.resolved ]]; then
  cp tools/ContractSmoke/Package.resolved "$target/"
fi
cp contracts/openapi.yaml "$target/Sources/ContractSmoke/"
swift test --package-path "$target"
