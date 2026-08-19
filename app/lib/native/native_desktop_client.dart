import 'dart:async';

import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/sample_home_data.dart';
import 'package:schemaplexai_desktop/generated/rust/api.dart' as rust_api;

enum NativeRuntimeMode {
  nativeBridge,
  sampleFallback,
  pending,
}

abstract interface class NativeDesktopClient {
  NativeRuntimeMode get runtimeMode;

  Future<HomeSnapshot> loadHomeSnapshot();

  Future<ModelRuntimeSnapshot> loadModelRuntimeSnapshot();

  Future<ProjectSummary> importProject(String path);

  Future<FileReadResult> readProjectFile(
      String projectPath, String relativePath);

  Future<ConversationThread> loadConversationThread(
      String projectId, String conversationId);

  Future<ExecutionTraceSnapshot> loadExecutionTrace(
      String projectId, String conversationId);

  Future<DiffPreviewSnapshot> loadDiffPreview(
      String projectId, String conversationId);

  Future<ExecutorDryRunResult> dryRunFileWrite(
    String projectId,
    String conversationId,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  });

  Future<SpecDocumentSnapshot> loadSpecDocument(
      String projectId, String conversationId);

  Future<DatabaseSchemaSnapshot> loadDatabaseSchema(
      String projectId, String conversationId);

  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
      String projectId, String conversationId);

  Future<TestCommandResultSnapshot> loadTestCommandResult(
      String projectId, String conversationId);

  Future<TestCommandExecutionPlan> planTestCommandExecution(
      String projectPath, String workingDirectory, String command);

  Future<TestCommandInvocationPlan> prepareTestCommandInvocation(
      String projectPath, String workingDirectory, String command);

  Future<ExecutorDryRunResult> dryRunTestCommand(
    String projectPath,
    String workingDirectory,
    String command,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  });

  Future<ExecutorDryRunResult> dryRunMcpLaunch({
    required String serverName,
    required String transport,
    String? commandLabel,
    String? urlHost,
    required int toolCount,
    required String riskLabel,
    required String sourcePath,
    required bool trustedLocally,
  });

  Future<TestCommandRunResult> runTestCommand(
      String projectPath, String workingDirectory, String command,
      {int timeoutMs = 30000});

  Future<TestCommandApprovalDecisionRecord> recordTestCommandApprovalDecision(
    String projectPath,
    String workingDirectory,
    String command,
    String approver,
    bool approved,
    String reason,
  );

  /// P0 emits one ledger snapshot and then closes; P1 may replace this with push updates.
  Stream<List<ExecutionLedgerEvent>> watchExecutionLedger(
      String projectId, String conversationId);
}

class BridgeNativeDesktopClient implements NativeDesktopClient {
  const BridgeNativeDesktopClient();

  @override
  NativeRuntimeMode get runtimeMode => NativeRuntimeMode.nativeBridge;

  @override
  Future<HomeSnapshot> loadHomeSnapshot() {
    return rust_api.bootHomeSnapshot();
  }

  @override
  Future<ModelRuntimeSnapshot> loadModelRuntimeSnapshot() {
    return rust_api.modelRuntimeSnapshot();
  }

  @override
  Future<ProjectSummary> importProject(String path) {
    return rust_api.importProject(path: path);
  }

  @override
  Future<FileReadResult> readProjectFile(
      String projectPath, String relativePath) {
    return rust_api.readProjectFile(
        projectPath: projectPath, relativePath: relativePath);
  }

