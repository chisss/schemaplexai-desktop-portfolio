import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_approval_decision_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_memory_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_provider_execution_audit_package_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_project_catalog_store.dart';
import 'package:schemaplexai_desktop/features/home/home_screen.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';
import 'package:schemaplexai_desktop/features/settings/settings_screen.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

void main() {
  testWidgets('home screen shows loading before native data resolves',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: PendingNativeDesktopClient()),
      ),
    );

    expect(find.text('Loading workspace...'), findsOneWidget);
  });

  testWidgets('home screen confirms submitted prompt intent', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: MemoryProjectCatalogStore(),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      '  Run focused tests  ',
    );
    await tester.tap(find.text('Test'));
    await tester.pump();
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pump();

    expect(
      find.text('Test task staged for Billing Service: Run focused tests'),
      findsOneWidget,
    );
  });

  testWidgets('command center renders local prompt context preview',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp(
          'provider-dry-run-config-',
        ));
    expect(root, isNotNull);
    final configRoot = root!;
    addTearDown(() async {
      if (await configRoot.exists()) {
        await configRoot.delete(recursive: true);
      }
    });
    await tester.runAsync(() async {
      await File('${configRoot.path}/settings.json').writeAsString('''
{
  "currentProviderCodex": "openai-codex",
  "enableLocalProxy": true,
  "enableFailoverToggle": true
}
''');
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: MemoryProjectCatalogStore(),
          localConfigDiscovery: LocalConfigDiscovery(rootPath: configRoot.path),
          settingsStore: LocalSettingsStore(
            filePath: '${configRoot.path}/settings.json.local',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Prompt Context Preview'), findsOneWidget);
    expect(find.text('Prompt Request Draft'), findsWidgets);
    expect(find.text('Provider Adapter Dry Run'), findsWidgets);
    expect(find.text('Provider Request Approval Gate'), findsWidgets);
    expect(find.text('Provider Request Export Package'), findsWidgets);
    expect(find.text('Provider Execution Policy Simulator'), findsWidgets);
    expect(find.text('Provider Execution Audit Package'), findsOneWidget);
    expect(find.text('Waiting for prompt'), findsWidgets);
    expect(find.text('Memory Context'), findsOneWidget);
    expect(find.text('Model & Reasoning'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Refactor order API safely',
    );
    await tester.pump();
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    final submit = tester.widget<FilledButton>(submitButton);
    submit.onPressed?.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Staged'), findsOneWidget);
    expect(find.text('Draft ready'), findsWidgets);
    expect(find.text('model_direct'), findsWidgets);
    expect(find.text('Dry-run ready'), findsWidgets);
    expect(find.text('Approval required'), findsWidgets);
    expect(find.text('Export ready'), findsOneWidget);
    expect(find.text('Waiting for model approval'), findsOneWidget);
    expect(find.text('OpenAI-compatible'), findsWidgets);
    expect(find.text('sendProviderRequest'), findsOneWidget);
    expect(find.text('importProviderSecrets'), findsOneWidget);
    expect(find.text('executeTools'), findsOneWidget);
    expect(find.text('memoryWriteEnabled'), findsWidgets);
    expect(find.text('false'), findsAtLeastNWidgets(4));
    expect(
      find.text('Provider HTTPS request requires explicit future approval.'),
      findsOneWidget,
    );
    expect(find.text('User Prompt'), findsOneWidget);
    expect(find.text('No prompt is sent in P2 preview mode.'), findsOneWidget);
    expect(find.text('Request draft is local only.'), findsOneWidget);
    expect(find.text('Provider secrets are not imported.'), findsOneWidget);
    expect(find.text('No provider request is sent in P2.'), findsOneWidget);
    expect(
      find.text(
        'No provider request is sent before a future explicit approval flow.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Export package preview only. No file is written and no provider request is sent in P2.',
      ),
      findsOneWidget,
    );
    expect(find.text('Provider network blocked in P2.'), findsOneWidget);
    expect(
      find.text('Provider secrets unavailable by policy.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Policy simulation only. No model request can leave this device in P2.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('home screen shows role workflows and seeds composer from role',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: MemoryProjectCatalogStore(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Role Workflows'), findsOneWidget);
    expect(find.text('Product Manager'), findsOneWidget);
    expect(find.text('Backend / Full-stack Engineer'), findsOneWidget);
    expect(find.text('QA Engineer'), findsOneWidget);
    expect(find.text('Data Engineer'), findsOneWidget);
    expect(find.text('Collect intent'), findsOneWidget);
    expect(find.text('Draft spec'), findsOneWidget);

    final productManagerCard =
        find.byKey(const Key('role-workflow-product_manager'));
    await tester.ensureVisible(productManagerCard);
    await tester.pumpAndSettle();
    await tester.tap(productManagerCard);
    await tester.pump();

    final promptField = tester
        .widget<TextField>(find.byKey(const Key('prompt-composer-input')));
    expect(promptField.controller?.text, contains('Draft a product spec'));

    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pump();

    expect(
      find.textContaining('Spec task staged for Billing Service'),
      findsOneWidget,
    );
  });

  testWidgets('product manager role opens spec workflow workbench',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: MemoryLocalApprovalDecisionStore(),
        ),
      ),
    );
    await tester.pump();

    final productManagerCard =
        find.byKey(const Key('role-workflow-product_manager'));
    await tester.ensureVisible(productManagerCard);
    await tester.pumpAndSettle();
    await tester.tap(productManagerCard);
    await tester.pumpAndSettle();

    expect(find.text('Spec Workbench'), findsOneWidget);
    expect(find.text('Order API validation spec'), findsOneWidget);
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('Acceptance Criteria'), findsOneWidget);
    expect(find.text('Approval Checkpoints'), findsOneWidget);
    expect(find.text('PM review'), findsOneWidget);
    expect(find.text('Engineering handoff'), findsOneWidget);
  });

  testWidgets('qa engineer role opens test workflow workbench', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: MemoryLocalApprovalDecisionStore(),
        ),
      ),
    );
    await tester.pump();

    final qaCard = find.byKey(const Key('role-workflow-qa_engineer'));
    await tester.ensureVisible(qaCard);
    await tester.pumpAndSettle();
    await tester.tap(qaCard);
    await tester.pumpAndSettle();

    expect(find.text('QA Workbench'), findsOneWidget);
    expect(find.text('Quality Gate'), findsOneWidget);
    expect(find.text('No-shell Invocation'), findsOneWidget);
    expect(find.text('Approval Gate'), findsWidgets);
    expect(find.text('Captured Result'), findsOneWidget);
    expect(find.text('Order API validation tests'), findsOneWidget);
    expect(
      find.text('flutter test test/orders/orders_service_test.dart'),
      findsWidgets,
    );
    expect(find.text('Requires approval'), findsWidgets);
  });

  testWidgets('backend engineer role opens patch workflow workbench',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: MemoryLocalApprovalDecisionStore(),
        ),
      ),
    );
    await tester.pump();

    final backendCard =
        find.byKey(const Key('role-workflow-backend_fullstack_engineer'));
    await tester.ensureVisible(backendCard);
    await tester.pumpAndSettle();
    await tester.tap(backendCard);
    await tester.pumpAndSettle();

    expect(find.text('Backend Workbench'), findsOneWidget);
    expect(find.text('Activity Timeline'), findsOneWidget);
    expect(find.text('Plan Step'), findsWidgets);
    expect(find.text('Thinking Summary'), findsOneWidget);
    expect(find.text('Tool Progress'), findsWidgets);
    expect(find.text('Approval Required'), findsOneWidget);
    expect(find.text('Ledger Event'), findsWidgets);
    expect(find.text('Visible reasoning summary only'), findsOneWidget);
    expect(find.text('Patch Plan'), findsOneWidget);
    expect(find.text('Diff Preview'), findsOneWidget);
    expect(find.text('File Write Approval'), findsOneWidget);
    expect(find.text('Execution Ledger'), findsOneWidget);
    expect(find.text('Order API validation patch'), findsOneWidget);
    expect(find.text('lib/orders/orders_service.dart'), findsWidgets);
    expect(find.text('approval_order_validation_patch'), findsOneWidget);
    expect(find.text('Waiting for approval'), findsWidgets);
  });

  testWidgets('data engineer role opens safe sql workflow workbench',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: MemoryLocalApprovalDecisionStore(),
        ),
      ),
    );
    await tester.pump();

    final dataCard = find.byKey(const Key('role-workflow-data_engineer'));
    await tester.ensureVisible(dataCard);
    await tester.pumpAndSettle();
    await tester.tap(dataCard);
    await tester.pumpAndSettle();

    expect(find.text('Data Workbench'), findsOneWidget);
    expect(find.text('Schema Snapshot'), findsOneWidget);
    expect(find.text('SQL Risk Gate'), findsOneWidget);
    expect(find.text('Text2SQL Draft'), findsOneWidget);
    expect(find.text('Referenced Tables'), findsOneWidget);
    expect(find.text('Warehouse Analytics'), findsOneWidget);
    expect(find.text('customers'), findsWidgets);
    expect(find.text('orders'), findsWidgets);
    expect(find.text('Confirm refund handling.'), findsOneWidget);
    expect(find.text('Write SQL blocked'), findsWidgets);

    final workbenchTop = tester.getTopLeft(find.text('Data Workbench')).dy;
    final roleWorkflowsTop = tester.getTopLeft(find.text('Role Workflows')).dy;
    expect(workbenchTop, lessThan(roleWorkflowsTop));
  });

  testWidgets('home screen defaults to first project and can change selection',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: SampleNativeDesktopClient()),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('project-card-project_billing-selected')),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Retail Dashboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retail Dashboard'));
    await tester.pump();

    expect(
      find.byKey(const Key('project-card-project_retail_dashboard-selected')),
      findsOneWidget,
    );

    final promptInput = find.byKey(const Key('prompt-composer-input'));
    await tester.ensureVisible(promptInput);
    await tester.pumpAndSettle();
    await tester.enterText(promptInput, 'Create a rollout checklist');
    await tester.pump();
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pump();

    expect(
      find.text(
          'Project task staged for Retail Dashboard: Create a rollout checklist'),
      findsOneWidget,
    );
  });

  testWidgets('project import dialog adds local project and selects it',
      (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-import-target-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final importedName = tempDir!.path
        .split(RegExp(r'[\\/]'))
        .where((segment) => segment.isNotEmpty)
        .last;
    final importedId = _sampleImportProjectId(tempDir.path);
    final projectCatalogStore = MemoryProjectCatalogStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();

    expect(find.text('Import Local Project'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      tempDir.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(importedName));

    expect(find.text(importedName), findsWidgets);
    expect(find.text(tempDir.path), findsWidgets);
    expect(
      find.byKey(Key('project-workspace-selected-$importedId')),
      findsOneWidget,
    );
  });

  testWidgets('imported project persists after reopening home screen',
      (tester) async {
    final projectDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-import-persisted-'),
    );
    expect(projectDir, isNotNull);
    addTearDown(() async {
      final directory = projectDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final importedName = projectDir!.path
        .split(RegExp(r'[\\/]'))
        .where((segment) => segment.isNotEmpty)
        .last;
    final importedId = _sampleImportProjectId(projectDir.path);
    final projectCatalogStore = MemoryProjectCatalogStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      projectDir.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(importedName));

    expect(find.text(importedName), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    expect(find.text(importedName), findsWidgets);
    expect(find.text(projectDir.path), findsWidgets);

    final importedProjectText = find.text(importedName).first;
    await tester.ensureVisible(importedProjectText);
    await tester.pumpAndSettle();
    await tester.tap(importedProjectText);
    await tester.pumpAndSettle();
    expect(
      find.byKey(Key('project-workspace-selected-$importedId')),
      findsOneWidget,
    );
  });

  testWidgets('project workspace reveals selected local project path',
      (tester) async {
    final projectDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-reveal-path-'),
    );
    expect(projectDir, isNotNull);
    addTearDown(() async {
      final directory = projectDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final projectCatalogStore = MemoryProjectCatalogStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      projectDir!.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(projectDir.path));

    await tester.tap(find.byKey(const Key('project-reveal-path')));
    await tester.pump();
    await _pumpUntilFound(tester, find.text('Local path'));

    expect(find.text('Local path'), findsOneWidget);
    expect(find.text(projectDir.path), findsWidgets);
  });

  testWidgets('project workspace relinks imported project and preserves id',
      (tester) async {
    final originalDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-relink-original-'),
    );
    final replacementDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-relink-target-'),
    );
    expect(originalDir, isNotNull);
    expect(replacementDir, isNotNull);
    addTearDown(() async {
      for (final directory in [originalDir, replacementDir]) {
        if (directory != null && await directory.exists()) {
          await directory.delete(recursive: true);
        }
      }
    });
    final originalId = _sampleImportProjectId(originalDir!.path);
    final projectCatalogStore = MemoryProjectCatalogStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      originalDir.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(originalDir.path));

    await tester.tap(find.byKey(const Key('project-relink')));
    await tester.pumpAndSettle();
    expect(find.text('Relink Local Project'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('project-relink-path-input')),
      replacementDir!.path,
    );
    await tester.tap(find.byKey(const Key('project-relink-submit')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(replacementDir.path));

    expect(
      find.byKey(Key('project-workspace-selected-$originalId')),
      findsOneWidget,
    );
    expect(find.text(replacementDir.path), findsWidgets);
    final catalog = await projectCatalogStore.load();
    expect(catalog.single.id, originalId);
    expect(catalog.single.path, replacementDir.path);
  });

  testWidgets(
      'project workspace removes catalog project without deleting files',
      (tester) async {
    final projectDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-remove-catalog-'),
    );
    expect(projectDir, isNotNull);
    addTearDown(() async {
      final directory = projectDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final importedName = projectDir!.path
        .split(RegExp(r'[\\/]'))
        .where((segment) => segment.isNotEmpty)
        .last;
    final projectCatalogStore = MemoryProjectCatalogStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: projectCatalogStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      projectDir.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text(importedName));

    await tester.tap(find.byKey(const Key('project-remove-from-catalog')));
    await tester.pump();
    expect(find.byKey(const Key('project-remove-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('project-remove-confirm')));
    await tester.pump();
    await _pumpUntilFound(
      tester,
      find.text('Removed $importedName from local catalog'),
    );

    expect(find.text(importedName), findsNothing);
    expect(await tester.runAsync(projectDir.exists), isTrue);
    expect(await projectCatalogStore.load(), isEmpty);
    expect(
        find.text('Removed $importedName from local catalog'), findsOneWidget);
  });

  test('local project catalog store saves and loads project summaries',
      () async {
    final tempDir =
        await Directory.systemTemp.createTemp('schemaplex-project-catalog-');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir.path}/projects.json',
    );
    const project = ProjectSummary(
      id: 'project_local',
      name: 'Local Service',
      path: '/Users/name/projects/local-service',
      status: 'imported',
      pendingCount: 0,
    );

    await store.save([project]);

    expect(await store.load(), [project]);
    expect(
      await File('${tempDir.path}/projects.json').readAsString(),
      contains('"projects"'),
    );
  });

  testWidgets('reopened imported project shows missing path status',
      (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-project-stale-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final projectDir = await tester.runAsync(
      () =>
          Directory('${tempDir!.path}/missing-service').create(recursive: true),
    );
    expect(projectDir, isNotNull);
    final store = LocalProjectCatalogStore(
      filePath: '${tempDir!.path}/projects.json',
    );
    await tester.runAsync(() async {
      await store.save([
        ProjectSummary(
          id: 'project_missing_service',
          name: 'Missing Service',
          path: projectDir!.path,
          status: 'imported',
          pendingCount: 0,
        ),
      ]);
      await projectDir.delete();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          projectCatalogStore: store,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pump();
    await _pumpUntilFound(tester, find.text('Missing Service'));

    expect(find.text('Missing Service'), findsWidgets);
    expect(find.text(LocalProjectCatalogStore.statusMissing), findsWidgets);
  });

  testWidgets(
      'project workspace promotes current conversation into local memory',
      (tester) async {
    final memoryStore = MemoryLocalMemoryStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localMemoryStore: memoryStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();

    expect(find.text('Local Memory'), findsOneWidget);
    expect(find.text('Manual promotion only'), findsOneWidget);
    expect(find.text('Memory Context Preview'), findsOneWidget);
    expect(find.text('Attribution preview only'), findsOneWidget);
    expect(find.text('Would reference 0 local memories'), findsOneWidget);
    expect(
      find.text('No local memories saved for this project yet.'),
      findsOneWidget,
    );
    expect(find.textContaining('EPISODIC_SUMMARY'), findsNothing);

    final promoteButton = find.byKey(const Key('project-memory-promote'));
    await tester.ensureVisible(promoteButton);
    await tester.pump();
    await tester.tap(promoteButton);
    await tester.pump();
    await _pumpUntilFound(tester, find.textContaining('EPISODIC_SUMMARY'));

    expect(find.textContaining('Refactor order API'), findsWidgets);
    expect(find.textContaining('EPISODIC_SUMMARY'), findsOneWidget);
    expect(find.text('Would reference 1 local memory'), findsOneWidget);
    expect(
      find.text('Included: same project explicit memory'),
      findsOneWidget,
    );
    expect(
      find.text('No prompt is sent in P2 preview mode.'),
      findsOneWidget,
    );
    expect((await memoryStore.load()).single.content,
        contains('Refactor order API'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localMemoryStore: memoryStore,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pump();

    expect(find.text('Local Memory'), findsOneWidget);
    expect(find.text('Memory Context Preview'), findsOneWidget);
    expect(find.textContaining('Refactor order API'), findsWidgets);
    expect(find.textContaining('EPISODIC_SUMMARY'), findsOneWidget);
    expect(find.text('Would reference 1 local memory'), findsOneWidget);
    expect(find.text('Visible conversation summary'), findsWidgets);
  });

  testWidgets('project memory search filters local rows', (tester) async {
    final memoryStore = MemoryLocalMemoryStore();
    final deterministicMemory = _billingProjectMemory(
      conversationId: 'conv_deterministic_tests',
      conversationTitle: 'Prefer deterministic tests',
    );
    final fixtureMemory = _billingProjectMemory(
      conversationId: 'conv_local_fixtures',
      conversationTitle: 'Use local fixtures',
    );
    final qaMemory = _qaProjectMemory(
      conversationTitle: 'Browser smoke checks',
    );
    await memoryStore.save([deterministicMemory, fixtureMemory, qaMemory]);

    await _pumpProjectsWithMemory(tester, memoryStore);

    expect(find.textContaining('Prefer deterministic tests'), findsWidgets);
    expect(find.textContaining('Use local fixtures'), findsWidgets);
    expect(find.textContaining('Browser smoke checks'), findsNothing);
    expect(find.text('Search is local only'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('project-memory-search')),
      'fixtures',
    );
    await tester.pump();

    expect(find.textContaining('Prefer deterministic tests'), findsWidgets);
    expect(find.textContaining('Use local fixtures'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('project-memory-search')),
      'missing local memory',
    );
    await tester.pump();

    expect(find.text('No local memories match this search.'), findsOneWidget);
  });

  testWidgets('project memory edit updates content and persists after reopen',
      (tester) async {
    final memoryStore = MemoryLocalMemoryStore();
    final memory = _billingProjectMemory(
      conversationId: 'conv_deterministic_tests',
      conversationTitle: 'Prefer deterministic tests',
    );
    await memoryStore.save([memory]);

    await _pumpProjectsWithMemory(tester, memoryStore);

    final editButton = find.byKey(Key('project-memory-edit-${memory.id}'));
    await tester.ensureVisible(editButton);
    await tester.pump();
    await tester.tap(editButton);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('project-memory-edit-content')),
      'Prefer local contract tests.',
    );
    await tester.tap(find.byKey(const Key('project-memory-edit-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Prefer deterministic tests'), findsNothing);
    expect(find.textContaining('Prefer local contract tests.'), findsWidgets);
    expect((await memoryStore.load()).single.content,
        'Prefer local contract tests.');

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpProjectsWithMemory(tester, memoryStore);

    expect(find.textContaining('Prefer local contract tests.'), findsWidgets);
  });

  testWidgets(
      'project memory delete removes row after confirmation and persists after reopen',
      (tester) async {
    final memoryStore = MemoryLocalMemoryStore();
    final memory = _billingProjectMemory(
      conversationId: 'conv_deterministic_tests',
      conversationTitle: 'Prefer deterministic tests',
    );
    await memoryStore.save([memory]);

    await _pumpProjectsWithMemory(tester, memoryStore);

    final deleteButton = find.byKey(Key('project-memory-delete-${memory.id}'));
    await tester.ensureVisible(deleteButton);
    await tester.pump();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('project-memory-delete-confirm')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Prefer deterministic tests'), findsNothing);
    expect(
      find.text('No local memories saved for this project yet.'),
      findsOneWidget,
    );
    expect(find.text('Would reference 0 local memories'), findsOneWidget);
    expect(await memoryStore.load(), isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpProjectsWithMemory(tester, memoryStore);

    expect(find.textContaining('Prefer deterministic tests'), findsNothing);
    expect(
      find.text('No local memories saved for this project yet.'),
      findsOneWidget,
    );
  });

  testWidgets('project import save failure keeps catalog out of workspace',
      (tester) async {
    final reportedErrors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = reportedErrors.add;
    addTearDown(() {
      FlutterError.onError = previousOnError;
    });
    final projectDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('schemaplex-import-failed-save-'),
    );
    expect(projectDir, isNotNull);
    addTearDown(() async {
      final directory = projectDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final importedName = projectDir!.path
        .split(RegExp(r'[\\/]'))
        .where((segment) => segment.isNotEmpty)
        .last;

    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(
          client: SampleNativeDesktopClient(),
          projectCatalogStore: FailingProjectCatalogStore(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-import-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-import-path-input')),
      projectDir.path,
    );
    await tester.tap(find.byKey(const Key('project-import-submit')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    FlutterError.onError = previousOnError;

    expect(
        find.text('Unable to save imported project catalog'), findsOneWidget);
    expect(find.text(importedName), findsNothing);
    expect(reportedErrors, hasLength(1));
    expect(reportedErrors.single.exception, isA<FileSystemException>());
  });

  testWidgets('home screen opens settings page from compact navigation',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: SampleNativeDesktopClient()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings-page')), findsOneWidget);
    expect(find.text('Local Runtime Profile'), findsOneWidget);
    expect(find.text('Model & Runtime'), findsOneWidget);
    expect(find.text('Model Route'), findsOneWidget);
    expect(find.text('GPT-4.1 Turbo'), findsWidgets);
    expect(find.text(r'Cost $0.010/$0.030'), findsOneWidget);
    expect(find.text('Route Catalog'), findsOneWidget);
    expect(find.text('Match: task_type'), findsOneWidget);
    expect(find.text('Cost budget guard'), findsOneWidget);
    expect(find.text('Match: cost_budget'), findsOneWidget);
    expect(
      find.text('Prefer lower-cost model when budget utilization >= 80%.'),
      findsOneWidget,
    );
    expect(find.text('Budget Admission Preview'), findsOneWidget);
    expect(find.text('Project monthly budget'), findsOneWidget);
    expect(find.text('Usage 80.0%'), findsOneWidget);
    expect(find.text('Strategy: alert'), findsOneWidget);
    expect(find.text(r'Projected request $1.40'), findsOneWidget);
    expect(find.text('Allowed with attention'), findsOneWidget);
    expect(
      find.text('Fallback on timeout > 30s or error rate >= 20%.'),
      findsWidgets,
    );
    expect(find.text('Model Groups'), findsOneWidget);
    expect(find.text('General reasoning fallback'), findsOneWidget);
    expect(find.text('Code generation performance'), findsOneWidget);
    expect(find.text('Budget safe fallback'), findsOneWidget);
    expect(find.text('By Performance'), findsOneWidget);
    expect(find.text('By Price'), findsOneWidget);
    expect(find.text('Primary fallback order'), findsWidgets);
    expect(find.text('Safety Gates'), findsOneWidget);
    expect(find.text('Workspace & Data'), findsOneWidget);
    expect(find.text('Runtime Health'), findsOneWidget);
    expect(find.byKey(const Key('settings-inline-execution')), findsOneWidget);
    expect(
        find.byKey(const Key('settings-approval-file-writes')), findsOneWidget);
    expect(find.byKey(const Key('settings-indexing')), findsOneWidget);
  });

  testWidgets('settings previews local cc-switch configuration',
      (tester) async {
    final root = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-cc-switch-'),
    );
    expect(root, isNotNull);
    final configRoot = root!;
    addTearDown(() async {
      if (await configRoot.exists()) {
        await configRoot.delete(recursive: true);
      }
    });
    await tester.runAsync(() async {
      await File('${configRoot.path}/settings.json').writeAsString('''
{
  "currentProviderClaude": "anthropic-main",
  "currentProviderCodex": "openai-codex",
  "currentProviderGemini": "gemini-lab",
  "enableLocalProxy": true,
  "enableFailoverToggle": true,
  "skillStorageLocation": "${configRoot.path}/skills"
}
''');
      await Directory('${configRoot.path}/skills/review')
          .create(recursive: true);
      await File('${configRoot.path}/skills/review/SKILL.md').writeAsString('''
---
name: review
description: Review code changes before landing.
---
''');
      await Directory('${configRoot.path}/skills/test-cases')
          .create(recursive: true);
      await File('${configRoot.path}/skills/test-cases/SKILL.md')
          .writeAsString('''
---
name: test-cases
description: Generate regression test cases.
---
''');
      await File('${configRoot.path}/cc-switch.db')
          .writeAsString('not-opened-in-p2');
      await File('${configRoot.path}/mcp.json').writeAsString('''
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-filesystem", "/workspace"],
      "tools": ["read_file", "list_directory"]
    },
    "figma": {
      "url": "https://mcp.figma.com/sse",
      "transport": "sse",
      "tools": [{"name": "get_file"}]
    }
  }
}
''');
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 1200,
              child: SettingsScreen(
                client: const SampleNativeDesktopClient(),
                selectedProject: null,
                localConfigDiscovery:
                    LocalConfigDiscovery(rootPath: configRoot.path),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('Local Configuration Preview'), findsOneWidget);
    expect(find.text('cc-switch detected'), findsOneWidget);
    expect(find.text('Codex provider openai-codex'), findsOneWidget);
    expect(find.text('Skills 2'), findsOneWidget);
    expect(find.text('MCP Servers 2'), findsOneWidget);
    expect(find.text('figma sse High'), findsOneWidget);
    expect(find.text('filesystem stdio Medium'), findsOneWidget);
    expect(
      find.text('MCP servers are not launched in preview mode.'),
      findsOneWidget,
    );
    expect(
      find.text('Secrets are not imported in preview mode.'),
      findsOneWidget,
    );
  });

  testWidgets('settings persists local MCP and Skill trust decisions',
      (tester) async {
    final root = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-tool-trust-'),
    );
    expect(root, isNotNull);
    final configRoot = root!;
    addTearDown(() async {
      if (await configRoot.exists()) {
        await configRoot.delete(recursive: true);
      }
    });
    await tester.runAsync(() async {
      await File('${configRoot.path}/settings.json').writeAsString('''
{
  "skillStorageLocation": "${configRoot.path}/skills"
}
''');
      await Directory('${configRoot.path}/skills/review')
          .create(recursive: true);
      await File('${configRoot.path}/skills/review/SKILL.md').writeAsString('''
---
name: review
description: Review code changes before landing.
---
''');
      await File('${configRoot.path}/mcp.json').writeAsString('''
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "tools": ["read_file"]
    }
  }
}
''');
    });
    final toolTrustStore = LocalToolTrustStore(
      filePath: '${configRoot.path}/tool-trust.json',
    );

    Future<void> pumpSettings() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 1200,
                child: SettingsScreen(
                  client: const SampleNativeDesktopClient(),
                  selectedProject: null,
                  localConfigDiscovery:
                      LocalConfigDiscovery(rootPath: configRoot.path),
                  localToolTrustStore: toolTrustStore,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }

    await pumpSettings();

    expect(find.text('Local Tool Trust'), findsOneWidget);
    expect(find.text('filesystem Preview only'), findsOneWidget);
    expect(find.text('Launch dry-run: Waiting for trust'), findsOneWidget);
    expect(find.text('review Preview only'), findsOneWidget);

    final filesystemTrust =
        find.byKey(const Key('settings-trust-mcp-filesystem'));
    await tester.ensureVisible(filesystemTrust);
    await tester.pump();
    await tester.tap(
      find.descendant(of: filesystemTrust, matching: find.byType(Switch)),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final reviewTrust = find.byKey(const Key('settings-trust-skill-review'));
    await tester.ensureVisible(reviewTrust);
    await tester.pump();
    await tester.tap(
      find.descendant(of: reviewTrust, matching: find.byType(Switch)),
    );
    await tester.pump();

    expect(find.text('filesystem Trusted locally'), findsOneWidget);
    expect(find.text('Launch dry-run: Would launch later'), findsOneWidget);
    expect(find.text('review Trusted locally'), findsOneWidget);
    final trusted = await tester.runAsync(toolTrustStore.load);
    expect(trusted?.trustedMcpServerIds.single,
        'mcp|filesystem|${configRoot.path}/mcp.json');
    expect(trusted?.trustedSkillIds.single,
        'skill|review|${configRoot.path}/skills/review');

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpSettings();

    expect(find.text('filesystem Trusted locally'), findsOneWidget);
    expect(find.text('review Trusted locally'), findsOneWidget);
    expect(
      find.text('MCP servers are not launched in preview mode.'),
      findsOneWidget,
    );
  });

  testWidgets('settings status rail reports native bridge runtime mode',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: NativeReadyDesktopClient()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    expect(find.text('Rust bridge'), findsOneWidget);
    expect(find.text('Native'), findsNWidgets(2));
  });

  testWidgets('settings changes persist after reopening home screen',
      (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-store-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final settingsStore = LocalSettingsStore(
      filePath: '${tempDir!.path}/settings.json',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    final inlineSwitch = find.descendant(
      of: find.byKey(const Key('settings-inline-execution')),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(inlineSwitch).value, isTrue);
    await tester.ensureVisible(inlineSwitch);
    await tester.pump();
    await tester.tap(inlineSwitch);
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(settingsStore.load);
    expect(saved, isNotNull);
    expect(saved!.inlineExecution, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(inlineSwitch).value, isFalse);
  });

  testWidgets('model enablement preferences persist after reopening settings',
      (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-store-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final settingsStore = LocalSettingsStore(
      filePath: '${tempDir!.path}/settings.json',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    final modelSwitch = find.descendant(
      of: find.byKey(const Key('settings-model-enabled-model-deepseek-coder')),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(modelSwitch);
    await tester.pump();
    expect(tester.widget<Switch>(modelSwitch).value, isTrue);

    await tester.tap(modelSwitch);
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(settingsStore.load);
    expect(saved, isNotNull);
    expect(saved!.disabledModelIds, contains('model-deepseek-coder'));
    expect(find.text('Route Decision Preview'), findsOneWidget);
    expect(find.text('Disabled locally: DeepSeek Coder'), findsOneWidget);
    expect(find.text('Cost budget guard rerouted locally'), findsOneWidget);
    expect(find.text('Selected: Claude Sonnet'), findsWidgets);
    expect(
      find.text('Execution chain: Claude Sonnet -> GPT-4.1 Turbo'),
      findsOneWidget,
    );
    expect(find.text('Skipped disabled: DeepSeek Coder'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(modelSwitch);
    await tester.pump();

    expect(tester.widget<Switch>(modelSwitch).value, isFalse);
    expect(find.text('Disabled locally'), findsOneWidget);
  });

  testWidgets('settings persists default reasoning effort', (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-store-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final settingsStore = LocalSettingsStore(
      filePath: '${tempDir!.path}/settings.json',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    final reasoningDropdown =
        find.byKey(const Key('settings-reasoning-effort'));
    await tester.ensureVisible(reasoningDropdown);
    await tester.pump();
    await tester.tap(reasoningDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deep').last);
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(settingsStore.load);
    expect(saved, isNotNull);
    expect(saved!.reasoningEffort, 'high');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-settings')));
    await tester.pumpAndSettle();

    expect(find.text('Deep'), findsWidgets);
  });

  testWidgets('home composer downgrades unsupported reasoning effort',
      (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('settings-store-'),
    );
    expect(tempDir, isNotNull);
    addTearDown(() async {
      final directory = tempDir;
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final settingsStore = LocalSettingsStore(
      filePath: '${tempDir!.path}/settings.json',
    );
    await tester.runAsync(
      () => settingsStore.save(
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
          disabledModelIds: <String>{},
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          settingsStore: settingsStore,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(
      find.text('Deep is not supported by DeepSeek Coder; using Balanced.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Tune local route',
    );
    await tester.pump();
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pump();

    expect(
      find.textContaining('Balanced reasoning'),
      findsOneWidget,
    );
  });

  testWidgets('workspace rail opens project and workflow destinations',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: SampleNativeDesktopClient()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('home-destination-projects')));
    await tester.pumpAndSettle();
    expect(find.text('Project Workspace'), findsOneWidget);
    expect(find.text('Billing Service'), findsWidgets);
    expect(find.text('Recent Conversations'), findsOneWidget);
    expect(find.text('Pending Actions'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-destination-specs')));
    await tester.pumpAndSettle();
    expect(find.text('Spec Workbench'), findsOneWidget);
    expect(find.text('Order API validation spec'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-destination-database')));
    await tester.pumpAndSettle();
    expect(find.text('Data Workbench'), findsOneWidget);
    expect(find.text('Text2SQL Draft'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-destination-test-runs')));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text('QA Workbench'));
    expect(find.text('QA Workbench'), findsOneWidget);
    expect(find.text('Captured Result'), findsOneWidget);
  });

  testWidgets('right rail renders unified local pending approvals',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: SampleNativeDesktopClient()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending Approvals'), findsOneWidget);
    expect(find.text('File write'), findsOneWidget);
    expect(find.text('Shell/Test'), findsOneWidget);
    expect(find.text('SQL write'), findsOneWidget);
    expect(find.text('Local preview only'), findsWidgets);
    expect(find.text('Approve once'), findsWidgets);
    expect(find.text('Reject once'), findsWidgets);
    expect(find.text('Decision unavailable'), findsWidgets);
  });

  testWidgets('right rail renders model request approval gate after prompt',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp(
          'model-request-gate-config-',
        ));
    expect(root, isNotNull);
    final configRoot = root!;
    addTearDown(() async {
      if (await configRoot.exists()) {
        await configRoot.delete(recursive: true);
      }
    });
    await tester.runAsync(() async {
      await File('${configRoot.path}/settings.json').writeAsString('''
{
  "currentProviderCodex": "openai-codex"
}
''');
    });
    final approvalStore = MemoryLocalApprovalDecisionStore();
    final auditStore = MemoryLocalProviderExecutionAuditPackageStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const ModelRequestOnlyClient(),
          localConfigDiscovery: LocalConfigDiscovery(rootPath: configRoot.path),
          localApprovalDecisionStore: approvalStore,
          localProviderExecutionAuditPackageStore: auditStore,
          settingsStore: LocalSettingsStore(
            filePath: '${configRoot.path}/settings.json.local',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Prepare provider request approval',
    );
    await tester.pump();
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    tester.widget<FilledButton>(submitButton).onPressed?.call();
    await tester.pump();
    await tester.pumpAndSettle();
    await _pumpUntilFound(
      tester,
      find.text('Provider Request Approval Gate', skipOffstage: false),
    );
    await _pumpUntilFound(
      tester,
      find.text('Approval required', skipOffstage: false),
    );
    await _pumpUntilFound(
      tester,
      find.text('Model request', skipOffstage: false),
    );

    expect(find.text('Pending Approvals'), findsOneWidget);
    expect(find.text('Model request', skipOffstage: false), findsOneWidget);
    expect(find.text('Model request approval preview', skipOffstage: false),
        findsOneWidget);
    expect(
        find.text('ProviderRequestGate', skipOffstage: false), findsOneWidget);
    expect(find.text('Approve once'), findsWidgets);
    expect(find.text('Reject once'), findsWidgets);
    await _pumpUntilFound(
      tester,
      find.text('Provider Execution Audit Package', skipOffstage: false),
    );
    expect(
      find.text('Waiting for local model decision', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('sendProviderRequest=false', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('readyForExecution=false', skipOffstage: false),
      findsOneWidget,
    );

    await tester.tap(find.text('Approve once').first);
    await tester.pumpAndSettle();
    await _pumpUntilFound(
      tester,
      find.text('Audit ready', skipOffstage: false),
    );
    expect(find.text('Save audit package'), findsOneWidget);

    await tester.ensureVisible(find.text('Save audit package'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save audit package'));
    await tester.pumpAndSettle();
    await _pumpUntilFound(
      tester,
      find.text('Saved locally', skipOffstage: false),
    );
    await _pumpUntilFound(
      tester,
      find.text('Provider Execution Runbook Preview', skipOffstage: false),
    );
    expect(find.text('Runbook ready', skipOffstage: false), findsOneWidget);
    expect(
      find.textContaining('instantiateProviderSdk=false', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.textContaining('persistChatMessages=false', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.textContaining('memoryWriteEnabled=false', skipOffstage: false),
      findsWidgets,
    );

    final decisions = await tester.runAsync(approvalStore.load) ??
        const <LocalApprovalDecisionRecord>[];
    final auditRecords = await tester.runAsync(auditStore.load) ??
        const <LocalProviderExecutionAuditPackageRecord>[];
    expect(decisions, hasLength(1));
    expect(decisions.single.kind, LocalPendingApprovalKind.modelRequest);
    expect(decisions.single.decision, LocalApprovalDecision.approved);
    expect(auditRecords, hasLength(1));
    expect(auditRecords.single.statusLabel, 'Audit ready');
    expect(auditRecords.single.modelDecision, 'Approved locally');
    expect(
      auditRecords.single.fields.any(
        (field) => field.key == 'sendProviderRequest' && field.value == 'false',
      ),
      isTrue,
    );
    expect(find.text('Approved locally'), findsOneWidget);
    expect(find.text('Local decision only'), findsWidgets);
  });

  testWidgets('right rail renders MCP and Skill approval request previews',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final root = await tester.runAsync(
      () => Directory.systemTemp.createTemp('home-tool-approval-'),
    );
    expect(root, isNotNull);
    final configRoot = root!;
    addTearDown(() async {
      if (await configRoot.exists()) {
        await configRoot.delete(recursive: true);
      }
    });
    await tester.runAsync(() async {
      await File('${configRoot.path}/settings.json').writeAsString('''
{
  "skillStorageLocation": "${configRoot.path}/skills"
}
''');
      await Directory('${configRoot.path}/skills/review')
          .create(recursive: true);
      await File('${configRoot.path}/skills/review/SKILL.md').writeAsString('''
---
name: review
description: Review code changes before landing.
---
''');
      await File('${configRoot.path}/mcp.json').writeAsString('''
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "tools": ["read_file"]
    }
  }
}
''');
    });
    final toolTrustStore = LocalToolTrustStore(
      filePath: '${configRoot.path}/tool-trust.json',
    );
    await tester.runAsync(
      () => toolTrustStore.save(
        LocalToolTrustPreferences(
          trustedMcpServerIds: const {},
          trustedSkillIds: {'skill|review|${configRoot.path}/skills/review'},
        ),
      ),
    );
    final discovered = await tester.runAsync(
      () => LocalConfigDiscovery(rootPath: configRoot.path).discover(),
    );
    expect(discovered?.mcpServers.single.name, 'filesystem');
    expect(discovered?.skills.single.name, 'review');
    final trusted = await tester.runAsync(toolTrustStore.load);
    expect(trusted?.trustedSkillIds,
        {'skill|review|${configRoot.path}/skills/review'});

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localConfigDiscovery: LocalConfigDiscovery(rootPath: configRoot.path),
          localToolTrustStore: toolTrustStore,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Pending Approvals'), findsOneWidget);
    expect(find.text('MCP/Skill'), findsWidgets);
    expect(find.text('MCP tool approval preview', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Skill execution approval preview', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Trust required', skipOffstage: false), findsOneWidget);
    expect(find.text('Approval preview', skipOffstage: false), findsOneWidget);
    expect(
        find.text('Local MCP discovery', skipOffstage: false), findsOneWidget);
    expect(find.text('Local Skill discovery', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Decision unavailable'), findsWidgets);
  });

  testWidgets('right rail persists local approval decision', (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve once').first);
    await tester.pumpAndSettle();

    expect(find.text('Approved locally'), findsOneWidget);
    expect(find.text('Local decision only'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approved locally'), findsOneWidget);
    expect(find.text('Local decision only'), findsOneWidget);
  });

  testWidgets('right rail persists local rejection decision', (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject once').first);
    await tester.pumpAndSettle();

    expect(find.text('Rejected locally'), findsOneWidget);
    expect(find.text('Local decision only'), findsOneWidget);
  });

  testWidgets('backend workbench previews local approval consumption',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve once').first);
    await tester.pumpAndSettle();
    final backendCard =
        find.byKey(const Key('role-workflow-backend_fullstack_engineer'));
    await tester.ensureVisible(backendCard);
    await tester.pumpAndSettle();
    await tester.tap(backendCard);
    await tester.pumpAndSettle();

    expect(find.text('Executor Decision'), findsOneWidget);
    expect(find.text('Executor would consume approval'), findsOneWidget);
    expect(find.text('Preview only'), findsWidgets);
  });

  testWidgets('backend workbench refreshes after right rail approval',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backendCard =
        find.byKey(const Key('role-workflow-backend_fullstack_engineer'));
    await tester.ensureVisible(backendCard);
    await tester.pumpAndSettle();
    await tester.tap(backendCard);
    await tester.pumpAndSettle();

    expect(find.text('No local decision recorded'), findsWidgets);

    await tester.tap(find.text('Approve once').first);
    await tester.pumpAndSettle();

    expect(find.text('Executor would consume approval'), findsOneWidget);
  });

  testWidgets('backend workbench renders file write dry-run contract',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve once').first);
    await tester.pumpAndSettle();
    final backendCard =
        find.byKey(const Key('role-workflow-backend_fullstack_engineer'));
    await tester.ensureVisible(backendCard);
    await tester.pumpAndSettle();
    await tester.tap(backendCard);
    await tester.pumpAndSettle();

    expect(find.text('Dry Run Contract'), findsOneWidget);
    expect(
      find.textContaining('File write would execute after local approval'),
      findsOneWidget,
    );
    expect(
        find.text('No file writes occur in P2 dry-run mode.'), findsOneWidget);
  });

  testWidgets('qa workbench previews local rejection consumption',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject once').last);
    await tester.pumpAndSettle();
    final qaCard = find.byKey(const Key('role-workflow-qa_engineer'));
    await tester.ensureVisible(qaCard);
    await tester.pumpAndSettle();
    await tester.tap(qaCard);
    await tester.pumpAndSettle();

    expect(find.text('Executor Decision'), findsOneWidget);
    expect(find.text('Executor would stop before execution'), findsOneWidget);
    expect(find.text('Preview only'), findsWidgets);
  });

  testWidgets('qa workbench renders shell test dry-run contract',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    final approvalStore = MemoryLocalApprovalDecisionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          client: const SampleNativeDesktopClient(),
          localApprovalDecisionStore: approvalStore,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve once').last);
    await tester.pumpAndSettle();
    final qaCard = find.byKey(const Key('role-workflow-qa_engineer'));
    await tester.ensureVisible(qaCard);
    await tester.pumpAndSettle();
    await tester.tap(qaCard);
    await tester.pumpAndSettle();

    expect(find.text('Dry Run Contract'), findsOneWidget);
    expect(
      find.textContaining(
          'Shell/test command would execute after local approval'),
      findsOneWidget,
    );
    expect(
      find.text('No shell/test command is spawned in P2 dry-run mode.'),
      findsOneWidget,
    );
  });

  testWidgets('home screen wide layout does not overflow short viewport',
      (tester) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(1200, 500);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(client: SampleNativeDesktopClient()),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('SchemaPlexAI Desktop'), findsAtLeastNWidgets(1));
    expect(find.text('Execution Trace'), findsOneWidget);
    expect(find.text('Recent Projects'), findsOneWidget);
  });
}

Future<void> _pumpProjectsWithMemory(
  WidgetTester tester,
  MemoryLocalMemoryStore memoryStore,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(
        client: const SampleNativeDesktopClient(),
        localMemoryStore: memoryStore,
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('home-destination-projects')));
  await tester.pumpAndSettle();
  await _pumpUntilFound(tester, find.text('Local Memory'));
}

LocalMemoryEntry _billingProjectMemory({
  required String conversationId,
  required String conversationTitle,
}) {
  return LocalMemoryEntry.projectConversation(
    projectId: 'project_billing',
    projectName: 'Billing Service',
    conversationId: conversationId,
    conversationTitle: conversationTitle,
    createdAt: '2026-06-02T09:00:00+08:00',
  );
}

LocalMemoryEntry _qaProjectMemory({
  required String conversationTitle,
}) {
  return LocalMemoryEntry.projectConversation(
    projectId: 'project_retail_dashboard',
    projectName: 'Retail Dashboard',
    conversationId: 'conv_browser_smoke',
    conversationTitle: conversationTitle,
    createdAt: '2026-06-02T09:30:00+08:00',
  );
}

class MemoryProjectCatalogStore extends LocalProjectCatalogStore {
  final List<ProjectSummary> _projects = <ProjectSummary>[];

  @override
  Future<List<ProjectSummary>> load() async => List.unmodifiable(_projects);

  @override
  Future<List<ProjectSummary>> loadWithPathStatus() async =>
      List.unmodifiable(_projects);

  @override
  Future<void> save(List<ProjectSummary> projects) async {
    _projects
      ..clear()
      ..addAll(projects);
  }
}

class MemoryLocalMemoryStore extends LocalMemoryStore {
  final List<LocalMemoryEntry> _memories = <LocalMemoryEntry>[];

  @override
  Future<List<LocalMemoryEntry>> load() async => List.unmodifiable(_memories);

  @override
  Future<void> save(List<LocalMemoryEntry> entries) async {
    _memories
      ..clear()
      ..addAll(entries);
  }

  @override
  Future<List<LocalMemoryEntry>> promote(LocalMemoryEntry entry) async {
    final existingIndex =
        _memories.indexWhere((candidate) => candidate.id == entry.id);
    if (existingIndex >= 0) {
      _memories[existingIndex] = entry;
    } else {
      _memories.add(entry);
    }
    return List.unmodifiable(_memories);
  }

  @override
  Future<List<LocalMemoryEntry>> listProjectMemories(String projectId) async {
    return List.unmodifiable(
      _memories.where((memory) => memory.projectId == projectId),
    );
  }
}

class ModelRequestOnlyClient extends SampleNativeDesktopClient {
  const ModelRequestOnlyClient();

  @override
  Future<HomeSnapshot> loadHomeSnapshot() async {
    final snapshot = await super.loadHomeSnapshot();
    return HomeSnapshot(
      projects: snapshot.projects,
      conversations: snapshot.conversations,
      pendingActions: const [],
      roleWorkflows: snapshot.roleWorkflows,
    );
  }

  @override
  Future<DiffPreviewSnapshot> loadDiffPreview(
    String projectId,
    String conversationId,
  ) async {
    return DiffPreviewSnapshot(
      projectId: projectId,
      conversationId: conversationId,
      title: 'No file patch pending',
      summary: 'No file write approval is pending.',
      approvalId: 'approval_not_required',
      approvalStatus: DiffApprovalStatus.notRequired,
      approvalRequired: false,
      riskLevel: RiskLevel.low,
      files: const [],
      totalAdditions: 0,
      totalDeletions: 0,
      createdAt: '2026-06-09T10:00:00+08:00',
      updatedAt: '2026-06-09T10:00:00+08:00',
    );
  }

  @override
  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
    String projectId,
    String conversationId,
  ) async {
    return Text2SqlDraftSnapshot(
      projectId: projectId,
      conversationId: conversationId,
      draftId: 'draft_read_only',
      question: 'Read-only schema check',
      sql: 'SELECT 1',
      status: Text2SqlDraftStatus.ready,
      riskLevel: RiskLevel.low,
      explanation: 'Read-only SQL does not require approval.',
      referencedTables: const [],
      warnings: const [],
      createdAt: '2026-06-09T10:00:00+08:00',
      updatedAt: '2026-06-09T10:00:00+08:00',
    );
  }

  @override
  Future<TestCommandExecutionPlan> planTestCommandExecution(
    String projectPath,
    String workingDirectory,
    String command,
  ) async {
    return TestCommandExecutionPlan(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      normalizedCommand: command,
      decision: TestCommandPlanDecision.requiresApproval,
      riskLevel: RiskLevel.low,
      approvalRequired: false,
      reason: 'No shell/test approval is pending in this fixture.',
    );
  }
}

class MemoryLocalApprovalDecisionStore extends LocalApprovalDecisionStore {
  final List<LocalApprovalDecisionRecord> _records =
      <LocalApprovalDecisionRecord>[];

  @override
  Future<List<LocalApprovalDecisionRecord>> load() async =>
      List.unmodifiable(_records);

  @override
  Future<void> save(List<LocalApprovalDecisionRecord> records) async {
    _records
      ..clear()
      ..addAll(records);
  }

  @override
  Future<LocalApprovalDecisionRecord> recordDecision({
    required LocalPendingApprovalItem item,
    required LocalApprovalDecision decision,
    required String projectId,
    required String conversationId,
    String reason = '',
    String decidedBy = 'local-user',
    String? createdAt,
  }) async {
    final record = LocalApprovalDecisionRecord(
      id: 'approval_decision_${item.id}_${decision.name}',
      approvalItemId: item.id,
      kind: item.kind,
      title: item.title,
      blockedResource: item.blockedResource,
      decision: decision,
      reason: reason,
      decidedBy: decidedBy,
      projectId: projectId,
      conversationId: conversationId,
      createdAt: createdAt ?? '2026-06-02T10:00:00+08:00',
      source: item.source,
    );
    final existingIndex = _records.indexWhere(
      (candidate) => candidate.approvalItemId == record.approvalItemId,
    );
    if (existingIndex >= 0) {
      _records[existingIndex] = record;
    } else {
      _records.add(record);
    }
    return record;
  }

  @override
  Future<Map<String, LocalApprovalDecisionRecord>>
      latestByApprovalItemId() async {
    return Map<String, LocalApprovalDecisionRecord>.unmodifiable({
      for (final record in _records) record.approvalItemId: record,
    });
  }
}

class MemoryLocalProviderExecutionAuditPackageStore
    extends LocalProviderExecutionAuditPackageStore {
  final List<LocalProviderExecutionAuditPackageRecord> _records =
      <LocalProviderExecutionAuditPackageRecord>[];

  @override
  Future<List<LocalProviderExecutionAuditPackageRecord>> load() async =>
      List.unmodifiable(_records);

  @override
  Future<void> save(
    List<LocalProviderExecutionAuditPackageRecord> records,
  ) async {
    _records
      ..clear()
      ..addAll(records);
  }

  @override
  Future<LocalProviderExecutionAuditPackageRecord> recordPreview({
    required LocalProviderExecutionAuditPackagePreview preview,
    required String projectId,
    required String conversationId,
    String? createdAt,
  }) async {
    final record = LocalProviderExecutionAuditPackageRecord(
      id: 'provider_execution_audit_${preview.auditPackageId}',
      auditPackageId: preview.auditPackageId,
      sourcePackageId: preview.fieldByKey('sourcePackageId')?.value ?? '',
      statusLabel: preview.statusLabel,
      targetModelName: preview.targetModelName,
      modelDecision: preview.fieldByKey('modelDecision')?.value ?? '',
      policyStatus: preview.fieldByKey('policyStatus')?.value ?? '',
      projectId: projectId,
      conversationId: conversationId,
      createdAt: createdAt ?? '2026-06-10T12:00:00+08:00',
      fields: preview.fields,
      safetyBoundary: preview.safetyBoundary,
    );
    final existingIndex = _records.indexWhere(
      (candidate) => candidate.auditPackageId == record.auditPackageId,
    );
    if (existingIndex >= 0) {
      _records[existingIndex] = record;
    } else {
      _records.add(record);
    }
    return record;
  }

  @override
  Future<Map<String, LocalProviderExecutionAuditPackageRecord>>
      latestByAuditPackageId() async {
    return Map<String, LocalProviderExecutionAuditPackageRecord>.unmodifiable({
      for (final record in _records) record.auditPackageId: record,
    });
  }
}

class FailingProjectCatalogStore extends LocalProjectCatalogStore {
  const FailingProjectCatalogStore();

  @override
  Future<List<ProjectSummary>> load() async => const <ProjectSummary>[];

  @override
  Future<void> save(List<ProjectSummary> projects) {
    throw const FileSystemException('catalog save failed');
  }
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 20; attempt += 1) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
}

String _sampleImportProjectId(String path) {
  final idSuffix = path.codeUnits.fold<int>(
    0,
    (value, unit) => ((value * 31) + unit) & 0x7fffffff,
  );
  return 'project_sample_import_${idSuffix.toRadixString(16)}';
}

class NativeReadyDesktopClient extends SampleNativeDesktopClient {
  const NativeReadyDesktopClient();

  @override
  NativeRuntimeMode get runtimeMode => NativeRuntimeMode.nativeBridge;
}

class PendingNativeDesktopClient implements NativeDesktopClient {
  const PendingNativeDesktopClient();

  @override
  NativeRuntimeMode get runtimeMode => NativeRuntimeMode.pending;

  @override
  Future<HomeSnapshot> loadHomeSnapshot() => Completer<HomeSnapshot>().future;

  @override
  Future<ModelRuntimeSnapshot> loadModelRuntimeSnapshot() =>
      Completer<ModelRuntimeSnapshot>().future;

  @override
  Future<ProjectSummary> importProject(String path) =>
      Completer<ProjectSummary>().future;

  @override
  Future<FileReadResult> readProjectFile(
          String projectPath, String relativePath) =>
      Completer<FileReadResult>().future;

  @override
  Future<ConversationThread> loadConversationThread(
          String projectId, String conversationId) =>
      Completer<ConversationThread>().future;

  @override
  Future<ExecutionTraceSnapshot> loadExecutionTrace(
          String projectId, String conversationId) =>
      Completer<ExecutionTraceSnapshot>().future;

  @override
  Future<DiffPreviewSnapshot> loadDiffPreview(
          String projectId, String conversationId) =>
      Completer<DiffPreviewSnapshot>().future;

  @override
  Future<ExecutorDryRunResult> dryRunFileWrite(
          String projectId, String conversationId, String approvalItemId,
          {String? decisionId, bool? approved, String? decisionReason}) =>
      Completer<ExecutorDryRunResult>().future;

  @override
  Future<SpecDocumentSnapshot> loadSpecDocument(
          String projectId, String conversationId) =>
      Completer<SpecDocumentSnapshot>().future;

  @override
  Future<DatabaseSchemaSnapshot> loadDatabaseSchema(
          String projectId, String conversationId) =>
      Completer<DatabaseSchemaSnapshot>().future;

  @override
  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
          String projectId, String conversationId) =>
      Completer<Text2SqlDraftSnapshot>().future;

  @override
  Future<TestCommandResultSnapshot> loadTestCommandResult(
          String projectId, String conversationId) =>
      Completer<TestCommandResultSnapshot>().future;

  @override
  Future<TestCommandExecutionPlan> planTestCommandExecution(
          String projectPath, String workingDirectory, String command) =>
      Completer<TestCommandExecutionPlan>().future;

  @override
  Future<TestCommandInvocationPlan> prepareTestCommandInvocation(
          String projectPath, String workingDirectory, String command) =>
      Completer<TestCommandInvocationPlan>().future;

  @override
  Future<ExecutorDryRunResult> dryRunTestCommand(String projectPath,
          String workingDirectory, String command, String approvalItemId,
          {String? decisionId, bool? approved, String? decisionReason}) =>
      Completer<ExecutorDryRunResult>().future;

  @override
  Future<ExecutorDryRunResult> dryRunMcpLaunch({
    required String serverName,
    required String transport,
    String? commandLabel,
    String? urlHost,
    required int toolCount,
    required String riskLabel,
    required String sourcePath,
    required bool trustedLocally,
  }) =>
      Completer<ExecutorDryRunResult>().future;

  @override
  Future<TestCommandRunResult> runTestCommand(
          String projectPath, String workingDirectory, String command,
          {int timeoutMs = 30000}) =>
      Completer<TestCommandRunResult>().future;

  @override
  Future<TestCommandApprovalDecisionRecord> recordTestCommandApprovalDecision(
          String projectPath,
          String workingDirectory,
          String command,
          String approver,
          bool approved,
          String reason) =>
      Completer<TestCommandApprovalDecisionRecord>().future;

  @override
  Stream<List<ExecutionLedgerEvent>> watchExecutionLedger(
          String projectId, String conversationId) =>
      const Stream<List<ExecutionLedgerEvent>>.empty();
}
