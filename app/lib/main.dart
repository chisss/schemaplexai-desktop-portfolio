import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/generated/rust/frb_generated.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  NativeDesktopClient client = const BridgeNativeDesktopClient();
  try {
    await RustLib.init(externalLibrary: _bundledRustLibrary());
  } catch (error, stackTrace) {
    debugPrint('Rust bridge init failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    client = const SampleNativeDesktopClient();
  }

  runApp(SchemaPlexDesktopApp(client: client));
}

ExternalLibrary? _bundledRustLibrary() {
  if (!Platform.isMacOS) {
    return null;
  }

  // macOS 通过 Runner 的 @rpath 查找 Contents/Frameworks 内的本地 framework。
  return ExternalLibrary.open(
    'schemaplexai_desktop_native.framework/schemaplexai_desktop_native',
  );
}
