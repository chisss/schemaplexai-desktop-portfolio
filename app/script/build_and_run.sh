#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="schemaplexai_desktop"
PROJECT_NAME="SchemaPlexAI Desktop"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_BIN="${FLUTTER_BIN:-/Users/sunwei/Tool/flutter/bin/flutter}"
BUILD_CONFIGURATION="${BUILD_CONFIGURATION:-Debug}"
BUILD_FLAG="--debug"

if [[ "$BUILD_CONFIGURATION" == "Release" ]]; then
  BUILD_FLAG=""
fi

if [[ ! -x "$FLUTTER_BIN" ]]; then
  FLUTTER_BIN="$(command -v flutter)"
fi

APP_BUNDLE="$ROOT_DIR/build/macos/Build/Products/$BUILD_CONFIGURATION/$APP_NAME.app"

stop_app() {
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
}

build_app() {
  cd "$ROOT_DIR"
  "$FLUTTER_BIN" build macos $BUILD_FLAG
}

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

activate_app() {
  local bundle_id
  bundle_id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || true)"
  if [[ -n "$bundle_id" ]]; then
    /usr/bin/osascript -e "tell application id \"$bundle_id\" to activate" >/dev/null 2>&1 || true
  fi
}

has_visible_window() {
  local pid="$1"
  /usr/bin/swift - "$pid" <<'SWIFT'
import CoreGraphics
import Darwin
import Foundation

let pid = Int(CommandLine.arguments[1])!
let options = CGWindowListOption(arrayLiteral: .optionOnScreenOnly, .excludeDesktopElements)
let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
let hasVisibleAppWindow = windows.contains { window in
  guard
    let ownerPid = window[kCGWindowOwnerPID as String] as? Int,
    let layer = window[kCGWindowLayer as String] as? Int,
    let alpha = window[kCGWindowAlpha as String] as? Double
  else {
    return false
  }
  return ownerPid == pid && layer == 0 && alpha > 0
}

if !hasVisibleAppWindow {
  fputs("SchemaPlexAI Desktop has no visible on-screen app window.\\n", stderr)
  exit(2)
}
SWIFT
}

verify_app() {
  local pid

  for _ in {1..15}; do
    pid="$(pgrep -x "$APP_NAME" | head -n 1 || true)"
    if [[ -n "$pid" ]] && has_visible_window "$pid"; then
      return 0
    fi
    sleep 1
  done

  if [[ -z "${pid:-}" ]]; then
    printf '%s process is not running.\n' "$PROJECT_NAME" >&2
    return 1
  fi

  printf '%s process is running, but no visible app window was detected.\n' "$PROJECT_NAME" >&2
  return 2
}

usage() {
  printf 'usage: %s [run|--logs|--verify|--release]\n' "$0" >&2
}

case "$MODE" in
  run)
    stop_app
    build_app
    open_app
    activate_app
    ;;
  --logs|logs)
    stop_app
    build_app
    open_app
    activate_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --verify|verify)
    stop_app
    build_app
    open_app
    activate_app
    verify_app
    printf '%s is running with a visible app window.\n' "$PROJECT_NAME"
    ;;
  --release|release)
    BUILD_CONFIGURATION="Release"
    BUILD_FLAG=""
    APP_BUNDLE="$ROOT_DIR/build/macos/Build/Products/$BUILD_CONFIGURATION/$APP_NAME.app"
    stop_app
    build_app
    open_app
    activate_app
    ;;
  *)
    usage
    exit 2
    ;;
esac
