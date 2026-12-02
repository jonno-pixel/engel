#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -frontend -parse $(find Sources -name '*.swift' | sort)
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
swiftc Sources/App/Domain.swift Tests/DomainTests.swift -o "$tmp/domain-tests"
"$tmp/domain-tests"
bash -n scripts/prepare.sh
