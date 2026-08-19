import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/widgets/prompt_composer.dart';

void main() {
  testWidgets('prompt composer only submits non-empty trimmed intent',
      (tester) async {
    HomeTaskIntent? submitted;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PromptComposer(
            selectedProjectId: 'project_billing',
            selectedProjectName: 'Billing Service',
            selectedProjectPath: '/workspace/billing',
            onSubmit: (intent) => submitted = intent,
          ),
        ),
      ),
    );

    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    final textField = find.byKey(const Key('prompt-composer-input'));

    expect(tester.widget<FilledButton>(submitButton).onPressed, isNull);

    await tester.enterText(textField, '   ');
    await tester.pump();

    expect(tester.widget<FilledButton>(submitButton).onPressed, isNull);

    await tester.enterText(textField, '  Prepare test command runner  ');
    await tester.pump();

    expect(tester.widget<FilledButton>(submitButton).onPressed, isNotNull);

    await tester.tap(find.text('Test'));
    await tester.pump();
    await tester.tap(submitButton);
    await tester.pump();

    expect(submitted, isNotNull);
    expect(submitted!.mode, HomeTaskMode.test);
    expect(submitted!.prompt, 'Prepare test command runner');
    expect(submitted!.projectId, 'project_billing');
    expect(submitted!.projectName, 'Billing Service');
    expect(submitted!.projectPath, '/workspace/billing');
    expect(tester.widget<TextField>(textField).controller!.text, isEmpty);
  });

  testWidgets('prompt composer displays selected project context',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PromptComposer(
            selectedProjectId: 'project_retail_dashboard',
            selectedProjectName: 'Retail Dashboard',
            selectedProjectPath: '/workspace/retail-dashboard',
          ),
        ),
      ),
    );

    expect(find.text('Retail Dashboard'), findsOneWidget);
    expect(find.text('/workspace/retail-dashboard'), findsOneWidget);
  });

  testWidgets('prompt composer disables submit without project context',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PromptComposer(
            selectedProjectId: null,
            selectedProjectName: null,
            selectedProjectPath: null,
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Open this workspace',
    );
    await tester.pump();

    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('prompt-composer-submit')))
          .onPressed,
      isNull,
    );
    expect(find.byKey(const Key('prompt-composer-no-project')), findsOneWidget);
  });

  testWidgets('prompt composer defaults to project mode', (tester) async {
    HomeTaskIntent? submitted;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PromptComposer(
            selectedProjectId: 'project_billing',
            selectedProjectName: 'Billing Service',
            selectedProjectPath: '/workspace/billing',
            onSubmit: (intent) => submitted = intent,
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Open this workspace',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('prompt-composer-submit')));
    await tester.pump();

    expect(submitted, isNotNull);
    expect(submitted!.mode, HomeTaskMode.project);
    expect(submitted!.prompt, 'Open this workspace');
    expect(submitted!.projectId, 'project_billing');
  });

  testWidgets('prompt composer submits selected reasoning effort',
      (tester) async {
    HomeTaskIntent? submitted;
    var selectedReasoningEffort = 'medium';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return PromptComposer(
                selectedProjectId: 'project_billing',
                selectedProjectName: 'Billing Service',
                selectedProjectPath: '/workspace/billing',
                reasoningEffort: selectedReasoningEffort,
                availableReasoningEfforts: const ['low', 'medium', 'high'],
                onReasoningEffortChanged: (value) {
                  setState(() => selectedReasoningEffort = value);
                },
                onSubmit: (intent) => submitted = intent,
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Deep'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Tune model budget',
    );
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pump();
    await tester.tap(submitButton);
    await tester.pump();

    expect(submitted?.reasoningEffort, 'high');
  });

  testWidgets('prompt composer falls back to balanced when high is unavailable',
      (tester) async {
    HomeTaskIntent? submitted;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PromptComposer(
            selectedProjectId: 'project_billing',
            selectedProjectName: 'Billing Service',
            selectedProjectPath: '/workspace/billing',
            reasoningEffort: 'high',
            availableReasoningEfforts: const ['low', 'medium'],
            onSubmit: (intent) => submitted = intent,
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('prompt-composer-input')),
      'Tune model budget',
    );
    final submitButton = find.byKey(const Key('prompt-composer-submit'));
    await tester.ensureVisible(submitButton);
    await tester.pump();
    await tester.tap(submitButton);
    await tester.pump();

    expect(submitted?.reasoningEffort, 'medium');
  });
}
