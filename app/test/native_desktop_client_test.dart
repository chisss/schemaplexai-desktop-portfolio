import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/sample_home_data.dart';
import 'package:schemaplexai_desktop/generated/rust/frb_generated.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

class FakeRustApi extends RustLibApi {
  @override
  Future<HomeSnapshot> crateApiBootHomeSnapshot() async => sampleHomeSnapshot;

  @override
  Future<ModelRuntimeSnapshot> crateApiModelRuntimeSnapshot() async =>
      sampleModelRuntimeSnapshot;

  @override
  Future<ConversationThread> crateApiConversationThread({
    required String projectId,
    required String conversationId,
  }) async {
    return ConversationThread(
      projectId: projectId,
      conversationId: conversationId,
      title: 'Refactor order API',
      messages: [
        ConversationMessage(
          id: 'msg_user',
          role: MessageRole.user,
          content: 'Refactor the order API.',
          createdAt: '2026-05-22T10:00:00+08:00',
        ),
        ConversationMessage(
          id: 'msg_assistant',
          role: MessageRole.assistant,
          content: 'I will inspect the project context first.',
          createdAt: '2026-05-22T10:00:05+08:00',
        ),
      ],
    );
  }

  @override
  Future<List<ExecutionLedgerEvent>> crateApiExecutionLedgerEvents({
    required String projectId,
    required String conversationId,
  }) async {
    return [
      ExecutionLedgerEvent(
        id: 'evt_prompt',
        projectId: projectId,
        conversationId: conversationId,
        kind: ExecutionEventKind.userPrompt,
        summary: 'User requested a refactor',
        createdAt: '2026-05-22T10:00:00+08:00',
      ),
      ExecutionLedgerEvent(
        id: 'evt_tests',
        projectId: projectId,
        conversationId: conversationId,
        kind: ExecutionEventKind.testResult,
        summary: 'Tests passed',
        createdAt: '2026-05-22T10:01:00+08:00',
      ),
    ];
  }

