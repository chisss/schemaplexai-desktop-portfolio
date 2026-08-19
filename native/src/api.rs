use crate::{
    commands,
    error::DesktopOperationError,
    model::{
        ConversationThread, DatabaseSchemaSnapshot, DiffPreviewSnapshot, ExecutionLedgerEvent,
        ExecutionTraceSnapshot, ExecutorDryRunResult, FileReadResult, HomeSnapshot,
        ModelRuntimeSnapshot, ProjectSummary, SpecDocumentSnapshot,
        TestCommandApprovalDecisionRecord, TestCommandExecutionPlan, TestCommandInvocationPlan,
        TestCommandResultSnapshot, TestCommandRunResult, Text2SqlDraftSnapshot,
    },
};

pub fn boot_home_snapshot() -> HomeSnapshot {
    commands::boot().unwrap_or_else(|_| HomeSnapshot::empty())
}

pub fn model_runtime_snapshot() -> ModelRuntimeSnapshot {
    commands::model_runtime_snapshot()
}

pub fn import_project(path: String) -> Result<ProjectSummary, DesktopOperationError> {
    commands::import_project(path).map_err(DesktopOperationError::from)
}

pub fn read_project_file(
    project_path: String,
    relative_path: String,
) -> Result<FileReadResult, DesktopOperationError> {
    commands::read_project_file(project_path, relative_path).map_err(DesktopOperationError::from)
}

pub fn execution_ledger_events(
    project_id: String,
    conversation_id: String,
) -> Vec<ExecutionLedgerEvent> {
    commands::execution_ledger_events(project_id, conversation_id)
}

pub fn execution_trace_snapshot(
    project_id: String,
    conversation_id: String,
) -> Result<ExecutionTraceSnapshot, DesktopOperationError> {
    Ok(commands::execution_trace_snapshot(
        project_id,
        conversation_id,
    ))
}

pub fn diff_preview(
    project_id: String,
    conversation_id: String,
) -> Result<DiffPreviewSnapshot, DesktopOperationError> {
    Ok(commands::diff_preview(project_id, conversation_id))
}

pub fn dry_run_file_write(
    project_id: String,
    conversation_id: String,
    approval_item_id: String,
    decision_id: Option<String>,
    approved: Option<bool>,
    decision_reason: Option<String>,
) -> Result<ExecutorDryRunResult, DesktopOperationError> {
    commands::dry_run_file_write(
        project_id,
        conversation_id,
        approval_item_id,
        decision_id,
        approved,
        decision_reason,
    )
    .map_err(DesktopOperationError::from)
}

pub fn spec_document_snapshot(
    project_id: String,
    conversation_id: String,
) -> Result<SpecDocumentSnapshot, DesktopOperationError> {
    Ok(commands::spec_document_snapshot(
        project_id,
        conversation_id,
    ))
}

pub fn database_schema_snapshot(
    project_id: String,
    conversation_id: String,
) -> Result<DatabaseSchemaSnapshot, DesktopOperationError> {
    Ok(commands::database_schema_snapshot(
        project_id,
        conversation_id,
    ))
}

pub fn text2sql_draft_snapshot(
    project_id: String,
    conversation_id: String,
) -> Result<Text2SqlDraftSnapshot, DesktopOperationError> {
    Ok(commands::text2sql_draft_snapshot(
        project_id,
        conversation_id,
    ))
}

pub fn test_command_result_snapshot(
    project_id: String,
    conversation_id: String,
) -> Result<TestCommandResultSnapshot, DesktopOperationError> {
    Ok(commands::test_command_result_snapshot(
        project_id,
        conversation_id,
    ))
}

pub fn plan_test_command_execution(
    project_path: String,
    working_directory: String,
    command: String,
) -> Result<TestCommandExecutionPlan, DesktopOperationError> {
    commands::plan_test_command_execution(project_path, working_directory, command)
        .map_err(DesktopOperationError::from)
}