  @override
  Future<ConversationThread> loadConversationThread(
      String projectId, String conversationId) {
    return rust_api.conversationThread(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<ExecutionTraceSnapshot> loadExecutionTrace(
      String projectId, String conversationId) {
    return rust_api.executionTraceSnapshot(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<DiffPreviewSnapshot> loadDiffPreview(
      String projectId, String conversationId) {
    return rust_api.diffPreview(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<ExecutorDryRunResult> dryRunFileWrite(
    String projectId,
    String conversationId,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) {
    return rust_api.dryRunFileWrite(
      projectId: projectId,
      conversationId: conversationId,
      approvalItemId: approvalItemId,
      decisionId: decisionId,
      approved: approved,
      decisionReason: decisionReason,
    );
  }

  @override
  Future<SpecDocumentSnapshot> loadSpecDocument(
      String projectId, String conversationId) {
    return rust_api.specDocumentSnapshot(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<DatabaseSchemaSnapshot> loadDatabaseSchema(
      String projectId, String conversationId) {
    return rust_api.databaseSchemaSnapshot(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
      String projectId, String conversationId) {
    return rust_api.text2SqlDraftSnapshot(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<TestCommandResultSnapshot> loadTestCommandResult(
      String projectId, String conversationId) {
    return rust_api.testCommandResultSnapshot(
        projectId: projectId, conversationId: conversationId);
  }

  @override
  Future<TestCommandExecutionPlan> planTestCommandExecution(
      String projectPath, String workingDirectory, String command) {
    return rust_api.planTestCommandExecution(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
    );
  }

  @override
  Future<TestCommandInvocationPlan> prepareTestCommandInvocation(
      String projectPath, String workingDirectory, String command) {
    return rust_api.prepareTestCommandInvocation(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
    );
  }

  @override
  Future<ExecutorDryRunResult> dryRunTestCommand(
    String projectPath,
    String workingDirectory,
    String command,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) {
    return rust_api.dryRunTestCommand(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      approvalItemId: approvalItemId,
      decisionId: decisionId,
      approved: approved,
      decisionReason: decisionReason,
    );
  }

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
  }) {
    return rust_api.dryRunMcpLaunch(
      serverName: serverName,
      transport: transport,
      commandLabel: commandLabel,
      urlHost: urlHost,
      toolCount: toolCount,
      riskLabel: riskLabel,
      sourcePath: sourcePath,
      trustedLocally: trustedLocally,
    );
  }

  @override
  Future<TestCommandRunResult> runTestCommand(
      String projectPath, String workingDirectory, String command,
      {int timeoutMs = 30000}) {
    return rust_api.runTestCommand(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      timeoutMs: timeoutMs,
    );
  }

  @override
  Future<TestCommandApprovalDecisionRecord> recordTestCommandApprovalDecision(
    String projectPath,
    String workingDirectory,
    String command,
    String approver,
    bool approved,
    String reason,
  ) {
    return rust_api.recordTestCommandApprovalDecision(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      approver: approver,
      approved: approved,
      reason: reason,
    );
  }

  @override
  Stream<List<ExecutionLedgerEvent>> watchExecutionLedger(
      String projectId, String conversationId) {
    return Stream<List<ExecutionLedgerEvent>>.fromFuture(
      rust_api.executionLedgerEvents(
          projectId: projectId, conversationId: conversationId),
    );
  }
}

class SampleNativeDesktopClient implements NativeDesktopClient {
  const SampleNativeDesktopClient();

  @override
  NativeRuntimeMode get runtimeMode => NativeRuntimeMode.sampleFallback;

  @override
  Future<HomeSnapshot> loadHomeSnapshot() async {
    return sampleHomeSnapshot;
  }

  @override
  Future<ModelRuntimeSnapshot> loadModelRuntimeSnapshot() async {
    return sampleModelRuntimeSnapshot;
  }

  @override
  Future<ProjectSummary> importProject(String path) async {
    return _sampleImportedProject(path);
  }

  @override
  Future<FileReadResult> readProjectFile(
      String projectPath, String relativePath) async {
    return _sampleReadFile(projectPath, relativePath);
  }

  @override
  Future<ConversationThread> loadConversationThread(
      String projectId, String conversationId) async {
    return _sampleConversationThread(projectId, conversationId);
  }

  @override
  Future<ExecutionTraceSnapshot> loadExecutionTrace(
      String projectId, String conversationId) async {
    return _sampleExecutionTrace(projectId, conversationId);
  }

  @override
  Future<DiffPreviewSnapshot> loadDiffPreview(
      String projectId, String conversationId) async {
    return _sampleDiffPreview(projectId, conversationId);
  }

  @override
  Future<ExecutorDryRunResult> dryRunFileWrite(
    String projectId,
    String conversationId,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) async {
    return _sampleFileWriteDryRun(
      projectId,
      conversationId,
      approvalItemId,
      decisionId: decisionId,
      approved: approved,
      decisionReason: decisionReason,
    );
  }

  @override
  Future<SpecDocumentSnapshot> loadSpecDocument(
      String projectId, String conversationId) async {
    return _sampleSpecDocument(projectId, conversationId);
  }

  @override
  Future<DatabaseSchemaSnapshot> loadDatabaseSchema(
      String projectId, String conversationId) async {
    return _sampleDatabaseSchema(projectId, conversationId);
  }

  @override
  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
      String projectId, String conversationId) async {
    return _sampleText2SqlDraft(projectId, conversationId);
  }

  @override
  Future<TestCommandResultSnapshot> loadTestCommandResult(
      String projectId, String conversationId) async {
    return _sampleTestCommandResult(projectId, conversationId);
  }

  @override
  Future<TestCommandExecutionPlan> planTestCommandExecution(
      String projectPath, String workingDirectory, String command) async {
    return _sampleTestCommandExecutionPlan(
        projectPath, workingDirectory, command);
  }

  @override
  Future<TestCommandInvocationPlan> prepareTestCommandInvocation(
      String projectPath, String workingDirectory, String command) async {
    return _sampleTestCommandInvocationPlan(
        projectPath, workingDirectory, command);
  }

  @override
  Future<ExecutorDryRunResult> dryRunTestCommand(
    String projectPath,
    String workingDirectory,
    String command,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) async {
    return _sampleTestCommandDryRun(
      projectPath,
      workingDirectory,
      command,
      approvalItemId,
      decisionId: decisionId,
      approved: approved,
      decisionReason: decisionReason,
    );
  }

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
  }) async {
    return _sampleMcpLaunchDryRun(
      serverName: serverName,
      transport: transport,
      commandLabel: commandLabel,
      urlHost: urlHost,
      toolCount: toolCount,
      riskLabel: riskLabel,
      sourcePath: sourcePath,
      trustedLocally: trustedLocally,
    );
  }

  @override
  Future<TestCommandRunResult> runTestCommand(
      String projectPath, String workingDirectory, String command,
      {int timeoutMs = 30000}) async {
    return _sampleTestCommandRunResult(projectPath, workingDirectory, command);
  }

  @override
  Future<TestCommandApprovalDecisionRecord> recordTestCommandApprovalDecision(
    String projectPath,
    String workingDirectory,
    String command,
    String approver,
    bool approved,
    String reason,
  ) async {
    return _sampleTestCommandApprovalDecisionRecord(
      projectPath,
      workingDirectory,
      command,
      approver,
      approved,
      reason,
    );
  }

  @override
  Stream<List<ExecutionLedgerEvent>> watchExecutionLedger(
      String projectId, String conversationId) {
    return Stream<List<ExecutionLedgerEvent>>.value(
      List<ExecutionLedgerEvent>.unmodifiable(
        _sampleExecutionLedgerEvents(projectId, conversationId),
      ),
    );
  }
}

class SlowNativeDesktopClient implements NativeDesktopClient {
  const SlowNativeDesktopClient();

  @override
  NativeRuntimeMode get runtimeMode => NativeRuntimeMode.sampleFallback;

  @override
  Future<HomeSnapshot> loadHomeSnapshot() {
    return Future<HomeSnapshot>.delayed(
        const Duration(minutes: 1), () => sampleHomeSnapshot);
  }

  @override
  Future<ModelRuntimeSnapshot> loadModelRuntimeSnapshot() {
    return Future<ModelRuntimeSnapshot>.delayed(
        const Duration(minutes: 1), () => sampleModelRuntimeSnapshot);
  }

  @override
  Future<ProjectSummary> importProject(String path) {
    return Future<ProjectSummary>.delayed(
        const Duration(minutes: 1), () => _sampleImportedProject(path));
  }

  @override
  Future<FileReadResult> readProjectFile(
      String projectPath, String relativePath) {
    return Future<FileReadResult>.delayed(const Duration(minutes: 1),
        () => _sampleReadFile(projectPath, relativePath));
  }

  @override
  Future<ConversationThread> loadConversationThread(
      String projectId, String conversationId) {
    return Future<ConversationThread>.delayed(const Duration(minutes: 1),
        () => _sampleConversationThread(projectId, conversationId));
  }

  @override
  Future<ExecutionTraceSnapshot> loadExecutionTrace(
      String projectId, String conversationId) {
    return Future<ExecutionTraceSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleExecutionTrace(projectId, conversationId));
  }

  @override
  Future<DiffPreviewSnapshot> loadDiffPreview(
      String projectId, String conversationId) {
    return Future<DiffPreviewSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleDiffPreview(projectId, conversationId));
  }

  @override
  Future<ExecutorDryRunResult> dryRunFileWrite(
    String projectId,
    String conversationId,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) {
    return Future<ExecutorDryRunResult>.delayed(
      const Duration(minutes: 1),
      () => _sampleFileWriteDryRun(
        projectId,
        conversationId,
        approvalItemId,
        decisionId: decisionId,
        approved: approved,
        decisionReason: decisionReason,
      ),
    );
  }

  @override
  Future<SpecDocumentSnapshot> loadSpecDocument(
      String projectId, String conversationId) {
    return Future<SpecDocumentSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleSpecDocument(projectId, conversationId));
  }

  @override
  Future<DatabaseSchemaSnapshot> loadDatabaseSchema(
      String projectId, String conversationId) {
    return Future<DatabaseSchemaSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleDatabaseSchema(projectId, conversationId));
  }

  @override
  Future<Text2SqlDraftSnapshot> loadText2SqlDraft(
      String projectId, String conversationId) {
    return Future<Text2SqlDraftSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleText2SqlDraft(projectId, conversationId));
  }

  @override
  Future<TestCommandResultSnapshot> loadTestCommandResult(
      String projectId, String conversationId) {
    return Future<TestCommandResultSnapshot>.delayed(const Duration(minutes: 1),
        () => _sampleTestCommandResult(projectId, conversationId));
  }

  @override
  Future<TestCommandExecutionPlan> planTestCommandExecution(
      String projectPath, String workingDirectory, String command) {
    return Future<TestCommandExecutionPlan>.delayed(
      const Duration(minutes: 1),
      () => _sampleTestCommandExecutionPlan(
          projectPath, workingDirectory, command),
    );
  }

  @override
  Future<TestCommandInvocationPlan> prepareTestCommandInvocation(
      String projectPath, String workingDirectory, String command) {
    return Future<TestCommandInvocationPlan>.delayed(
      const Duration(minutes: 1),
      () => _sampleTestCommandInvocationPlan(
          projectPath, workingDirectory, command),
    );
  }

  @override
  Future<ExecutorDryRunResult> dryRunTestCommand(
    String projectPath,
    String workingDirectory,
    String command,
    String approvalItemId, {
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) {
    return Future<ExecutorDryRunResult>.delayed(
      const Duration(minutes: 1),
      () => _sampleTestCommandDryRun(
        projectPath,
        workingDirectory,
        command,
        approvalItemId,
        decisionId: decisionId,
        approved: approved,
        decisionReason: decisionReason,
      ),
    );
  }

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
  }) {
    return Future<ExecutorDryRunResult>.delayed(
      const Duration(minutes: 1),
      () => _sampleMcpLaunchDryRun(
        serverName: serverName,
        transport: transport,
        commandLabel: commandLabel,
        urlHost: urlHost,
        toolCount: toolCount,
        riskLabel: riskLabel,
        sourcePath: sourcePath,
        trustedLocally: trustedLocally,
      ),
    );
  }

