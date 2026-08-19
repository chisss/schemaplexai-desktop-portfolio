import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';

void main() {
  test('defaults to balanced reasoning effort', () {
    expect(LocalSettingsPreferences.defaults().reasoningEffort, 'medium');
  });

  test('round trips reasoning effort preference', () async {
    final root = await Directory.systemTemp.createTemp('settings-store-');
    addTearDown(() => root.delete(recursive: true));
    final store = LocalSettingsStore(filePath: '${root.path}/settings.json');

    await store.save(
      const LocalSettingsPreferences(
        modelProvider: 'model-deepseek-coder',
        reasoningEffort: 'high',
        riskThreshold: 'Medium and above',
        inlineExecution: true,
        bridgeFallback: true,
        requireFileApproval: true,
        requireShellApproval: true,
        requireSqlApproval: true,
        enableIndexing: true,
        enableTelemetry: false,
        disabledModelIds: <String>{'model-gpt-41'},
      ),
    );

    final loaded = await store.load();

    expect(loaded.reasoningEffort, 'high');
    expect(loaded.modelProvider, 'model-deepseek-coder');
    expect(loaded.disabledModelIds, {'model-gpt-41'});
  });

  test('falls back to balanced when saved reasoning effort is invalid',
      () async {
    final root = await Directory.systemTemp.createTemp('settings-store-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/settings.json');
    await file.writeAsString('''
{
  "modelProvider": "model-gpt-41",
  "reasoningEffort": "hight"
}
''');
    final store = LocalSettingsStore(filePath: file.path);

    final loaded = await store.load();

    expect(loaded.reasoningEffort, 'medium');
  });
}