pub fn prepare_test_command_invocation(
    project_path: String,
    working_directory: String,
    command: String,
) -> Result<TestCommandInvocationPlan, DesktopOperationError> {
    commands::prepare_test_command_invocation(project_path, working_directory, command)
        .map_err(DesktopOperationError::from)
}

pub fn dry_run_test_command(
    project_path: String,
    working_directory: String,
    command: String,
    approval_item_id: String,
    decision_id: Option<String>,
    approved: Option<bool>,
    decision_reason: Option<String>,
) -> Result<ExecutorDryRunResult, DesktopOperationError> {
    commands::dry_run_test_command(
        project_path,
        working_directory,
        command,
        approval_item_id,
        decision_id,
        approved,
        decision_reason,
    )
    .map_err(DesktopOperationError::from)
}

pub fn dry_run_mcp_launch(
    server_name: String,
    transport: String,
    command_label: Option<String>,
    url_host: Option<String>,
    tool_count: u32,
    risk_label: String,
    source_path: String,
    trusted_locally: bool,
) -> Result<ExecutorDryRunResult, DesktopOperationError> {
    commands::dry_run_mcp_launch(
        server_name,
        transport,
        command_label,
        url_host,
        tool_count,
        risk_label,
        source_path,
        trusted_locally,
    )
    .map_err(DesktopOperationError::from)
}

pub fn run_test_command(
    project_path: String,
    working_directory: String,
    command: String,
    timeout_ms: u64,
) -> Result<TestCommandRunResult, DesktopOperationError> {
    commands::run_test_command(project_path, working_directory, command, timeout_ms)
        .map_err(DesktopOperationError::from)
}

pub fn record_test_command_approval_decision(
    project_path: String,
    working_directory: String,
    command: String,
    approver: String,
    approved: bool,
    reason: String,
) -> Result<TestCommandApprovalDecisionRecord, DesktopOperationError> {
    commands::record_test_command_approval_decision(
        project_path,
        working_directory,
        command,
        approver,
        approved,
        reason,
    )
    .map_err(DesktopOperationError::from)
}

pub fn conversation_thread(
    project_id: String,
    conversation_id: String,
) -> Result<ConversationThread, DesktopOperationError> {
    Ok(commands::conversation_thread(project_id, conversation_id))
}

#[cfg(test)]
mod tests {
    use super::{
        boot_home_snapshot, conversation_thread, database_schema_snapshot, diff_preview,
        dry_run_file_write, dry_run_mcp_launch, dry_run_test_command, execution_ledger_events,
        execution_trace_snapshot, import_project, model_runtime_snapshot,
        plan_test_command_execution, prepare_test_command_invocation, read_project_file,
        record_test_command_approval_decision, run_test_command, spec_document_snapshot,
        test_command_result_snapshot, text2sql_draft_snapshot,
    };
    use crate::model::{
        DatabaseEngine, DiffApprovalStatus, ExecutionEventKind, ExecutionTracePhase,
        ExecutorDryRunActionKind, ExecutorDryRunDecision, MessageRole, SpecDocumentStatus,
        SpecSectionKind, TestCommandApprovalDecision, TestCommandPlanDecision, TestCommandStatus,
        Text2SqlDraftStatus,
    };
    use crate::policy::RiskLevel;
    use std::fs;

    #[test]
    fn boot_home_snapshot_exposes_home_data_for_bridge() {
        let snapshot = boot_home_snapshot();

        assert!(!snapshot.projects.is_empty());
        assert!(!snapshot.conversations.is_empty());
    }

    #[test]
    fn import_project_exposes_summary_for_bridge() {
        let dir =
            std::env::temp_dir().join(format!("schemaplexai-api-import-{}", std::process::id()));
        fs::create_dir_all(&dir).expect("temp project directory");

        let project = import_project(dir.to_string_lossy().to_string()).expect("project import");

        assert_eq!(
            project.name,
            dir.file_name().unwrap().to_string_lossy().to_string()
        );
        assert_eq!(project.status, "imported");

        fs::remove_dir_all(dir).expect("cleanup temp project directory");
    }