  @override
  Future<TestCommandRunResult> runTestCommand(
      String projectPath, String workingDirectory, String command,
      {int timeoutMs = 30000}) {
    return Future<TestCommandRunResult>.delayed(
      const Duration(minutes: 1),
      () => _sampleTestCommandRunResult(projectPath, workingDirectory, command),
    );
  }

  @override
  Future<TestCommandApprovalDecisionRecord> recordTestCommandApprovalDecision(
    String projectPath,
    String workingDirectory,
    String command,
    String approver,
    bool approved,
    String reason,
  ) {
    return Future<TestCommandApprovalDecisionRecord>.delayed(
      const Duration(minutes: 1),
      () => _sampleTestCommandApprovalDecisionRecord(
        projectPath,
        workingDirectory,
        command,
        approver,
        approved,
        reason,
      ),
    );
  }

  @override
  Stream<List<ExecutionLedgerEvent>> watchExecutionLedger(
      String projectId, String conversationId) {
    return Stream<List<ExecutionLedgerEvent>>.fromFuture(
      Future<List<ExecutionLedgerEvent>>.delayed(
        const Duration(minutes: 1),
        () => List<ExecutionLedgerEvent>.unmodifiable(
          _sampleExecutionLedgerEvents(projectId, conversationId),
        ),
      ),
    );
  }
}

