enum HomeTaskMode {
  project,
  spec,
  database,
  test,
}

class HomeTaskIntent {
  const HomeTaskIntent({
    required this.mode,
    required this.prompt,
    required this.projectId,
    required this.projectName,
    required this.projectPath,
    required this.reasoningEffort,
  });

  final HomeTaskMode mode;
  final String prompt;
  final String projectId;
  final String projectName;
  final String projectPath;
  final String reasoningEffort;
}

extension HomeTaskModeLabel on HomeTaskMode {
  String get label {
    return switch (this) {
      HomeTaskMode.project => 'Project',
      HomeTaskMode.spec => 'Spec',
      HomeTaskMode.database => 'Database',
      HomeTaskMode.test => 'Test',
    };
  }
}
