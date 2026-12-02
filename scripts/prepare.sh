#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || brew install xcodegen
mkdir -p Vendor
if [[ ! -d Vendor/llama.xcframework ]]; then
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  curl --fail --location --retry 3 'https://github.com/ggml-org/llama.cpp/releases/download/b5046/llama-b5046-xcframework.zip' -o "$tmp/llama.zip"
  ditto -x -k "$tmp/llama.zip" "$tmp/unpacked"
  framework="$(find "$tmp/unpacked" -type d -name llama.xcframework -print -quit)"
  [[ -n "$framework" ]] || { echo 'Missing llama.xcframework' >&2; exit 1; }
  mv "$framework" Vendor/llama.xcframework
fi
xcodegen generate --spec project.yml