ProjectSummary _sampleImportedProject(String path) {
  final segments = path
      .trim()
      .split(RegExp(r'[\\/]'))
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);
  final name = segments.isEmpty ? 'Imported Project' : segments.last;
  final idSuffix = path.codeUnits.fold<int>(
    0,
    (value, unit) => ((value * 31) + unit) & 0x7fffffff,
  );

  return ProjectSummary(
    id: 'project_sample_import_${idSuffix.toRadixString(16)}',
    name: name,
    path: path,
    status: 'imported',
    pendingCount: 0,
  );
}

FileReadResult _sampleReadFile(String projectPath, String relativePath) {
  return FileReadResult(
    projectPath: projectPath,
    relativePath: relativePath,
    absolutePath: '$projectPath/$relativePath',
    content: '# SchemaPlexAI Desktop\n',
    sizeBytes: 24,
  );
}

TestCommandExecutionPlan _sampleTestCommandExecutionPlan(
    String projectPath, String workingDirectory, String command) {
  final normalizedCommand = command.trim();
  final hasCommand = normalizedCommand.isNotEmpty;

  return TestCommandExecutionPlan(
    projectPath: projectPath,
    workingDirectory: workingDirectory,
    command: command,
    normalizedCommand: normalizedCommand,
    decision: hasCommand
        ? TestCommandPlanDecision.requiresApproval
        : TestCommandPlanDecision.rejected,
    riskLevel: RiskLevel.medium,
    approvalRequired: hasCommand,
    reason: hasCommand
        ? 'Test command requires approval before execution.'
        : 'Command is required before planning execution.',
  );
}

