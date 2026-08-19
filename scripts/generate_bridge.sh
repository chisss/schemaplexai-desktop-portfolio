#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  echo "flutter_rust_bridge_codegen is not installed or not on PATH"
  echo "Install it with: cargo install flutter_rust_bridge_codegen"
  exit 1
fi

cd "$ROOT/app"
flutter_rust_bridge_codegen generate

echo "Flutter/Rust bridge code generated."

