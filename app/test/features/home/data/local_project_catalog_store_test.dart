import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_project_catalog_store.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';

void main() {
  test('loads imported projects with available path status', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-status-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final projectDir = await Directory('${tempDir.path}/billing').create();
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    await store.save([
      ProjectSummary(
        id: 'project_billing',
        name: 'Billing Service',
        path: projectDir.path,
        status: 'imported',
        pendingCount: 0,
      ),
    ]);

    final projects = await store.loadWithPathStatus();

    expect(projects.single.status, LocalProjectCatalogStore.statusAvailable);
  });

  test('loads imported projects with missing path status', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-status-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final projectDir = await Directory('${tempDir.path}/billing').create();
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    await store.save([
      ProjectSummary(
        id: 'project_billing',
        name: 'Billing Service',
        path: projectDir.path,
        status: 'imported',
        pendingCount: 0,
      ),
    ]);
    await projectDir.delete();

    final projects = await store.loadWithPathStatus();

    expect(projects.single.status, LocalProjectCatalogStore.statusMissing);
  });

  test('loads imported projects with moved path status', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-status-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final parentDir = await Directory('${tempDir.path}/workspaces').create();
    final projectDir = await Directory('${parentDir.path}/billing').create();
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    await store.save([
      ProjectSummary(
        id: 'project_billing',
        name: 'Billing Service',
        path: projectDir.path,
        status: 'imported',
        pendingCount: 0,
      ),
    ]);
    await parentDir.delete(recursive: true);

    final projects = await store.loadWithPathStatus();

    expect(projects.single.status, LocalProjectCatalogStore.statusMoved);
  });

  test('loads imported projects with unavailable path status', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-status-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    await store.save(const [
      ProjectSummary(
        id: 'project_billing',
        name: 'Billing Service',
        path: '\u0000',
        status: 'imported',
        pendingCount: 0,
      ),
    ]);

    final projects = await store.loadWithPathStatus();

    expect(projects.single.status, LocalProjectCatalogStore.statusUnavailable);
  });

  test('removes project by id without touching other catalog entries',
      () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-remove-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    const billing = ProjectSummary(
      id: 'project_billing',
      name: 'Billing Service',
      path: '/Users/name/projects/billing',
      status: 'imported',
      pendingCount: 2,
    );
    const retail = ProjectSummary(
      id: 'project_retail',
      name: 'Retail Dashboard',
      path: '/Users/name/projects/retail',
      status: 'imported',
      pendingCount: 1,
    );
    await store.save(const [billing, retail]);

    final projects = await store.removeById('project_billing');

    expect(projects, const [retail]);
    expect(await store.load(), const [retail]);
  });

  test('relinks project by preserving existing id and replacing local path',
      () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-project-relink-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final replacementDir =
        await Directory('${tempDir.path}/billing-v2').create();
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    const existing = ProjectSummary(
      id: 'project_billing',
      name: 'Billing Service',
      path: '/Users/name/projects/billing',
      status: LocalProjectCatalogStore.statusMissing,
      pendingCount: 3,
    );
    final replacement = ProjectSummary(
      id: 'project_generated_from_import',
      name: 'billing-v2',
      path: replacementDir.path,
      status: LocalProjectCatalogStore.statusAvailable,
      pendingCount: 0,
    );
    await store.save(const [existing]);

    final projects = await store.relinkProject(existing, replacement);

    expect(projects, hasLength(1));
    expect(projects.single.id, existing.id);
    expect(projects.single.name, replacement.name);
    expect(projects.single.path, replacement.path);
    expect(projects.single.status, replacement.status);
    expect(projects.single.pendingCount, existing.pendingCount);
    expect((await store.load()).single.id, existing.id);
  });
}