TestCommandInvocationPlan _sampleTestCommandInvocationPlan(
    String projectPath, String workingDirectory, String command) {
  final normalizedCommand = command.trim();
  final tokens = normalizedCommand.isEmpty
      ? <String>[]
      : normalizedCommand.split(RegExp(r'\s+'));

  return TestCommandInvocationPlan(
    projectPath: projectPath,
    workingDirectory: workingDirectory,
    command: command,
    normalizedCommand: normalizedCommand,
    executable: tokens.isEmpty ? '' : tokens.first,
    arguments: tokens.length > 1
        ? List<String>.unmodifiable(tokens.skip(1))
        : const [],
    riskLevel: RiskLevel.medium,
    approvalRequired: normalizedCommand.isNotEmpty,
    reason: normalizedCommand.isNotEmpty
        ? 'Prepared no-shell test command invocation.'
        : 'Command is required before preparing invocation.',
  );
}

TestCommandRunResult _sampleTestCommandRunResult(
    String projectPath, String workingDirectory, String command) {
  final invocation =
      _sampleTestCommandInvocationPlan(projectPath, workingDirectory, command);

  return TestCommandRunResult(
    projectPath: invocation.projectPath,
    workingDirectory: invocation.workingDirectory,
    command: invocation.command,
    normalizedCommand: invocation.normalizedCommand,
    executable: invocation.executable.isEmpty ? 'cargo' : invocation.executable,
    arguments:
        invocation.arguments.isEmpty ? const ['test'] : invocation.arguments,
    status: TestCommandStatus.passed,
    exitCode: 0,
    durationMs: 42,
    stdoutSummary: 'Sample test command completed.',
    stderrSummary: '',
    startedAt: '1779926400000',
    finishedAt: '1779926400042',
    timedOut: false,
  );
}

TestCommandApprovalDecisionRecord _sampleTestCommandApprovalDecisionRecord(
  String projectPath,
  String workingDirectory,
  String command,
  String approver,
  bool approved,
  String reason,
) {
  final normalizedCommand = command.trim();
  final trimmedApprover = approver.trim();
  final trimmedReason = reason.trim();
  final decision = approved
      ? TestCommandApprovalDecision.approved
      : TestCommandApprovalDecision.rejected;

  return TestCommandApprovalDecisionRecord(
    decisionId: 'test_command_decision_sample',
    projectPath: projectPath,
    workingDirectory: workingDirectory,
    command: command,
    normalizedCommand: normalizedCommand,
    planDecision: TestCommandPlanDecision.requiresApproval,
    decision: decision,
    riskLevel: RiskLevel.medium,
    approved: approved,
    approver: trimmedApprover.isEmpty ? 'local-user' : trimmedApprover,
    reason: trimmedReason,
    createdAt: '1779926400000',
    summary: approved
        ? '${trimmedApprover.isEmpty ? 'local-user' : trimmedApprover} approved test command "$normalizedCommand" for execution.'
        : '${trimmedApprover.isEmpty ? 'local-user' : trimmedApprover} rejected test command "$normalizedCommand".',
  );
}

List<ExecutionLedgerEvent> _sampleExecutionLedgerEvents(
    String projectId, String conversationId) {
  return [
    ExecutionLedgerEvent(
      id: 'evt_sample_prompt',
      projectId: projectId,
      conversationId: conversationId,
      kind: ExecutionEventKind.userPrompt,
      summary: 'User requested a refactor',
      createdAt: '2026-05-22T10:00:00+08:00',
    ),
    ExecutionLedgerEvent(
      id: 'evt_sample_context',
      projectId: projectId,
      conversationId: conversationId,
      kind: ExecutionEventKind.contextRead,
      summary: 'Read project context',
      createdAt: '2026-05-22T10:00:08+08:00',
    ),
    ExecutionLedgerEvent(
      id: 'evt_sample_tests',
      projectId: projectId,
      conversationId: conversationId,
      kind: ExecutionEventKind.testResult,
      summary: 'Tests passed',
      createdAt: '2026-05-22T10:01:00+08:00',
    ),
  ];
}

ConversationThread _sampleConversationThread(
    String projectId, String conversationId) {
  return ConversationThread(
    projectId: projectId,
    conversationId: conversationId,
    title: 'Refactor order API',
    messages: [
      ConversationMessage(
        id: 'msg_sample_user',
        role: MessageRole.user,
        content: 'Refactor the order API.',
        createdAt: '2026-05-22T10:00:00+08:00',
      ),
      ConversationMessage(
        id: 'msg_sample_assistant',
        role: MessageRole.assistant,
        content: 'I will inspect the project context first.',
        createdAt: '2026-05-22T10:00:05+08:00',
      ),
    ],
  );
}

