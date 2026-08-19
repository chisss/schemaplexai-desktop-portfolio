#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo is not installed or not on PATH"
  echo "Install Rust first, then run this script again."
  exit 1
fi

cd "$ROOT/native"
cargo build --release

case "$(uname -s)" in
  Darwin)
    LIB_NAME="libschemaplexai_desktop_native.dylib"
    ;;
  Linux)
    LIB_NAME="libschemaplexai_desktop_native.so"
    ;;
  MINGW* | MSYS* | CYGWIN*)
    LIB_NAME="schemaplexai_desktop_native.dll"
    ;;
  *)
    echo "Unsupported platform for native library verification: $(uname -s)"
    exit 1
    ;;
esac

if [ ! -f "target/release/$LIB_NAME" ]; then
  echo "Expected native library was not found: $ROOT/native/target/release/$LIB_NAME"
  exit 1
fi

echo "Native library built in $ROOT/native/target/release"
echo "$ROOT/native/target/release/$LIB_NAME"