    #[test]
    fn model_runtime_snapshot_exposes_model_route_and_group_data() {
        let snapshot = model_runtime_snapshot();

        assert_eq!(snapshot.default_model_id, "model-gpt-41");
        assert_eq!(snapshot.models.len(), 3);
        assert_eq!(
            snapshot.models[0].input_price_per_thousand_tokens_micros,
            10_000
        );
        assert_eq!(
            snapshot.models[0].output_price_per_thousand_tokens_micros,
            30_000
        );
        assert_eq!(snapshot.groups.len(), 3);
        assert_eq!(
            snapshot.groups[1].routing_strategy,
            crate::model::AiModelRoutingStrategy::ByPerformance
        );
        let budget_group = snapshot
            .groups
            .iter()
            .find(|group| group.id == "group-budget-safe")
            .expect("budget safe model group");
        assert_eq!(
            budget_group.routing_strategy,
            crate::model::AiModelRoutingStrategy::ByPrice
        );
        assert_eq!(budget_group.model_ids[0], "model-deepseek-coder");

        assert_eq!(snapshot.routes.len(), 2);
        assert_eq!(snapshot.routes[0].fallback_model_ids.len(), 2);
        let budget_route = snapshot
            .routes
            .iter()
            .find(|route| route.id == "route-cost-budget")
            .expect("cost budget route");
        assert_eq!(budget_route.match_dimension, "cost_budget");
        assert_eq!(budget_route.primary_model_id, "model-deepseek-coder");
        assert_eq!(budget_route.fallback_model_ids.len(), 2);

        assert_eq!(snapshot.budget.id, "budget-project-monthly");
        assert_eq!(
            snapshot.budget.strategy,
            crate::model::BudgetAdmissionStrategy::Alert
        );
        assert!(snapshot.budget.allowed);
        assert!(snapshot.budget.action_required);
        assert_eq!(snapshot.budget.usage_rate_basis_points, 8_000);
        assert_eq!(snapshot.budget.projected_request_cents, 140);
        assert_eq!(snapshot.budget.fallback_group_id, "group-budget-safe");
    }

    #[test]
    fn boot_home_snapshot_exposes_role_workflows_for_first_p2_users() {
        let snapshot = boot_home_snapshot();

        assert_eq!(snapshot.role_workflows.len(), 4);
        assert_eq!(snapshot.role_workflows[0].role_name, "Product Manager");
        assert_eq!(snapshot.role_workflows[0].task_mode, "spec");
        assert!(snapshot.role_workflows[0]
            .source_capability
            .contains("SpecCreate"));
        assert!(snapshot
            .role_workflows
            .iter()
            .any(|workflow| workflow.role_name == "Data Engineer"
                && workflow.task_mode == "database"));
    }

    #[test]
    fn import_project_returns_structured_error_for_invalid_input() {
        let error = import_project("   ".to_string()).expect_err("empty path should fail");

        assert_eq!(error.code, "invalid_input");
        assert!(error.message.contains("path is required"));
    }