  @override
  Future<ExecutionTraceSnapshot> crateApiExecutionTraceSnapshot({
    required String projectId,
    required String conversationId,
  }) async {
    return ExecutionTraceSnapshot(
      projectId: projectId,
      conversationId: conversationId,
      currentPhase: ExecutionTracePhase.verification,
      steps: [
        ExecutionTraceStep(
          id: 'trace_plan',
          phase: ExecutionTracePhase.planning,
          status: ExecutionTraceStepStatus.done,
          summary: 'Prepared plan',
          detail: 'Mapped files and tests.',
          riskLevel: RiskLevel.low,
          approvalRequired: false,
          startedAt: '2026-05-22T10:00:00+08:00',
          finishedAt: '2026-05-22T10:00:06+08:00',
          durationMs: 6000,
        ),
        ExecutionTraceStep(
          id: 'trace_approval',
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
      ],
      totalDurationMs: 11000,
      approvalRequiredCount: 1,
      highRiskCount: 0,
      createdAt: '2026-05-22T10:00:00+08:00',
      updatedAt: '2026-05-22T10:00:31+08:00',
    );
  }

  @override
  Future<DiffPreviewSnapshot> crateApiDiffPreview({
    required String projectId,
    required String conversationId,
  }) async {
    return DiffPreviewSnapshot(
      projectId: projectId,
      conversationId: conversationId,
      title: 'Order API validation patch',
      summary: 'Clarify validation errors.',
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

  @override
  Future<ExecutorDryRunResult> crateApiDryRunFileWrite({
    required String projectId,
    required String conversationId,
    required String approvalItemId,
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) async {
    return ExecutorDryRunResult(
      projectId: projectId,
      conversationId: conversationId,
      actionKind: ExecutorDryRunActionKind.fileWrite,
      actionId: 'approval_order_validation_patch',
      approvalItemId: approvalItemId,
      consumedDecisionId: decisionId,
      decision: approved == true
          ? ExecutorDryRunDecision.wouldExecute
          : ExecutorDryRunDecision.waitingForApproval,
      wouldExecute: approved == true,
      riskLevel: RiskLevel.medium,
      blockedAction: 'Apply patch to 1 file(s)',
      summary: approved == true
          ? 'File write would execute after local approval.'
          : 'File write is waiting for local approval.',
      safetyBoundary: 'No file writes occur in P2 dry-run mode.',
    );
  }

  @override
  Future<ExecutorDryRunResult> crateApiDryRunMcpLaunch({
    required String serverName,
    required String transport,
    String? commandLabel,
    String? urlHost,
    required int toolCount,
    required String riskLabel,
    required String sourcePath,
    required bool trustedLocally,
  }) async {
    return ExecutorDryRunResult(
      projectId: 'local_tool_trust',
      conversationId: sourcePath,
      actionKind: ExecutorDryRunActionKind.mcpLaunch,
      actionId: 'mcp_launch_fake',
      approvalItemId: 'mcp_launch_fake',
      consumedDecisionId: null,
      decision: trustedLocally
          ? ExecutorDryRunDecision.wouldExecute
          : ExecutorDryRunDecision.waitingForApproval,
      wouldExecute: trustedLocally,
      riskLevel: RiskLevel.medium,
      blockedAction: "Launch MCP server '$serverName'",
      summary: trustedLocally
          ? "trusted local MCP server '$serverName' would launch in a future execution phase."
          : "MCP launch for '$serverName' is waiting for local trust.",
      safetyBoundary: 'No MCP process is launched in P2 dry-run mode.',
    );
  }

  @override
  Future<SpecDocumentSnapshot> crateApiSpecDocumentSnapshot({
    required String projectId,
    required String conversationId,
  }) async {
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
          id: 'spec_order_acceptance',
          kind: SpecSectionKind.acceptanceCriteria,
          title: 'Acceptance Criteria',
          content: 'Focused unit tests cover validation failures.',
          order: 2,
        ),
      ],
      updatedAt: '2026-05-22T10:00:28+08:00',
    );
  }

  @override
  Future<DatabaseSchemaSnapshot> crateApiDatabaseSchemaSnapshot({
    required String projectId,
    required String conversationId,
  }) async {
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

  @override
  Future<Text2SqlDraftSnapshot> crateApiText2SqlDraftSnapshot({
    required String projectId,
    required String conversationId,
  }) async {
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

  @override
  Future<TestCommandResultSnapshot> crateApiTestCommandResultSnapshot({
    required String projectId,
    required String conversationId,
  }) async {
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

  @override
  Future<TestCommandExecutionPlan> crateApiPlanTestCommandExecution({
    required String projectPath,
    required String workingDirectory,
    required String command,
  }) async {
    return TestCommandExecutionPlan(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      normalizedCommand: command.trim(),
      decision: TestCommandPlanDecision.requiresApproval,
      riskLevel: RiskLevel.medium,
      approvalRequired: true,
      reason: 'Test command requires approval before execution.',
    );
  }

  @override
  Future<TestCommandInvocationPlan> crateApiPrepareTestCommandInvocation({
    required String projectPath,
    required String workingDirectory,
    required String command,
  }) async {
    return TestCommandInvocationPlan(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      normalizedCommand: command.trim(),
      executable: 'cargo',
      arguments: ['test', '--release'],
      riskLevel: RiskLevel.medium,
      approvalRequired: true,
      reason: 'Prepared no-shell test command invocation.',
    );
  }

  @override
  Future<ExecutorDryRunResult> crateApiDryRunTestCommand({
    required String projectPath,
    required String workingDirectory,
    required String command,
    required String approvalItemId,
    String? decisionId,
    bool? approved,
    String? decisionReason,
  }) async {
    return ExecutorDryRunResult(
      projectId: projectPath,
      conversationId: workingDirectory,
      actionKind: ExecutorDryRunActionKind.shellTest,
      actionId: 'test_command_dry_run_fake',
      approvalItemId: approvalItemId,
      consumedDecisionId: decisionId,
      decision: approved == true
          ? ExecutorDryRunDecision.wouldExecute
          : ExecutorDryRunDecision.blockedByRejection,
      wouldExecute: approved == true,
      riskLevel: RiskLevel.medium,
      blockedAction: 'Run shell/test command ${command.trim()}',
      summary: approved == true
          ? 'Shell/test command would execute after local approval.'
          : 'Shell/test command stopped by local rejection.',
      safetyBoundary: 'No shell/test command is spawned in P2 dry-run mode.',
    );
  }

  @override
  Future<TestCommandRunResult> crateApiRunTestCommand({
    required String projectPath,
    required String workingDirectory,
    required String command,
    required int timeoutMs,
  }) async {
    return TestCommandRunResult(
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      normalizedCommand: command.trim(),
      executable: 'cargo',
      arguments: ['test', '--help'],
      status: TestCommandStatus.passed,
      exitCode: 0,
      durationMs: 42,
      stdoutSummary: 'Usage: cargo test [OPTIONS]',
      stderrSummary: '',
      startedAt: '1779926400000',
      finishedAt: '1779926400042',
      timedOut: false,
    );
  }

  @override
  Future<TestCommandApprovalDecisionRecord>
      crateApiRecordTestCommandApprovalDecision({
    required String projectPath,
    required String workingDirectory,
    required String command,
    required String approver,
    required bool approved,
    required String reason,
  }) async {
    return TestCommandApprovalDecisionRecord(
      decisionId: 'test_command_decision_fake',
      projectPath: projectPath,
      workingDirectory: workingDirectory,
      command: command,
      normalizedCommand: command.trim(),
      planDecision: TestCommandPlanDecision.requiresApproval,
      decision: approved
          ? TestCommandApprovalDecision.approved
          : TestCommandApprovalDecision.rejected,
      riskLevel: RiskLevel.medium,
      approved: approved,
      approver: approver.trim(),
      reason: reason.trim(),
      createdAt: '1779926400000',
      summary: approved
          ? "${approver.trim()} approved test command '${command.trim()}' for execution."
          : "${approver.trim()} rejected test command '${command.trim()}'.",
    );
  }

  @override
  Future<ProjectSummary> crateApiImportProject({required String path}) async {
    return ProjectSummary(
      id: 'project_imported',
      name: 'Imported Project',
      path: path,
      status: 'imported',
      pendingCount: 0,
    );
  }

  @override
  Future<FileReadResult> crateApiReadProjectFile({
    required String projectPath,
    required String relativePath,
  }) async {
    return FileReadResult(
      projectPath: projectPath,
      relativePath: relativePath,
      absolutePath: '$projectPath/$relativePath',
      content: '# Demo',
      sizeBytes: 6,
    );
  }
}

void main() {
  setUpAll(() => RustLib.initMock(api: FakeRustApi()));
  tearDownAll(RustLib.dispose);

  test('bridge client loads home snapshot from generated API', () async {
    final snapshot = await const BridgeNativeDesktopClient().loadHomeSnapshot();

    expect(snapshot.projects, isNotEmpty);
    expect(snapshot.conversations, isNotEmpty);
    expect(snapshot.pendingActions, isNotEmpty);
    expect(snapshot.roleWorkflows, hasLength(4));
    expect(snapshot.roleWorkflows.first.roleName, 'Product Manager');
    expect(snapshot.roleWorkflows.first.taskMode, 'spec');
    expect(snapshot.roleWorkflows.last.roleName, 'Data Engineer');
    expect(snapshot.roleWorkflows.last.taskMode, 'database');
  });

  test('bridge client loads model runtime snapshot from generated API',
      () async {
    final snapshot =
        await const BridgeNativeDesktopClient().loadModelRuntimeSnapshot();

    expect(snapshot.defaultModelId, 'model-gpt-41');
    expect(snapshot.models, hasLength(3));
    expect(snapshot.models.first.inputPricePerThousandTokensMicros, 10000);
    expect(snapshot.models.first.outputPricePerThousandTokensMicros, 30000);
    expect(snapshot.groups, hasLength(3));
    expect(snapshot.groups.first.modelIds, contains('model-claude-sonnet'));
    expect(
        snapshot.groups.last.routingStrategy, AiModelRoutingStrategy.byPrice);
    final budgetGroup =
        snapshot.groups.firstWhere((group) => group.id == 'group-budget-safe');
    expect(budgetGroup.modelIds.first, 'model-deepseek-coder');

    expect(snapshot.routes, hasLength(2));
    expect(snapshot.routes.first.fallbackModelIds, hasLength(2));
    final budgetRoute =
        snapshot.routes.firstWhere((route) => route.id == 'route-cost-budget');
    expect(budgetRoute.matchDimension, 'cost_budget');
    expect(budgetRoute.primaryModelId, 'model-deepseek-coder');
    expect(snapshot.budget.strategy, BudgetAdmissionStrategy.alert);
    expect(snapshot.budget.allowed, isTrue);
    expect(snapshot.budget.actionRequired, isTrue);
    expect(snapshot.budget.usageRateBasisPoints, 8000);
    expect(snapshot.budget.projectedRequestCents, 140);
    expect(snapshot.budget.fallbackGroupId, 'group-budget-safe');
  });

  test('bridge client imports project through generated API', () async {
    final project =
        await const BridgeNativeDesktopClient().importProject('/workspace/app');

    expect(project.id, 'project_imported');
    expect(project.name, 'Imported Project');
    expect(project.path, '/workspace/app');
    expect(project.status, 'imported');
    expect(project.pendingCount, 0);
  });

  test('bridge client reads project file through generated API', () async {
    final file = await const BridgeNativeDesktopClient()
        .readProjectFile('/workspace/app', 'README.md');

    expect(file.projectPath, '/workspace/app');
    expect(file.relativePath, 'README.md');
    expect(file.absolutePath, '/workspace/app/README.md');
    expect(file.content, '# Demo');
    expect(file.sizeBytes, 6);
  });

  test('bridge client watches execution ledger through generated API',
      () async {
    final emissions = await const BridgeNativeDesktopClient()
        .watchExecutionLedger('project_billing', 'conv_refactor_order_api')
        .toList();
    final events = emissions.single;

    expect(emissions, hasLength(1));
    expect(events, hasLength(2));
    expect(events.first.kind, ExecutionEventKind.userPrompt);
    expect(events.last.kind, ExecutionEventKind.testResult);
  });

  test('bridge client loads conversation thread through generated API',
      () async {
    final thread = await const BridgeNativeDesktopClient()
        .loadConversationThread('project_billing', 'conv_refactor_order_api');

    expect(thread.projectId, 'project_billing');
    expect(thread.conversationId, 'conv_refactor_order_api');
    expect(thread.title, 'Refactor order API');
    expect(thread.messages, hasLength(2));
    expect(thread.messages.first.role, MessageRole.user);
    expect(thread.messages.last.role, MessageRole.assistant);
  });

  test('bridge client loads execution trace through generated API', () async {
    final trace = await const BridgeNativeDesktopClient()
        .loadExecutionTrace('project_billing', 'conv_refactor_order_api');

    expect(trace.projectId, 'project_billing');
    expect(trace.conversationId, 'conv_refactor_order_api');
    expect(trace.currentPhase, ExecutionTracePhase.verification);
    expect(trace.steps, hasLength(2));
    expect(trace.steps.first.status, ExecutionTraceStepStatus.done);
    expect(trace.steps.last.phase, ExecutionTracePhase.approvalGate);
    expect(trace.steps.last.riskLevel, RiskLevel.medium);
    expect(trace.totalDurationMs, 11000);
    expect(trace.approvalRequiredCount, 1);
    expect(trace.highRiskCount, 0);
  });

  test('bridge client loads diff preview through generated API', () async {
    final preview = await const BridgeNativeDesktopClient()
        .loadDiffPreview('project_billing', 'conv_refactor_order_api');

    expect(preview.projectId, 'project_billing');
    expect(preview.conversationId, 'conv_refactor_order_api');
    expect(preview.approvalStatus, DiffApprovalStatus.pending);
    expect(preview.approvalRequired, isTrue);
    expect(preview.riskLevel, RiskLevel.medium);
    expect(preview.files, hasLength(1));
    expect(preview.files.first.changeKind, DiffChangeKind.modified);
    expect(preview.files.first.hunks.first.lines.first.kind,
        DiffLineKind.deletion);
    expect(preview.files.first.hunks.first.lines.last.newLineNumber, 42);
    expect(preview.totalAdditions, 1);
    expect(preview.totalDeletions, 1);
  });

  test('bridge client dry-runs file write through generated API', () async {
    final result = await const BridgeNativeDesktopClient().dryRunFileWrite(
      'project_billing',
      'conv_refactor_order_api',
      'file_write_approval_order_validation_patch',
      decisionId: 'approval_decision_fake',
      approved: true,
      decisionReason: 'Approved locally',
    );

    expect(result.actionKind, ExecutorDryRunActionKind.fileWrite);
    expect(result.decision, ExecutorDryRunDecision.wouldExecute);
    expect(result.wouldExecute, isTrue);
    expect(result.consumedDecisionId, 'approval_decision_fake');
    expect(result.safetyBoundary, contains('No file writes'));
  });

  test('bridge client loads spec document through generated API', () async {
    final snapshot = await const BridgeNativeDesktopClient()
        .loadSpecDocument('project_billing', 'conv_refactor_order_api');

    expect(snapshot.projectId, 'project_billing');
    expect(snapshot.conversationId, 'conv_refactor_order_api');
    expect(snapshot.specId, 'spec_order_api_validation');
    expect(snapshot.status, SpecDocumentStatus.ready);
    expect(snapshot.sections, hasLength(2));
    expect(snapshot.sections.first.kind, SpecSectionKind.goal);
    expect(
      snapshot.sections.last.kind,
      SpecSectionKind.acceptanceCriteria,
    );
  });

  test('bridge client loads database schema through generated API', () async {
    final snapshot = await const BridgeNativeDesktopClient()
        .loadDatabaseSchema('project_data', 'conv_schema_review');

    expect(snapshot.projectId, 'project_data');
    expect(snapshot.conversationId, 'conv_schema_review');
    expect(snapshot.datasourceId, 'ds_warehouse');
    expect(snapshot.engine, DatabaseEngine.postgreSql);
    expect(snapshot.tables, hasLength(2));
    expect(snapshot.tables.first.columns.first.primaryKey, isTrue);
    expect(snapshot.relations.single.kind, DatabaseRelationKind.oneToMany);
  });

  test('bridge client loads text2sql draft through generated API', () async {
    final snapshot = await const BridgeNativeDesktopClient()
        .loadText2SqlDraft('project_data', 'conv_schema_review');

    expect(snapshot.projectId, 'project_data');
    expect(snapshot.conversationId, 'conv_schema_review');
    expect(snapshot.draftId, 'draft_monthly_revenue_by_customer');
    expect(snapshot.status, Text2SqlDraftStatus.ready);
    expect(snapshot.riskLevel, RiskLevel.medium);
    expect(snapshot.sql, contains('JOIN orders'));
    expect(snapshot.referencedTables, ['customers', 'orders']);
    expect(snapshot.warnings, hasLength(1));
  });

  test('bridge client loads test command result through generated API',
      () async {
    final snapshot = await const BridgeNativeDesktopClient()
        .loadTestCommandResult('project_billing', 'conv_refactor_order_api');

    expect(snapshot.projectId, 'project_billing');
    expect(snapshot.conversationId, 'conv_refactor_order_api');
    expect(snapshot.resultId, 'test_order_api_validation');
    expect(snapshot.status, TestCommandStatus.passed);
    expect(snapshot.commands, hasLength(1));
    expect(snapshot.commands.single.exitCode, 0);
    expect(snapshot.totalPassed, 34);
    expect(snapshot.totalFailed, 0);
    expect(snapshot.totalSkipped, 2);
  });

  test('bridge client plans test command execution through generated API',
      () async {
    final plan = await const BridgeNativeDesktopClient()
        .planTestCommandExecution(
            '/workspace/app', '/workspace/app', 'cargo test');

    expect(plan.projectPath, '/workspace/app');
    expect(plan.workingDirectory, '/workspace/app');
    expect(plan.command, 'cargo test');
    expect(plan.normalizedCommand, 'cargo test');
    expect(plan.decision, TestCommandPlanDecision.requiresApproval);
    expect(plan.riskLevel, RiskLevel.medium);
    expect(plan.approvalRequired, isTrue);
    expect(plan.reason, contains('approval'));
  });

  test('bridge client prepares test command invocation through generated API',
      () async {
    final plan = await const BridgeNativeDesktopClient()
        .prepareTestCommandInvocation(
            '/workspace/app', '/workspace/app', 'cargo test --release');

    expect(plan.projectPath, '/workspace/app');
    expect(plan.workingDirectory, '/workspace/app');
    expect(plan.command, 'cargo test --release');
    expect(plan.normalizedCommand, 'cargo test --release');
    expect(plan.executable, 'cargo');
    expect(plan.arguments, ['test', '--release']);
    expect(plan.riskLevel, RiskLevel.medium);
    expect(plan.approvalRequired, isTrue);
    expect(plan.reason, contains('no-shell'));
  });

  test('bridge client dry-runs test command through generated API', () async {
    final result = await const BridgeNativeDesktopClient().dryRunTestCommand(
      '/workspace/app',
      '/workspace/app',
      'cargo test --release',
      'shell_test_cargo_release',
      decisionId: 'approval_decision_shell_fake',
      approved: true,
      decisionReason: 'Approved locally',
    );

    expect(result.actionKind, ExecutorDryRunActionKind.shellTest);
    expect(result.decision, ExecutorDryRunDecision.wouldExecute);
    expect(result.wouldExecute, isTrue);
    expect(result.consumedDecisionId, 'approval_decision_shell_fake');
    expect(result.safetyBoundary, contains('No shell/test command'));
  });

  test('bridge client dry-runs MCP launch through generated API', () async {
    final result = await const BridgeNativeDesktopClient().dryRunMcpLaunch(
      serverName: 'filesystem',
      transport: 'stdio',
      commandLabel: 'npx',
      urlHost: null,
      toolCount: 4,
      riskLabel: 'Medium',
      sourcePath: '/workspace/mcp.json',
      trustedLocally: true,
    );

    expect(result.actionKind, ExecutorDryRunActionKind.mcpLaunch);
    expect(result.decision, ExecutorDryRunDecision.wouldExecute);
    expect(result.wouldExecute, isTrue);
    expect(result.blockedAction, contains('filesystem'));
    expect(result.safetyBoundary, contains('No MCP process'));
  });

  test('bridge client runs test command through generated API', () async {
    final result = await const BridgeNativeDesktopClient().runTestCommand(
      '/workspace/app',
      '/workspace/app',
      'cargo test --help',
      timeoutMs: 5000,
    );

    expect(result.projectPath, '/workspace/app');
    expect(result.workingDirectory, '/workspace/app');
    expect(result.command, 'cargo test --help');
    expect(result.normalizedCommand, 'cargo test --help');
    expect(result.executable, 'cargo');
    expect(result.arguments, ['test', '--help']);
    expect(result.status, TestCommandStatus.passed);
    expect(result.exitCode, 0);
    expect(result.timedOut, isFalse);
    expect(result.stdoutSummary, contains('Usage'));
  });

  test('bridge client records test command approval through generated API',
      () async {
    final record = await const BridgeNativeDesktopClient()
        .recordTestCommandApprovalDecision(
      '/workspace/app',
      '/workspace/app',
      'cargo test',
      'sunwei',
      true,
      'Focused check',
    );

    expect(record.decisionId, 'test_command_decision_fake');
    expect(record.projectPath, '/workspace/app');
    expect(record.workingDirectory, '/workspace/app');
    expect(record.normalizedCommand, 'cargo test');
    expect(record.planDecision, TestCommandPlanDecision.requiresApproval);
    expect(record.decision, TestCommandApprovalDecision.approved);
    expect(record.riskLevel, RiskLevel.medium);
    expect(record.approved, isTrue);
    expect(record.approver, 'sunwei');
    expect(record.reason, 'Focused check');
    expect(record.summary, contains('approved'));
  });
}
