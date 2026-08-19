#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter is not installed or not on PATH"
  echo "Install Flutter first, then run this script again."
  exit 1
fi

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo is not installed or not on PATH"
  echo "Install Rust first, then run this script again."
  exit 1
fi

if ! command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  cargo install flutter_rust_bridge_codegen
fi

cd "$ROOT/app"
if [ ! -d "macos" ] || [ ! -d "windows" ]; then
  flutter create --platforms=macos,windows .
fi
flutter pub get

cd "$ROOT/native"
cargo fetch

echo "SchemaPlexAI Desktop bootstrap complete."
