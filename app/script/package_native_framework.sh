#!/usr/bin/env bash
set -euo pipefail

# 企业客户端默认仅连接 Server；旧原生桥保留为显式兼容构建选项。
if [[ "${SCHEMAPLEX_LEGACY_NATIVE:-0}" != "1" ]]; then
  echo "Enterprise Desktop: legacy native framework is disabled"
  exit 0
fi

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT_DIR="$(cd "$APP_DIR/.." && pwd)"
NATIVE_DIR="$ROOT_DIR/native"
FRAMEWORK_NAME="schemaplexai_desktop_native.framework"
FRAMEWORK_VERSION="A"
LIB_STEM="schemaplexai_desktop_native"
CONFIGURATION="${CONFIGURATION:-Debug}"

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo is not installed or not on PATH"
  exit 1
fi

SIGN_IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:-${CODE_SIGN_IDENTITY:--}}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="-"
fi

CODESIGN_TIMESTAMP=(--timestamp=none)
if [[ "$CONFIGURATION" == "Release" && "$SIGN_IDENTITY" != "-" ]]; then
  CODESIGN_TIMESTAMP=(--timestamp)
fi

if [[ "$CONFIGURATION" == "Release" ]]; then
  CARGO_PROFILE="release"
  cd "$NATIVE_DIR"
  cargo build --release
else
  CARGO_PROFILE="debug"
  cd "$NATIVE_DIR"
  cargo build
fi

LIB_PATH="$NATIVE_DIR/target/$CARGO_PROFILE/lib${LIB_STEM}.dylib"
if [[ ! -f "$LIB_PATH" ]]; then
  echo "Expected native library was not found: $LIB_PATH"
  exit 1
fi

if [[ -z "${TARGET_BUILD_DIR:-}" || -z "${FRAMEWORKS_FOLDER_PATH:-}" ]]; then
  echo "TARGET_BUILD_DIR and FRAMEWORKS_FOLDER_PATH are required for ACTION=${ACTION:-unknown} CONFIGURATION=$CONFIGURATION"
  exit 1
fi

FRAMEWORK_DIR="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/$FRAMEWORK_NAME"
VERSION_DIR="$FRAMEWORK_DIR/Versions/$FRAMEWORK_VERSION"
RESOURCES_DIR="$VERSION_DIR/Resources"
FRAMEWORK_EXECUTABLE="$VERSION_DIR/$LIB_STEM"
rm -rf "$FRAMEWORK_DIR"
mkdir -p "$RESOURCES_DIR"
cp "$LIB_PATH" "$FRAMEWORK_EXECUTABLE"

/usr/bin/install_name_tool -id \
  "@rpath/$FRAMEWORK_NAME/Versions/$FRAMEWORK_VERSION/$LIB_STEM" \
  "$FRAMEWORK_EXECUTABLE"

cat > "$RESOURCES_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>$LIB_STEM</string>
  <key>CFBundleIdentifier</key>
  <string>com.schemaplexai.desktop.native</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$LIB_STEM</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
</dict>
</plist>
PLIST

ln -sfn "$FRAMEWORK_VERSION" "$FRAMEWORK_DIR/Versions/Current"
ln -sfn "Versions/Current/$LIB_STEM" "$FRAMEWORK_DIR/$LIB_STEM"
ln -sfn "Versions/Current/Resources" "$FRAMEWORK_DIR/Resources"

/usr/bin/codesign --force --sign "$SIGN_IDENTITY" "${CODESIGN_TIMESTAMP[@]}" \
  "$FRAMEWORK_DIR" >/dev/null

if [[ "${CODE_SIGNING_ALLOWED:-YES}" != "NO" &&
      -n "${CODESIGNING_FOLDER_PATH:-}" &&
      -d "$CODESIGNING_FOLDER_PATH" ]]; then
  /usr/bin/codesign --force --deep --sign "$SIGN_IDENTITY" \
    "${CODESIGN_TIMESTAMP[@]}" \
    "$CODESIGNING_FOLDER_PATH" >/dev/null
fi

echo "Packaged $FRAMEWORK_NAME for $CONFIGURATION at $FRAMEWORK_DIR"