ExecutionTraceSnapshot _sampleExecutionTrace(
    String projectId, String conversationId) {
  return ExecutionTraceSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    currentPhase: ExecutionTracePhase.verification,
    steps: [
      ExecutionTraceStep(
        id: 'trace_sample_plan',
        phase: ExecutionTracePhase.planning,
        status: ExecutionTraceStepStatus.done,
        summary: 'Prepared implementation plan',
        detail: 'Mapped files, risks, and verification steps.',
        riskLevel: RiskLevel.low,
        approvalRequired: false,
        startedAt: '2026-05-22T10:00:00+08:00',
        finishedAt: '2026-05-22T10:00:06+08:00',
        durationMs: 6000,
      ),
      ExecutionTraceStep(
        id: 'trace_sample_approval',
        phase: ExecutionTracePhase.approvalGate,
        status: ExecutionTraceStepStatus.done,
        summary: 'Requested approval',
        detail: 'Medium-risk file patch required approval.',
        riskLevel: RiskLevel.medium,
        approvalRequired: true,
        startedAt: '2026-05-22T10:00:26+08:00',
        finishedAt: '2026-05-22T10:00:31+08:00',
        durationMs: 5000,
      ),
      ExecutionTraceStep(
        id: 'trace_sample_verify',
        phase: ExecutionTracePhase.verification,
        status: ExecutionTraceStepStatus.done,
        summary: 'Verified focused tests',
        detail: 'Focused tests passed for the local patch.',
        riskLevel: RiskLevel.low,
        approvalRequired: false,
        startedAt: '2026-05-22T10:00:31+08:00',
        finishedAt: '2026-05-22T10:01:02+08:00',
        durationMs: 31000,
      ),
    ],
    totalDurationMs: 42000,
    approvalRequiredCount: 1,
    highRiskCount: 0,
    createdAt: '2026-05-22T10:00:00+08:00',
    updatedAt: '2026-05-22T10:01:02+08:00',
  );
}

DiffPreviewSnapshot _sampleDiffPreview(
    String projectId, String conversationId) {
  return DiffPreviewSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    title: 'Order API validation patch',
    summary: 'Clarify validation errors and add focused unit coverage.',
    approvalId: 'approval_order_validation_patch',
    approvalStatus: DiffApprovalStatus.pending,
    approvalRequired: true,
    riskLevel: RiskLevel.medium,
    files: [
      DiffFile(
        path: 'lib/orders/orders_service.dart',
        changeKind: DiffChangeKind.modified,
        riskLevel: RiskLevel.medium,
        additions: 1,
        deletions: 1,
        hunks: [
          DiffHunk(
            header: '@@ -42,2 +42,2 @@',
            oldStart: 42,
            oldLines: 2,
            newStart: 42,
            newLines: 2,
            lines: [
              DiffLine(
                kind: DiffLineKind.deletion,
                content: "throw ValidationError('invalid order');",
                oldLineNumber: 42,
              ),
              DiffLine(
                kind: DiffLineKind.addition,
                content:
                    "throw ValidationError('order requires a customer id');",
                newLineNumber: 42,
              ),
            ],
          ),
        ],
      ),
    ],
    totalAdditions: 1,
    totalDeletions: 1,
    createdAt: '2026-05-22T10:00:31+08:00',
    updatedAt: '2026-05-22T10:00:45+08:00',
  );
}

ExecutorDryRunResult _sampleFileWriteDryRun(
  String projectId,
  String conversationId,
  String approvalItemId, {
  String? decisionId,
  bool? approved,
  String? decisionReason,
}) {
  final diff = _sampleDiffPreview(projectId, conversationId);
  final decision = _sampleDryRunDecision(approved);
  final wouldExecute = decision == ExecutorDryRunDecision.wouldExecute;

  return ExecutorDryRunResult(
    projectId: projectId,
    conversationId: conversationId,
    actionKind: ExecutorDryRunActionKind.fileWrite,
    actionId: diff.approvalId,
    approvalItemId: approvalItemId,
    consumedDecisionId: approved == null ? null : decisionId,
    decision: decision,
    wouldExecute: wouldExecute,
    riskLevel: diff.riskLevel,
    blockedAction: diff.files.isEmpty
        ? 'Apply patch ${diff.approvalId}'
        : 'Apply patch to ${diff.files.length} file(s)',
    summary: _sampleDryRunSummary('File write', approved, decisionReason),
    safetyBoundary: 'No file writes occur in P2 dry-run mode.',
  );
}

