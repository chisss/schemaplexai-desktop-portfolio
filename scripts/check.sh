#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if command -v flutter >/dev/null 2>&1; then
  (cd "$ROOT/app" && flutter analyze && flutter test)
else
  echo "SKIP Flutter checks: flutter is not installed"
fi

if command -v cargo >/dev/null 2>&1; then
  (cd "$ROOT/native" && cargo fmt --check && cargo test)
else
  echo "SKIP Rust checks: cargo is not installed"
fi

if command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  echo "Bridge codegen is installed. Run ./scripts/generate_bridge.sh after Rust API changes."
else
  echo "SKIP bridge codegen check: flutter_rust_bridge_codegen is not installed"
fi