    #[test]
    fn read_project_file_exposes_content_for_bridge() {
        let project =
            std::env::temp_dir().join(format!("schemaplexai-api-read-{}", std::process::id()));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::write(project.join("README.md"), "# Demo").expect("readme file");

        let result = read_project_file(
            project.to_string_lossy().to_string(),
            "README.md".to_string(),
        )
        .expect("file read");

        assert_eq!(result.relative_path, "README.md");
        assert_eq!(result.content, "# Demo");

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn execution_ledger_events_exposes_events_for_bridge() {
        let events = execution_ledger_events(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(events.len(), 5);
        assert_eq!(events[0].kind, ExecutionEventKind::UserPrompt);
        assert_eq!(events[4].kind, ExecutionEventKind::TestResult);
    }

    #[test]
    fn execution_trace_snapshot_exposes_snapshot_for_bridge() {
        let snapshot = execution_trace_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        )
        .expect("execution trace snapshot");

        assert_eq!(snapshot.current_phase, ExecutionTracePhase::Verification);
        assert_eq!(snapshot.steps.len(), 5);
        assert_eq!(snapshot.total_duration_ms, 62_000);
        assert_eq!(snapshot.approval_required_count, 1);
    }

    #[test]
    fn diff_preview_exposes_snapshot_for_bridge() {
        let snapshot = diff_preview(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        )
        .expect("diff preview");

        assert_eq!(snapshot.approval_status, DiffApprovalStatus::Pending);
        assert!(snapshot.approval_required);
        assert_eq!(snapshot.files.len(), 2);
        assert_eq!(snapshot.total_additions, 7);
        assert_eq!(snapshot.total_deletions, 3);
    }

    #[test]
    fn spec_document_snapshot_exposes_snapshot_for_bridge() {
        let snapshot = spec_document_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        )
        .expect("spec document snapshot");

        assert_eq!(snapshot.spec_id, "spec_order_api_validation");
        assert_eq!(snapshot.status, SpecDocumentStatus::Ready);
        assert_eq!(snapshot.sections.len(), 6);
        assert_eq!(snapshot.sections[0].kind, SpecSectionKind::Goal);
        assert_eq!(
            snapshot.sections[3].kind,
            SpecSectionKind::AcceptanceCriteria
        );
    }

    #[test]
    fn database_schema_snapshot_exposes_snapshot_for_bridge() {
        let snapshot =
            database_schema_snapshot("project_data".to_string(), "conv_schema_review".to_string())
                .expect("database schema snapshot");

        assert_eq!(snapshot.datasource_id, "ds_warehouse");
        assert_eq!(snapshot.engine, DatabaseEngine::PostgreSql);
        assert_eq!(snapshot.tables.len(), 3);
        assert_eq!(snapshot.relations.len(), 2);
    }

    #[test]
    fn text2sql_draft_snapshot_exposes_snapshot_for_bridge() {
        let snapshot =
            text2sql_draft_snapshot("project_data".to_string(), "conv_schema_review".to_string())
                .expect("text2sql draft snapshot");

        assert_eq!(snapshot.draft_id, "draft_monthly_revenue_by_customer");
        assert_eq!(snapshot.status, Text2SqlDraftStatus::Ready);
        assert_eq!(snapshot.risk_level, RiskLevel::Medium);
        assert!(snapshot.sql.contains("JOIN orders"));
        assert_eq!(snapshot.referenced_tables.len(), 2);
    }

    #[test]
    fn test_command_result_snapshot_exposes_snapshot_for_bridge() {
        let snapshot = test_command_result_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        )
        .expect("test command result snapshot");