ExecutorDryRunResult _sampleTestCommandDryRun(
  String projectPath,
  String workingDirectory,
  String command,
  String approvalItemId, {
  String? decisionId,
  bool? approved,
  String? decisionReason,
}) {
  final plan = _sampleTestCommandExecutionPlan(
    projectPath,
    workingDirectory,
    command,
  );
  final isPolicyBlocked = plan.decision == TestCommandPlanDecision.rejected ||
      command.contains('&&');
  final decision = isPolicyBlocked
      ? ExecutorDryRunDecision.blockedByPolicy
      : _sampleDryRunDecision(approved);

  return ExecutorDryRunResult(
    projectId: projectPath,
    conversationId: workingDirectory,
    actionKind: ExecutorDryRunActionKind.shellTest,
    actionId: 'test_command_dry_run_sample',
    approvalItemId: approvalItemId,
    consumedDecisionId:
        decision == ExecutorDryRunDecision.blockedByPolicy || approved == null
            ? null
            : decisionId,
    decision: decision,
    wouldExecute: decision == ExecutorDryRunDecision.wouldExecute,
    riskLevel: plan.riskLevel,
    blockedAction: 'Run shell/test command ${plan.normalizedCommand}',
    summary: decision == ExecutorDryRunDecision.blockedByPolicy
        ? 'Shell/test command is blocked by local policy.'
        : _sampleDryRunSummary('Shell/test command', approved, decisionReason),
    safetyBoundary: 'No shell/test command is spawned in P2 dry-run mode.',
  );
}

ExecutorDryRunResult _sampleMcpLaunchDryRun({
  required String serverName,
  required String transport,
  String? commandLabel,
  String? urlHost,
  required int toolCount,
  required String riskLabel,
  required String sourcePath,
  required bool trustedLocally,
}) {
  final name = serverName.trim();
  final normalizedTransport = transport.trim().toLowerCase();
  final actionId =
      'mcp_launch_sample_${name.isEmpty ? 'invalid' : name.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_').toLowerCase()}';
  final riskLevel = _sampleMcpRiskLevel(riskLabel);
  final isRemote = normalizedTransport == 'http' ||
      normalizedTransport == 'https' ||
      normalizedTransport == 'sse';
  final blockedAction = _sampleMcpBlockedAction(
    name: name.isEmpty ? 'unknown' : name,
    transport: normalizedTransport,
    commandLabel: commandLabel,
    urlHost: urlHost,
    toolCount: toolCount,
  );
  final decision = name.isEmpty
      ? ExecutorDryRunDecision.blockedByPolicy
      : !trustedLocally
          ? ExecutorDryRunDecision.waitingForApproval
          : isRemote || normalizedTransport != 'stdio'
              ? ExecutorDryRunDecision.blockedByPolicy
              : ExecutorDryRunDecision.wouldExecute;

  return ExecutorDryRunResult(
    projectId: 'local_tool_trust',
    conversationId: sourcePath,
    actionKind: ExecutorDryRunActionKind.mcpLaunch,
    actionId: actionId,
    approvalItemId: actionId,
    consumedDecisionId: null,
    decision: decision,
    wouldExecute: decision == ExecutorDryRunDecision.wouldExecute,
    riskLevel: riskLevel,
    blockedAction: blockedAction,
    summary: switch (decision) {
      ExecutorDryRunDecision.wouldExecute =>
        "trusted local MCP server '$name' would launch in a future execution phase.",
      ExecutorDryRunDecision.waitingForApproval =>
        "MCP launch for '$name' is waiting for local trust before a future executor can proceed.",
      ExecutorDryRunDecision.blockedByRejection =>
        "MCP launch for '$name' stopped by local rejection.",
      ExecutorDryRunDecision.blockedByPolicy => name.isEmpty
          ? 'MCP launch is blocked because the local manifest has invalid MCP metadata.'
          : "Remote MCP transports for '$name' require a future network probe policy before launch.",
    },
    safetyBoundary:
        'No MCP process is launched in P2 dry-run mode; stdio spawn and HTTP/SSE probes remain disabled.',
  );
}

RiskLevel _sampleMcpRiskLevel(String riskLabel) {
  return switch (riskLabel.trim().toLowerCase()) {
    'high' => RiskLevel.high,
    'low' => RiskLevel.low,
    _ => RiskLevel.medium,
  };
}

String _sampleMcpBlockedAction({
  required String name,
  required String transport,
  String? commandLabel,
  String? urlHost,
  required int toolCount,
}) {
  final target = switch (transport) {
    'stdio' => commandLabel == null || commandLabel.trim().isEmpty
        ? 'redacted stdio command'
        : "redacted command '${commandLabel.trim()}'",
    'http' || 'https' || 'sse' => urlHost == null || urlHost.trim().isEmpty
        ? 'remote MCP endpoint'
        : "remote host '${urlHost.trim()}'",
    _ => "transport '$transport'",
  };
  return "Launch MCP server '$name' via $target with $toolCount declared tool(s)";
}

ExecutorDryRunDecision _sampleDryRunDecision(bool? approved) {
  if (approved == true) {
    return ExecutorDryRunDecision.wouldExecute;
  }
  if (approved == false) {
    return ExecutorDryRunDecision.blockedByRejection;
  }
  return ExecutorDryRunDecision.waitingForApproval;
}

