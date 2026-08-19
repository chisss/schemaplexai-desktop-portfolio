import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/widgets/project_list.dart';

void main() {
  const projects = [
    ProjectSummary(
      id: 'project_billing',
      name: 'Billing Service',
      path: '/workspace/billing',
      status: 'indexed 82%',
      pendingCount: 3,
    ),
    ProjectSummary(
      id: 'project_retail_dashboard',
      name: 'Retail Dashboard',
      path: '/workspace/retail-dashboard',
      status: 'recently opened',
      pendingCount: 2,
    ),
  ];

  testWidgets('project list marks the selected project', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProjectList(
            projects: projects,
            selectedProjectId: 'project_retail_dashboard',
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('project-card-project_billing-selected')),
        findsNothing);
    expect(
      find.byKey(const Key('project-card-project_retail_dashboard-selected')),
      findsOneWidget,
    );
  });

  testWidgets('project list reports tapped project', (tester) async {
    ProjectSummary? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectList(
            projects: projects,
            selectedProjectId: 'project_billing',
            onProjectSelected: (project) => selected = project,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Retail Dashboard'));
    await tester.pump();

    expect(selected, projects[1]);
  });
}
