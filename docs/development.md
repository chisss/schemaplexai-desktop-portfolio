# Development Guide

## Prerequisites

- Flutter with macOS and Windows desktop support
- Rust toolchain with Cargo
- Git

## Bootstrap

```bash
cd schemaplexai-desktop
./scripts/bootstrap.sh
```

The script creates missing Flutter desktop platform folders and fetches Rust
dependencies.

## Checks

```bash
cd schemaplexai-desktop
./scripts/check.sh
```

When Flutter or Cargo is not installed, the script reports the skipped checks
instead of pretending the project is verified.

## Current boundary

The app has generated `flutter_rust_bridge` bindings and
`BridgeNativeDesktopClient` calls the generated Rust API. The macOS Runner
build now packages the Rust dynamic library as
`schemaplexai_desktop_native.framework`, signs the local debug app bundle, and
initializes `RustLib` from that bundled framework. The app still falls back to
sample data if the framework is missing or fails to load.

## Generate Flutter/Rust bridge

```bash
cd schemaplexai-desktop
./scripts/generate_bridge.sh
```

The generated Dart output target is:

```text
app/lib/generated/rust
```

The Rust input is:

```text
native/src/api.rs
```

## Run Desktop App With Native Bridge

```bash
cd schemaplexai-desktop
./scripts/generate_bridge.sh
cd app
flutter run -d macos
```

`flutter run -d macos` invokes the Runner build phase that builds the Rust
native crate, copies the dylib into the macOS app bundle as a framework, and
re-signs the bundle for local debugging. The stable one-shot launch command is:

```bash
cd schemaplexai-desktop/app
./script/build_and_run.sh --verify
```

`flutter doctor` may still warn that no iOS Simulator runtimes are installed.
That warning does not block native macOS desktop builds when `xcode-select`
points at a full Xcode installation.