String _sampleDryRunSummary(String label, bool? approved, String? reason) {
  final suffix =
      reason == null || reason.trim().isEmpty ? '' : ': ${reason.trim()}';
  if (approved == true) {
    return '$label would execute after local approval$suffix.';
  }
  if (approved == false) {
    return '$label stopped by local rejection$suffix.';
  }
  return '$label is waiting for local approval.';
}

SpecDocumentSnapshot _sampleSpecDocument(
    String projectId, String conversationId) {
  return SpecDocumentSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    specId: 'spec_order_api_validation',
    title: 'Order API validation spec',
    status: SpecDocumentStatus.ready,
    sections: [
      SpecDocumentSection(
        id: 'spec_order_goal',
        kind: SpecSectionKind.goal,
        title: 'Goal',
        content: 'Make order validation errors easier to diagnose.',
        order: 1,
      ),
      SpecDocumentSection(
        id: 'spec_order_context',
        kind: SpecSectionKind.context,
        title: 'Context',
        content: 'The Billing Service order API returns broad failures.',
        order: 2,
      ),
      SpecDocumentSection(
        id: 'spec_order_acceptance',
        kind: SpecSectionKind.acceptanceCriteria,
        title: 'Acceptance Criteria',
        content: 'Focused unit tests cover validation failures.',
        order: 3,
      ),
    ],
    updatedAt: '2026-05-22T10:00:28+08:00',
  );
}

DatabaseSchemaSnapshot _sampleDatabaseSchema(
    String projectId, String conversationId) {
  return DatabaseSchemaSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    datasourceId: 'ds_warehouse',
    name: 'Warehouse Analytics',
    engine: DatabaseEngine.postgreSql,
    tables: [
      DatabaseSchemaTable(
        name: 'customers',
        description: 'Customer dimension table.',
        columns: [
          DatabaseSchemaColumn(
            name: 'customer_id',
            dataType: 'uuid',
            nullable: false,
            primaryKey: true,
            description: 'Stable customer key.',
          ),
          DatabaseSchemaColumn(
            name: 'segment',
            dataType: 'text',
            nullable: true,
            primaryKey: false,
            description: 'Commercial segment.',
          ),
        ],
      ),
      DatabaseSchemaTable(
        name: 'orders',
        description: 'Order fact table.',
        columns: [
          DatabaseSchemaColumn(
            name: 'order_id',
            dataType: 'uuid',
            nullable: false,
            primaryKey: true,
            description: 'Stable order key.',
          ),
          DatabaseSchemaColumn(
            name: 'customer_id',
            dataType: 'uuid',
            nullable: false,
            primaryKey: false,
            description: 'Owning customer key.',
          ),
        ],
      ),
    ],
    relations: [
      DatabaseSchemaRelation(
        id: 'rel_customers_orders',
        fromTable: 'customers',
        fromColumn: 'customer_id',
        toTable: 'orders',
        toColumn: 'customer_id',
        kind: DatabaseRelationKind.oneToMany,
        description: 'One customer can place many orders.',
      ),
    ],
    updatedAt: '2026-05-22T11:12:30+08:00',
  );
}

Text2SqlDraftSnapshot _sampleText2SqlDraft(
    String projectId, String conversationId) {
  return Text2SqlDraftSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    draftId: 'draft_monthly_revenue_by_customer',
    question: 'Show monthly revenue by customer segment.',
    sql:
        'SELECT c.segment, SUM(o.total_amount) FROM customers c JOIN orders o ON o.customer_id = c.customer_id GROUP BY c.segment;',
    status: Text2SqlDraftStatus.ready,
    riskLevel: RiskLevel.medium,
    explanation: 'Aggregates order revenue by customer segment.',
    referencedTables: ['customers', 'orders'],
    warnings: ['Confirm refund handling.'],
    createdAt: '2026-05-22T11:13:00+08:00',
    updatedAt: '2026-05-22T11:14:00+08:00',
  );
}

TestCommandResultSnapshot _sampleTestCommandResult(
    String projectId, String conversationId) {
  return TestCommandResultSnapshot(
    projectId: projectId,
    conversationId: conversationId,
    resultId: 'test_order_api_validation',
    title: 'Order API validation tests',
    status: TestCommandStatus.passed,
    commands: [
      TestCommandSummary(
        command: 'flutter test test/orders/orders_service_test.dart',
        workingDirectory: '/workspace/billing',
        status: TestCommandStatus.passed,
        exitCode: 0,
        durationMs: 18000,
        stdoutSummary: '34 tests passed; 2 skipped.',
        stderrSummary: '',
        startedAt: '2026-05-22T10:00:44+08:00',
        finishedAt: '2026-05-22T10:01:02+08:00',
      ),
    ],
    totalPassed: 34,
    totalFailed: 0,
    totalSkipped: 2,
    summary: 'Focused validation tests passed.',
    updatedAt: '2026-05-22T10:01:02+08:00',
  );
}