        assert_eq!(snapshot.result_id, "test_order_api_validation");
        assert_eq!(snapshot.status, TestCommandStatus::Passed);
        assert_eq!(snapshot.commands.len(), 2);
        assert_eq!(snapshot.commands[0].exit_code, Some(0));
        assert_eq!(snapshot.total_passed, 34);
        assert_eq!(snapshot.total_failed, 0);
    }

    #[test]
    fn plan_test_command_execution_exposes_plan_for_bridge() {
        let project =
            std::env::temp_dir().join(format!("schemaplexai-api-plan-{}", std::process::id()));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "flutter test test/home_screen_test.dart".to_string(),
        )
        .expect("test command execution plan");

        assert_eq!(plan.decision, TestCommandPlanDecision::RequiresApproval);
        assert_eq!(plan.risk_level, RiskLevel::Medium);
        assert!(plan.approval_required);
        assert_eq!(
            plan.normalized_command,
            "flutter test test/home_screen_test.dart"
        );

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_exposes_plan_for_bridge() {
        let project = std::env::temp_dir().join(format!(
            "schemaplexai-api-invocation-{}",
            std::process::id()
        ));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --release".to_string(),
        )
        .expect("test command invocation plan");

        assert_eq!(plan.executable, "cargo");
        assert_eq!(plan.arguments, vec!["test", "--release"]);
        assert_eq!(plan.risk_level, RiskLevel::Medium);
        assert!(plan.approval_required);
        assert_eq!(plan.normalized_command, "cargo test --release");

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn run_test_command_exposes_result_for_bridge() {
        let project =
            std::env::temp_dir().join(format!("schemaplexai-api-run-{}", std::process::id()));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --help".to_string(),
            5_000,
        )
        .expect("test command run result");

        assert_eq!(result.executable, "cargo");
        assert_eq!(result.arguments, vec!["test", "--help"]);
        assert_eq!(result.status, TestCommandStatus::Passed);
        assert_eq!(result.exit_code, Some(0));
        assert!(!result.timed_out);
        assert!(!result.stdout_summary.is_empty());

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_exposes_record_for_bridge() {
        let project =
            std::env::temp_dir().join(format!("schemaplexai-api-approval-{}", std::process::id()));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let record = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "flutter test test/home_screen_test.dart".to_string(),
            "sunwei".to_string(),
            true,
            "Focused check".to_string(),
        )
        .expect("approval decision record");

        assert!(record.decision_id.starts_with("test_command_decision_"));
        assert_eq!(
            record.normalized_command,
            "flutter test test/home_screen_test.dart"
        );
        assert_eq!(
            record.plan_decision,
            TestCommandPlanDecision::RequiresApproval
        );
        assert_eq!(record.decision, TestCommandApprovalDecision::Approved);
        assert_eq!(record.risk_level, RiskLevel::Medium);
        assert!(record.approved);
        assert_eq!(record.approver, "sunwei");

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn dry_run_file_write_exposes_result_for_bridge() {
        let result = dry_run_file_write(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
            "file_write_approval_order_validation_patch".to_string(),
            Some("approval_decision_bridge".to_string()),
            Some(true),
            Some("Approved locally".to_string()),
        )
        .expect("file write dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WouldExecute);
        assert!(result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_bridge".to_string())
        );
        assert!(result.safety_boundary.contains("No file writes"));
    }

    #[test]
    fn dry_run_test_command_exposes_result_for_bridge() {
        let project = std::env::temp_dir().join(format!(
            "schemaplexai-api-dry-run-test-{}",
            std::process::id()
        ));
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = dry_run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --release".to_string(),
            "shell_test_bridge".to_string(),
            Some("approval_decision_shell_bridge".to_string()),
            Some(true),
            Some("Approved locally".to_string()),
        )
        .expect("test command dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WouldExecute);
        assert!(result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_shell_bridge".to_string())
        );
        assert!(result.safety_boundary.contains("No shell/test command"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn dry_run_mcp_launch_exposes_result_for_bridge() {
        let result = dry_run_mcp_launch(
            "filesystem".to_string(),
            "stdio".to_string(),
            Some("npx".to_string()),
            None,
            4,
            "Medium".to_string(),
            "/workspace/mcp.json".to_string(),
            true,
        )
        .expect("mcp launch dry-run");

        assert_eq!(result.action_kind, ExecutorDryRunActionKind::McpLaunch);
        assert_eq!(result.decision, ExecutorDryRunDecision::WouldExecute);
        assert!(result.would_execute);
        assert!(result.safety_boundary.contains("No MCP process"));
    }

    #[test]
    fn conversation_thread_exposes_thread_for_bridge() {
        let thread = conversation_thread(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        )
        .expect("conversation thread");

        assert_eq!(thread.title, "Refactor order API");
        assert_eq!(thread.messages.len(), 4);
        assert_eq!(thread.messages[0].role, MessageRole::System);
        assert_eq!(thread.messages[2].role, MessageRole::Assistant);
    }
}
