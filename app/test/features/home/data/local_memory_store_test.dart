import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_memory_store.dart';

void main() {
  test('saves loads and promotes project conversation memory', () async {
    final (tempDir, store) = await _createStore();
    final entry = LocalMemoryEntry.projectConversation(
      projectId: 'project_billing',
      projectName: 'Billing Service',
      conversationId: 'conv_refactor_order_api',
      conversationTitle: 'Refactor order API',
      createdAt: '2026-05-30T16:00:00+08:00',
    );

    await store.save([entry]);

    expect(await store.load(), [entry]);
    expect(await store.promote(entry), [entry]);
    expect(await store.promote(entry), [entry]);
    expect(
      (await store.listProjectMemories('project_billing')).single.content,
      contains('Refactor order API'),
    );
    expect(
      await File('${tempDir.path}/memory.json').readAsString(),
      contains('"USER_PROJECT"'),
    );
  });

  test('updates memory content by id and preserves metadata', () async {
    final (_, store) = await _createStore();
    final entry = _billingMemory(
      contentTitle: 'Refactor order API',
      createdAt: '2026-06-02T09:00:00+08:00',
    );
    await store.save([entry]);

    final updated = await store.updateContent(
      entry.id,
      '  Prefer deterministic tests.  ',
    );

    final memory = updated.single;
    expect(memory.content, 'Prefer deterministic tests.');
    expect(memory.id, entry.id);
    expect(memory.projectId, entry.projectId);
    expect(memory.projectName, entry.projectName);
    expect(memory.conversationId, entry.conversationId);
    expect(memory.scope, entry.scope);
    expect(memory.kind, entry.kind);
    expect(memory.sourceType, entry.sourceType);
    expect(memory.status, entry.status);
    expect(memory.sensitivity, entry.sensitivity);
    expect(memory.pinned, entry.pinned);
    expect(memory.createdAt, entry.createdAt);
    expect((await store.load()).single.content, 'Prefer deterministic tests.');
  });

  test('rejects empty memory content updates', () async {
    final (_, store) = await _createStore();
    final entry = _billingMemory(contentTitle: 'Refactor order API');
    await store.save([entry]);

    await expectLater(
      store.updateContent(entry.id, '   '),
      throwsA(isA<ArgumentError>()),
    );
    expect(await store.load(), [entry]);
  });

  test('deletes memory by id and keeps other rows', () async {
    final (_, store) = await _createStore();
    final billingEntry = _billingMemory(contentTitle: 'Refactor order API');
    final qaEntry = _qaMemory(contentTitle: 'Browser smoke checks');
    await store.save([billingEntry, qaEntry]);

    final remaining = await store.deleteById(billingEntry.id);

    expect(remaining, [qaEntry]);
    expect(await store.load(), [qaEntry]);
  });

  test('searches project memories case-insensitively', () async {
    final (_, store) = await _createStore();
    final deterministicEntry = _billingMemory(
      contentTitle: 'Prefer deterministic tests',
    );
    final fixtureEntry = _billingMemory(
      conversationId: 'conv_use_local_fixtures',
      contentTitle: 'Use local fixtures',
    );
    final qaEntry = _qaMemory(contentTitle: 'Browser smoke checks');
    await store.save([deterministicEntry, fixtureEntry, qaEntry]);

    expect(
      await store.searchProjectMemories('project_billing', 'DETERMINISTIC'),
      [deterministicEntry],
    );
    expect(
      await store.searchProjectMemories('project_billing', 'episodic_summary'),
      [deterministicEntry, fixtureEntry],
    );
    expect(
      await store.searchProjectMemories('project_billing', ''),
      [deterministicEntry, fixtureEntry],
    );
  });
}

Future<(Directory, LocalMemoryStore)> _createStore() async {
  final tempDir =
      await Directory.systemTemp.createTemp('schemaplex-local-memory-');
  addTearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });
  return (tempDir, LocalMemoryStore(filePath: '${tempDir.path}/memory.json'));
}

LocalMemoryEntry _billingMemory({
  String conversationId = 'conv_refactor_order_api',
  required String contentTitle,
  String createdAt = '2026-06-02T09:00:00+08:00',
}) {
  return LocalMemoryEntry.projectConversation(
    projectId: 'project_billing',
    projectName: 'Billing Service',
    conversationId: conversationId,
    conversationTitle: contentTitle,
    createdAt: createdAt,
  );
}

LocalMemoryEntry _qaMemory({
  required String contentTitle,
  String createdAt = '2026-06-02T09:30:00+08:00',
}) {
  return LocalMemoryEntry.projectConversation(
    projectId: 'project_qa',
    projectName: 'QA Automation',
    conversationId: 'conv_browser_smoke',
    conversationTitle: contentTitle,
    createdAt: createdAt,
  );
}
