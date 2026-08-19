use std::{
    borrow::Cow,
    fs,
    io::Read,
    path::Path,
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

use crate::{
    error::DesktopResult,
    ledger::ExecutionLedger,
    model::{
        AiModelGroupProfile, AiModelHealthStatus, AiModelProfile, AiModelRoutePlan,
        AiModelRoutingStrategy, BudgetAdmissionStrategy, ConversationMessage, ConversationSummary,
        ConversationThread, DatabaseEngine, DatabaseRelationKind, DatabaseSchemaColumn,
        DatabaseSchemaRelation, DatabaseSchemaSnapshot, DatabaseSchemaTable, DiffApprovalStatus,
        DiffChangeKind, DiffFile, DiffHunk, DiffLine, DiffLineKind, DiffPreviewSnapshot,
        ExecutionEventKind, ExecutionLedgerEvent, ExecutionTracePhase, ExecutionTraceSnapshot,
        ExecutionTraceStep, ExecutionTraceStepStatus, ExecutorDryRunActionKind,
        ExecutorDryRunDecision, ExecutorDryRunResult, FileReadResult, HomeSnapshot, MessageRole,
        ModelBudgetProfile, ModelRuntimeSnapshot, PendingAction, ProjectSummary,
        RoleWorkflowProfile, RoleWorkflowStep, SpecDocumentSection, SpecDocumentSnapshot,
        SpecDocumentStatus, SpecSectionKind, TestCommandApprovalDecision,
        TestCommandApprovalDecisionRecord, TestCommandExecutionPlan, TestCommandInvocationPlan,
        TestCommandPlanDecision, TestCommandResultSnapshot, TestCommandRunResult,
        TestCommandStatus, TestCommandSummary, Text2SqlDraftSnapshot, Text2SqlDraftStatus,
    },
    policy::RiskLevel,
};

const MAX_READ_FILE_SIZE_BYTES: u64 = 2 * 1024 * 1024;
const MIN_TEST_COMMAND_TIMEOUT_MS: u64 = 1_000;
const MAX_TEST_COMMAND_TIMEOUT_MS: u64 = 300_000;
const MAX_TEST_COMMAND_OUTPUT_BYTES: usize = 64 * 1024;

fn seeded_workspace_path(name: &str) -> String {
    let seed_root = if cfg!(target_os = "windows") {
        std::env::temp_dir()
    } else {
        Path::new("/tmp").to_path_buf()
    };
    let root = seed_root.join("schemaplexai-desktop-seed").join(name);
    if fs::create_dir_all(&root).is_err() {
        return std::env::temp_dir().to_string_lossy().to_string();
    }
    root.to_string_lossy().to_string()
}

pub fn boot() -> DesktopResult<HomeSnapshot> {
    Ok(HomeSnapshot {
        projects: vec![
            ProjectSummary {
                id: "project_billing".to_string(),
                name: "Billing Service".to_string(),
                path: seeded_workspace_path("billing"),
                status: "indexed 82%".to_string(),
                pending_count: 3,
            },
            ProjectSummary {
                id: "project_data".to_string(),
                name: "Data Pipeline".to_string(),
                path: seeded_workspace_path("data-pipeline"),
                status: "schema connected".to_string(),
                pending_count: 1,
            },
        ],
        conversations: vec![ConversationSummary {
            id: "conv_refactor_order_api".to_string(),
            title: "Refactor order API".to_string(),
            project_name: "Billing Service".to_string(),
            updated_at: "2026-05-20T09:00:00+08:00".to_string(),
        }],
        pending_actions: vec![PendingAction {
            id: "act_file_patch".to_string(),
            title: "Approve file patch".to_string(),
            scope: "lib/orders/orders_service.dart".to_string(),
            risk: RiskLevel::Medium,
        }],
        role_workflows: role_workflows(),
    })
}

fn role_workflows() -> Vec<RoleWorkflowProfile> {
    vec![
        RoleWorkflowProfile {
            id: "product_manager".to_string(),
            role_name: "Product Manager".to_string(),
            task_mode: "spec".to_string(),
            headline: "Requirement to Spec".to_string(),
            description: "Turn product intent into a scoped spec draft with acceptance gates."
                .to_string(),
            context_summary: "Uses project, conversation, and approval context before drafting."
                .to_string(),
            source_capability: "SpecCreate, SpecEditor, SpecWorkflowRuntimeService".to_string(),
            primary_artifact: "Spec draft".to_string(),
            approval_summary: "1 spec review gate".to_string(),
            suggested_prompt:
                "Draft a product spec for the selected project, including goal, requirements, acceptance checks, risks, and open questions."
                    .to_string(),
            risk: RiskLevel::Low,
            pending_count: 1,
            steps: role_steps(&[
                ("Collect intent", "Project and conversation context", "Ready"),
                ("Draft spec", "Goal, requirements, acceptance", "Queued"),
                ("Review gate", "Human approval before execution", "Waiting"),
            ]),
        },
        RoleWorkflowProfile {
            id: "backend_fullstack_engineer".to_string(),
            role_name: "Backend / Full-stack Engineer".to_string(),
            task_mode: "project".to_string(),
            headline: "Task to Patch".to_string(),
            description: "Plan a code change, preview the diff, then request explicit approval."
                .to_string(),
            context_summary: "Reads local files and execution trace before any file write.".to_string(),
            source_capability: "AgentRuntime, DiffPreview, PendingToolApprovalService".to_string(),
            primary_artifact: "Patch plan".to_string(),
            approval_summary: "File write approval required".to_string(),
            suggested_prompt:
                "Plan the backend or full-stack change for the selected project, identify files, risks, and verification commands before editing."
                    .to_string(),
            risk: RiskLevel::Medium,
            pending_count: 2,
            steps: role_steps(&[
                ("Inspect context", "Read-only project scan", "Ready"),
                ("Prepare diff", "Patch preview and risk labels", "Queued"),
                ("Approve write", "Explicit file patch gate", "Waiting"),
            ]),
        },
        RoleWorkflowProfile {
            id: "qa_engineer".to_string(),
            role_name: "QA Engineer".to_string(),
            task_mode: "test".to_string(),
            headline: "Change to Tests".to_string(),
            description: "Convert a change request into a safe test plan and captured result."
                .to_string(),
            context_summary: "Uses quality issues, no-shell command planning, and test results."
                .to_string(),
            source_capability: "QualityOverview, QualityGateEvaluator, TestCommandRunner".to_string(),
            primary_artifact: "Test plan".to_string(),
            approval_summary: "Shell command approval required".to_string(),
            suggested_prompt:
                "Create a QA plan for the selected project, list focused test commands, expected signals, and quality gate decisions."
                    .to_string(),
            risk: RiskLevel::Medium,
            pending_count: 1,
            steps: role_steps(&[
                ("Map change", "Quality issue and affected area", "Ready"),
                ("Plan commands", "No-shell invocation preview", "Queued"),
                ("Capture result", "Pass/fail summary and gate", "Waiting"),
            ]),
        },
        RoleWorkflowProfile {
            id: "data_engineer".to_string(),
            role_name: "Data Engineer".to_string(),
            task_mode: "database".to_string(),
            headline: "Schema to Safe SQL".to_string(),
            description: "Inspect schema context and draft read-only SQL with risk review.".to_string(),
            context_summary: "Uses schema snapshots, Text2SQL draft, and SQL risk gates.".to_string(),
            source_capability: "DatabaseText2Sql, DatabaseSourceService, SQL risk policy".to_string(),
            primary_artifact: "SQL draft".to_string(),
            approval_summary: "Write SQL blocked".to_string(),
            suggested_prompt:
                "Draft a safe SQL analysis for the selected project, reference available schema, explain tables, and block destructive statements."
                    .to_string(),
            risk: RiskLevel::High,
            pending_count: 1,
            steps: role_steps(&[
                ("Load schema", "Tables, relations, and columns", "Ready"),
                ("Draft SQL", "Read-only Text2SQL proposal", "Queued"),
                ("Risk review", "Destructive SQL blocked", "Waiting"),
            ]),
        },
    ]
}

fn role_steps(steps: &[(&str, &str, &str)]) -> Vec<RoleWorkflowStep> {
    steps
        .iter()
        .map(|(label, detail, status)| RoleWorkflowStep {
            label: (*label).to_string(),
            detail: (*detail).to_string(),
            status: (*status).to_string(),
        })
        .collect()
}

pub fn model_runtime_snapshot() -> ModelRuntimeSnapshot {
    ModelRuntimeSnapshot {
        default_model_id: "model-gpt-41".to_string(),
        active_route_id: "route-general-reasoning".to_string(),
        updated_at: "2026-05-29T15:05:00+08:00".to_string(),
        models: vec![
            AiModelProfile {
                id: "model-gpt-41".to_string(),
                name: "GPT-4.1 Turbo".to_string(),
                provider: "OpenAI".to_string(),
                provider_code: "openai".to_string(),
                protocol: "openai".to_string(),
                model_id: "gpt-4.1".to_string(),
                use_case: "general_reasoning".to_string(),
                status: "active".to_string(),
                health_status: AiModelHealthStatus::Healthy,
                last_test_status: "success".to_string(),
                last_test_latency_ms: 842,
                runtime_request_count_1m: 18,
                runtime_error_rate_basis_points: 120,
                runtime_p95_latency_ms: 1480,
                input_price_per_thousand_tokens_micros: 10_000,
                output_price_per_thousand_tokens_micros: 30_000,
                max_tokens: 4096,
                context_window_tokens: 32768,
                timeout_seconds: 60,
                retry_count: 2,
                supported_reasoning_efforts: "low,medium,high".to_string(),
                multimodal: true,
            },
            AiModelProfile {
                id: "model-claude-sonnet".to_string(),
                name: "Claude Sonnet".to_string(),
                provider: "Anthropic".to_string(),
                provider_code: "anthropic".to_string(),
                protocol: "anthropic".to_string(),
                model_id: "claude-sonnet".to_string(),
                use_case: "code_generation".to_string(),
                status: "active".to_string(),
                health_status: AiModelHealthStatus::Healthy,
                last_test_status: "success".to_string(),
                last_test_latency_ms: 910,
                runtime_request_count_1m: 11,
                runtime_error_rate_basis_points: 80,
                runtime_p95_latency_ms: 1620,
                input_price_per_thousand_tokens_micros: 8_000,
                output_price_per_thousand_tokens_micros: 24_000,
                max_tokens: 8192,
                context_window_tokens: 200000,
                timeout_seconds: 75,
                retry_count: 2,
                supported_reasoning_efforts: "medium,high".to_string(),
                multimodal: true,
            },
            AiModelProfile {
                id: "model-deepseek-coder".to_string(),
                name: "DeepSeek Coder".to_string(),
                provider: "DeepSeek".to_string(),
                provider_code: "deepseek".to_string(),
                protocol: "openai".to_string(),
                model_id: "deepseek-coder".to_string(),
                use_case: "code_generation".to_string(),
                status: "active".to_string(),
                health_status: AiModelHealthStatus::Degraded,
                last_test_status: "timeout".to_string(),
                last_test_latency_ms: 30250,
                runtime_request_count_1m: 4,
                runtime_error_rate_basis_points: 860,
                runtime_p95_latency_ms: 30120,
                input_price_per_thousand_tokens_micros: 2_000,
                output_price_per_thousand_tokens_micros: 8_000,
                max_tokens: 4096,
                context_window_tokens: 32768,
                timeout_seconds: 45,
                retry_count: 1,
                supported_reasoning_efforts: "low,medium".to_string(),
                multimodal: false,
            },
        ],
        groups: vec![
            AiModelGroupProfile {
                id: "group-general-fallback".to_string(),
                name: "General reasoning fallback".to_string(),
                description: "Primary reasoning model with code-capable fallback.".to_string(),
                routing_strategy: AiModelRoutingStrategy::Manual,
                status: "active".to_string(),
                use_case: "general_reasoning".to_string(),
                model_ids: vec![
                    "model-gpt-41".to_string(),
                    "model-claude-sonnet".to_string(),
                ],
            },
            AiModelGroupProfile {
                id: "group-code-performance".to_string(),
                name: "Code generation performance".to_string(),
                description: "Prefer the lowest-latency healthy code model, then degrade safely."
                    .to_string(),
                routing_strategy: AiModelRoutingStrategy::ByPerformance,
                status: "active".to_string(),
                use_case: "code_generation".to_string(),
                model_ids: vec![
                    "model-claude-sonnet".to_string(),
                    "model-deepseek-coder".to_string(),
                ],
            },
            AiModelGroupProfile {
                id: "group-budget-safe".to_string(),
                name: "Budget safe fallback".to_string(),
                description:
                    "Prefer lower token cost first, then fall back to higher-capacity models."
                        .to_string(),
                routing_strategy: AiModelRoutingStrategy::ByPrice,
                status: "active".to_string(),
                use_case: "cost_budget".to_string(),
                model_ids: vec![
                    "model-deepseek-coder".to_string(),
                    "model-claude-sonnet".to_string(),
                    "model-gpt-41".to_string(),
                ],
            },
        ],
        routes: vec![
            AiModelRoutePlan {
                id: "route-general-reasoning".to_string(),
                name: "General reasoning route".to_string(),
                match_dimension: "task_type".to_string(),
                primary_model_id: "model-gpt-41".to_string(),
                fallback_model_ids: vec![
                    "model-claude-sonnet".to_string(),
                    "model-deepseek-coder".to_string(),
                ],
                trigger_summary: "Fallback on timeout > 30s or error rate >= 20%.".to_string(),
                status: "active".to_string(),
            },
            AiModelRoutePlan {
                id: "route-cost-budget".to_string(),
                name: "Cost budget guard".to_string(),
                match_dimension: "cost_budget".to_string(),
                primary_model_id: "model-deepseek-coder".to_string(),
                fallback_model_ids: vec![
                    "model-claude-sonnet".to_string(),
                    "model-gpt-41".to_string(),
                ],
                trigger_summary: "Prefer lower-cost model when budget utilization >= 80%."
                    .to_string(),
                status: "active".to_string(),
            },
        ],
        budget: ModelBudgetProfile {
            id: "budget-project-monthly".to_string(),
            name: "Project monthly budget".to_string(),
            budget_level: "project".to_string(),
            target_name: "Billing Service".to_string(),
            budget_cycle: "monthly".to_string(),
            currency: "USD".to_string(),
            budget_amount_cents: 12_000,
            used_amount_cents: 9_600,
            remaining_amount_cents: 2_400,
            usage_rate_basis_points: 8_000,
            alert_threshold_basis_points: 8_000,
            hard_limit_basis_points: 10_000,
            projected_request_cents: 140,
            strategy: BudgetAdmissionStrategy::Alert,
            allowed: true,
            action_required: true,
            route_id: "route-cost-budget".to_string(),
            fallback_group_id: "group-budget-safe".to_string(),
            message:
                "Budget usage is at 80%; use the cost_budget route before approving high-cost models."
                    .to_string(),
            cycle_start: "2026-05-01T00:00:00+08:00".to_string(),
            cycle_end: "2026-05-31T23:59:59+08:00".to_string(),
            updated_at: "2026-05-29T15:20:00+08:00".to_string(),
        },
    }
}

pub fn import_project(path: String) -> DesktopResult<ProjectSummary> {
    let trimmed_path = path.trim();
    if trimmed_path.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path is required".to_string(),
        ));
    }

    let canonical_path = Path::new(trimmed_path)
        .canonicalize()
        .map_err(|error| crate::error::DesktopError::InvalidInput(error.to_string()))?;

    if !canonical_path.is_dir() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path must be a directory".to_string(),
        ));
    }

    let name = canonical_path
        .file_name()
        .ok_or_else(|| {
            crate::error::DesktopError::InvalidInput(
                "project path must include a directory name".to_string(),
            )
        })?
        .to_str()
        .ok_or_else(|| {
            crate::error::DesktopError::InvalidInput(
                "project name contains unsupported characters".to_string(),
            )
        })?
        .to_string();
    let normalized_path = canonical_path_to_string(&canonical_path)?;

    Ok(ProjectSummary {
        id: project_id(&name, &normalized_path),
        name,
        path: normalized_path,
        status: "imported".to_string(),
        pending_count: 0,
    })
}

pub fn read_project_file(
    project_path: String,
    relative_path: String,
) -> DesktopResult<FileReadResult> {
    let trimmed_project_path = project_path.trim();
    if trimmed_project_path.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path is required".to_string(),
        ));
    }

    let trimmed_relative_path = relative_path.trim();
    if trimmed_relative_path.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "relative path is required".to_string(),
        ));
    }

    let relative = Path::new(trimmed_relative_path);
    if relative.is_absolute() {
        return Err(crate::error::DesktopError::InvalidInput(
            "relative path must not be absolute".to_string(),
        ));
    }

    let project_root = Path::new(trimmed_project_path)
        .canonicalize()
        .map_err(|error| crate::error::DesktopError::InvalidInput(error.to_string()))?;
    if !project_root.is_dir() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path must be a directory".to_string(),
        ));
    }

    let target_path = project_root
        .join(relative)
        .canonicalize()
        .map_err(|error| crate::error::DesktopError::IoError(error.to_string()))?;

    if !target_path.starts_with(&project_root) {
        return Err(crate::error::DesktopError::InvalidInput(
            "project file must stay inside project".to_string(),
        ));
    }

    if !target_path.is_file() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project file must be a file".to_string(),
        ));
    }

    let metadata = target_path
        .metadata()
        .map_err(|error| crate::error::DesktopError::IoError(error.to_string()))?;
    // Fast-path reject; read_file_with_limit still enforces the final byte limit.
    if metadata.len() > MAX_READ_FILE_SIZE_BYTES {
        return Err(crate::error::DesktopError::FileTooLarge(
            "project file is too large".to_string(),
        ));
    }

    let bytes = read_file_with_limit(&target_path)?;
    let size_bytes = bytes.len() as u64;
    let content = String::from_utf8(bytes).map_err(|_| {
        crate::error::DesktopError::UnsupportedContent("project file must be UTF-8".to_string())
    })?;

    Ok(FileReadResult {
        project_path: canonical_path_to_string(&project_root)?,
        relative_path: trimmed_relative_path.replace('\\', "/"),
        absolute_path: canonical_path_to_string(&target_path)?,
        content,
        size_bytes,
    })
}

pub fn plan_test_command_execution(
    project_path: String,
    working_directory: String,
    command: String,
) -> DesktopResult<TestCommandExecutionPlan> {
    let trimmed_project_path = project_path.trim();
    if trimmed_project_path.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path is required".to_string(),
        ));
    }

    let trimmed_working_directory = working_directory.trim();
    if trimmed_working_directory.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "working directory is required".to_string(),
        ));
    }

    let normalized_command = command.trim().to_string();
    if normalized_command.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "command is required".to_string(),
        ));
    }

    let project_root = Path::new(trimmed_project_path)
        .canonicalize()
        .map_err(|error| crate::error::DesktopError::InvalidInput(error.to_string()))?;
    if !project_root.is_dir() {
        return Err(crate::error::DesktopError::InvalidInput(
            "project path must be a directory".to_string(),
        ));
    }

    let working_root = Path::new(trimmed_working_directory)
        .canonicalize()
        .map_err(|error| crate::error::DesktopError::InvalidInput(error.to_string()))?;
    if !working_root.is_dir() {
        return Err(crate::error::DesktopError::InvalidInput(
            "working directory must be a directory".to_string(),
        ));
    }

    if !working_root.starts_with(&project_root) {
        return Err(crate::error::DesktopError::InvalidInput(
            "working directory must stay inside project".to_string(),
        ));
    }

    let project_path = canonical_path_to_string(&project_root)?;
    let working_directory = canonical_path_to_string(&working_root)?;

    if has_blocked_shell_pattern(&normalized_command) {
        return Ok(TestCommandExecutionPlan {
            project_path,
            working_directory,
            command,
            normalized_command,
            decision: TestCommandPlanDecision::Rejected,
            risk_level: RiskLevel::High,
            approval_required: false,
            reason: "Command contains a blocked shell pattern.".to_string(),
        });
    }

    if !is_allowed_test_command(&normalized_command) {
        return Ok(TestCommandExecutionPlan {
            project_path,
            working_directory,
            command,
            normalized_command,
            decision: TestCommandPlanDecision::Rejected,
            risk_level: RiskLevel::Medium,
            approval_required: false,
            reason: "Command is not an allowed test command.".to_string(),
        });
    }

    Ok(TestCommandExecutionPlan {
        project_path,
        working_directory,
        command,
        normalized_command,
        decision: TestCommandPlanDecision::RequiresApproval,
        risk_level: RiskLevel::Medium,
        approval_required: true,
        reason: "Test command requires approval before execution.".to_string(),
    })
}

pub fn record_test_command_approval_decision(
    project_path: String,
    working_directory: String,
    command: String,
    approver: String,
    approved: bool,
    reason: String,
) -> DesktopResult<TestCommandApprovalDecisionRecord> {
    let approver = approver.trim().to_string();
    if approver.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "approver is required".to_string(),
        ));
    }

    if approver.chars().count() > 128 {
        return Err(crate::error::DesktopError::InvalidInput(
            "approver must be at most 128 characters".to_string(),
        ));
    }

    let reason = reason.trim().to_string();
    let plan = plan_test_command_execution(project_path, working_directory, command)?;
    if approved && plan.decision == TestCommandPlanDecision::Rejected {
        return Err(crate::error::DesktopError::InvalidInput(
            "system rejected test command cannot be approved".to_string(),
        ));
    }

    let decision = if approved {
        TestCommandApprovalDecision::Approved
    } else {
        TestCommandApprovalDecision::Rejected
    };

    let summary = test_command_approval_summary(
        &approver,
        &plan.normalized_command,
        &plan.decision,
        approved,
    );

    let created_at = current_unix_millis_string();

    Ok(TestCommandApprovalDecisionRecord {
        decision_id: test_command_decision_id(&plan, &approver, approved, &reason, &created_at),
        project_path: plan.project_path,
        working_directory: plan.working_directory,
        command: plan.command,
        normalized_command: plan.normalized_command,
        plan_decision: plan.decision,
        decision,
        risk_level: plan.risk_level,
        approved,
        approver,
        reason,
        created_at,
        summary,
    })
}

pub fn prepare_test_command_invocation(
    project_path: String,
    working_directory: String,
    command: String,
) -> DesktopResult<TestCommandInvocationPlan> {
    let plan = plan_test_command_execution(project_path, working_directory, command)?;
    if plan.decision == TestCommandPlanDecision::Rejected {
        return Err(crate::error::DesktopError::InvalidInput(
            "rejected test command cannot be prepared for invocation".to_string(),
        ));
    }

    let tokens = tokenize_invocation_command(&plan.normalized_command)?;
    validate_invocation_tokens(&tokens)?;

    Ok(TestCommandInvocationPlan {
        project_path: plan.project_path,
        working_directory: plan.working_directory,
        command: plan.command,
        normalized_command: plan.normalized_command,
        executable: tokens[0].clone(),
        arguments: tokens[1..].to_vec(),
        risk_level: plan.risk_level,
        approval_required: plan.approval_required,
        reason: "Prepared no-shell test command invocation from approved test command plan."
            .to_string(),
    })
}

pub fn run_test_command(
    project_path: String,
    working_directory: String,
    command: String,
    timeout_ms: u64,
) -> DesktopResult<TestCommandRunResult> {
    if !(MIN_TEST_COMMAND_TIMEOUT_MS..=MAX_TEST_COMMAND_TIMEOUT_MS).contains(&timeout_ms) {
        return Err(crate::error::DesktopError::InvalidInput(format!(
            "timeout must be between {MIN_TEST_COMMAND_TIMEOUT_MS} and {MAX_TEST_COMMAND_TIMEOUT_MS} milliseconds"
        )));
    }

    let invocation = prepare_test_command_invocation(project_path, working_directory, command)?;
    let started_at = current_unix_millis_string();
    let execution = execute_command_internal(
        &invocation.executable,
        &invocation.arguments,
        &invocation.working_directory,
        timeout_ms,
        MAX_TEST_COMMAND_OUTPUT_BYTES,
    )?;
    let finished_at = current_unix_millis_string();

    Ok(TestCommandRunResult {
        project_path: invocation.project_path,
        working_directory: invocation.working_directory,
        command: invocation.command,
        normalized_command: invocation.normalized_command,
        executable: invocation.executable,
        arguments: invocation.arguments,
        status: execution.status,
        exit_code: execution.exit_code,
        duration_ms: execution.duration_ms,
        stdout_summary: execution.stdout_summary,
        stderr_summary: execution.stderr_summary,
        started_at,
        finished_at,
        timed_out: execution.timed_out,
    })
}

pub fn dry_run_file_write(
    project_id: String,
    conversation_id: String,
    approval_item_id: String,
    decision_id: Option<String>,
    approved: Option<bool>,
    decision_reason: Option<String>,
) -> DesktopResult<ExecutorDryRunResult> {
    let diff = diff_preview(project_id, conversation_id);
    let blocked_action = diff_file_write_blocked_action(&diff);
    let safety_boundary =
        "No file writes occur in P2 dry-run mode; patch application remains disabled.".to_string();

    if !diff.approval_required {
        return Ok(ExecutorDryRunResult {
            project_id: diff.project_id,
            conversation_id: diff.conversation_id,
            action_kind: ExecutorDryRunActionKind::FileWrite,
            action_id: diff.approval_id,
            approval_item_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::WouldExecute,
            would_execute: true,
            risk_level: diff.risk_level,
            blocked_action,
            summary: "File write does not require local approval; executor would proceed in a future execution phase.".to_string(),
            safety_boundary,
        });
    }

    let (decision, would_execute, consumed_decision_id, summary) = approval_dry_run_decision(
        approved,
        decision_id,
        "File write",
        decision_reason.as_deref(),
    );

    Ok(ExecutorDryRunResult {
        project_id: diff.project_id,
        conversation_id: diff.conversation_id,
        action_kind: ExecutorDryRunActionKind::FileWrite,
        action_id: diff.approval_id,
        approval_item_id,
        consumed_decision_id,
        decision,
        would_execute,
        risk_level: diff.risk_level,
        blocked_action,
        summary,
        safety_boundary,
    })
}

pub fn dry_run_test_command(
    project_path: String,
    working_directory: String,
    command: String,
    approval_item_id: String,
    decision_id: Option<String>,
    approved: Option<bool>,
    decision_reason: Option<String>,
) -> DesktopResult<ExecutorDryRunResult> {
    let plan = plan_test_command_execution(project_path, working_directory, command)?;
    let action_id = format!(
        "test_command_dry_run_{}",
        fnv1a_64(plan.normalized_command.as_bytes())
    );
    let safety_boundary =
        "No shell/test command is spawned in P2 dry-run mode; execution remains disabled."
            .to_string();

    if plan.decision == TestCommandPlanDecision::Rejected {
        return Ok(ExecutorDryRunResult {
            project_id: plan.project_path.clone(),
            conversation_id: plan.working_directory.clone(),
            action_kind: ExecutorDryRunActionKind::ShellTest,
            action_id,
            approval_item_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::BlockedByPolicy,
            would_execute: false,
            risk_level: plan.risk_level,
            blocked_action: format!("Run shell/test command '{}'", plan.normalized_command),
            summary: format!(
                "Shell/test command is blocked by local policy: {}",
                plan.reason
            ),
            safety_boundary,
        });
    }

    let invocation = prepare_test_command_invocation(
        plan.project_path.clone(),
        plan.working_directory.clone(),
        plan.command.clone(),
    )?;
    let blocked_action = format!("Run shell/test command '{}'", invocation.normalized_command);
    let (decision, would_execute, consumed_decision_id, summary) = approval_dry_run_decision(
        approved,
        decision_id,
        "Shell/test command",
        decision_reason.as_deref(),
    );

    Ok(ExecutorDryRunResult {
        project_id: invocation.project_path,
        conversation_id: invocation.working_directory,
        action_kind: ExecutorDryRunActionKind::ShellTest,
        action_id,
        approval_item_id,
        consumed_decision_id,
        decision,
        would_execute,
        risk_level: invocation.risk_level,
        blocked_action,
        summary,
        safety_boundary,
    })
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
) -> DesktopResult<ExecutorDryRunResult> {
    let name = server_name.trim();
    let normalized_transport = transport.trim().to_ascii_lowercase();
    let risk_level = mcp_risk_from_label(&risk_label);
    let action_id = format!(
        "mcp_launch_{}",
        fnv1a_64(format!("{name}|{}|{source_path}", normalized_transport).as_bytes())
    );
    let safety_boundary =
        "No MCP process is launched in P2 dry-run mode; stdio spawn and HTTP/SSE probes remain disabled."
            .to_string();

    if name.is_empty() {
        return Ok(ExecutorDryRunResult {
            project_id: "local_tool_trust".to_string(),
            conversation_id: source_path,
            action_kind: ExecutorDryRunActionKind::McpLaunch,
            action_id: action_id.clone(),
            approval_item_id: action_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::BlockedByPolicy,
            would_execute: false,
            risk_level,
            blocked_action: "Launch MCP server with invalid local metadata".to_string(),
            summary: "MCP launch is blocked because the local manifest is missing a server name."
                .to_string(),
            safety_boundary,
        });
    }

    let blocked_action = mcp_launch_blocked_action(
        name,
        &normalized_transport,
        command_label.as_deref(),
        url_host.as_deref(),
        tool_count,
    );

    if !matches!(
        normalized_transport.as_str(),
        "stdio" | "http" | "https" | "sse"
    ) {
        return Ok(ExecutorDryRunResult {
            project_id: "local_tool_trust".to_string(),
            conversation_id: source_path,
            action_kind: ExecutorDryRunActionKind::McpLaunch,
            action_id: action_id.clone(),
            approval_item_id: action_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::BlockedByPolicy,
            would_execute: false,
            risk_level,
            blocked_action,
            summary: format!(
                "MCP launch is blocked by local policy: unsupported transport '{}'.",
                normalized_transport
            ),
            safety_boundary,
        });
    }

    if !trusted_locally {
        return Ok(ExecutorDryRunResult {
            project_id: "local_tool_trust".to_string(),
            conversation_id: source_path,
            action_kind: ExecutorDryRunActionKind::McpLaunch,
            action_id: action_id.clone(),
            approval_item_id: action_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::WaitingForApproval,
            would_execute: false,
            risk_level,
            blocked_action,
            summary: format!(
                "MCP launch for '{name}' is waiting for local trust before a future executor can proceed."
            ),
            safety_boundary,
        });
    }

    if normalized_transport != "stdio" {
        return Ok(ExecutorDryRunResult {
            project_id: "local_tool_trust".to_string(),
            conversation_id: source_path,
            action_kind: ExecutorDryRunActionKind::McpLaunch,
            action_id: action_id.clone(),
            approval_item_id: action_id,
            consumed_decision_id: None,
            decision: ExecutorDryRunDecision::BlockedByPolicy,
            would_execute: false,
            risk_level,
            blocked_action,
            summary: format!(
                "Remote MCP transports for '{name}' require a future network probe policy before launch."
            ),
            safety_boundary,
        });
    }

    Ok(ExecutorDryRunResult {
        project_id: "local_tool_trust".to_string(),
        conversation_id: source_path,
        action_kind: ExecutorDryRunActionKind::McpLaunch,
        action_id: action_id.clone(),
        approval_item_id: action_id,
        consumed_decision_id: None,
        decision: ExecutorDryRunDecision::WouldExecute,
        would_execute: true,
        risk_level,
        blocked_action,
        summary: format!(
            "trusted local MCP server '{name}' would launch in a future execution phase."
        ),
        safety_boundary,
    })
}

fn approval_dry_run_decision(
    approved: Option<bool>,
    decision_id: Option<String>,
    label: &str,
    reason: Option<&str>,
) -> (ExecutorDryRunDecision, bool, Option<String>, String) {
    match approved {
        Some(true) => (
            ExecutorDryRunDecision::WouldExecute,
            true,
            decision_id,
            format!(
                "{label} would execute after local approval{}.",
                dry_run_reason_suffix(reason)
            ),
        ),
        Some(false) => (
            ExecutorDryRunDecision::BlockedByRejection,
            false,
            decision_id,
            format!(
                "{label} stopped by local rejection{}.",
                dry_run_reason_suffix(reason)
            ),
        ),
        None => (
            ExecutorDryRunDecision::WaitingForApproval,
            false,
            None,
            format!("{label} is waiting for local approval."),
        ),
    }
}

fn dry_run_reason_suffix(reason: Option<&str>) -> String {
    let reason = reason.unwrap_or("").trim();
    if reason.is_empty() {
        String::new()
    } else {
        format!(": {reason}")
    }
}

fn diff_file_write_blocked_action(diff: &DiffPreviewSnapshot) -> String {
    if diff.files.is_empty() {
        return format!("Apply patch '{}'", diff.approval_id);
    }
    let file_list = diff
        .files
        .iter()
        .map(|file| file.path.as_str())
        .collect::<Vec<_>>()
        .join(", ");
    format!("Apply patch to {} file(s): {file_list}", diff.files.len())
}

fn mcp_risk_from_label(risk_label: &str) -> RiskLevel {
    match risk_label.trim().to_ascii_lowercase().as_str() {
        "high" => RiskLevel::High,
        "medium" => RiskLevel::Medium,
        "low" => RiskLevel::Low,
        _ => RiskLevel::Medium,
    }
}

fn mcp_launch_blocked_action(
    name: &str,
    transport: &str,
    command_label: Option<&str>,
    url_host: Option<&str>,
    tool_count: u32,
) -> String {
    let target = match transport {
        "stdio" => command_label
            .filter(|value| !value.trim().is_empty())
            .map(|value| format!("redacted command '{value}'"))
            .unwrap_or_else(|| "redacted stdio command".to_string()),
        "http" | "https" | "sse" => url_host
            .filter(|value| !value.trim().is_empty())
            .map(|value| format!("remote host '{value}'"))
            .unwrap_or_else(|| "remote MCP endpoint".to_string()),
        _ => format!("transport '{transport}'"),
    };
    format!("Launch MCP server '{name}' via {target} with {tool_count} declared tool(s)")
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct CommandExecutionOutput {
    status: TestCommandStatus,
    exit_code: Option<i32>,
    duration_ms: u64,
    stdout_summary: String,
    stderr_summary: String,
    timed_out: bool,
}

fn execute_command_internal(
    executable: &str,
    arguments: &[String],
    working_directory: &str,
    timeout_ms: u64,
    max_output_bytes: usize,
) -> DesktopResult<CommandExecutionOutput> {
    let start = Instant::now();
    let mut child = Command::new(executable)
        .args(arguments)
        .current_dir(working_directory)
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|error| crate::error::DesktopError::IoError(error.to_string()))?;

    let stdout_handle = child
        .stdout
        .take()
        .map(|stdout| thread::spawn(move || read_output_summary(stdout, max_output_bytes)));
    let stderr_handle = child
        .stderr
        .take()
        .map(|stderr| thread::spawn(move || read_output_summary(stderr, max_output_bytes)));

    let timeout = Duration::from_millis(timeout_ms);
    let mut timed_out = false;
    let exit_code;

    loop {
        match child.try_wait() {
            Ok(Some(status)) => {
                exit_code = status.code();
                break;
            }
            Ok(None) if start.elapsed() >= timeout => {
                timed_out = true;
                let _ = child.kill();
                let _ = child.wait();
                exit_code = None;
                break;
            }
            Ok(None) => thread::sleep(Duration::from_millis(25)),
            Err(error) => {
                let _ = child.kill();
                let _ = child.wait();
                return Err(crate::error::DesktopError::IoError(error.to_string()));
            }
        }
    }

    let stdout_summary = join_output_reader(stdout_handle);
    let stderr_summary = join_output_reader(stderr_handle);
    let duration_ms = start.elapsed().as_millis().min(u128::from(u64::MAX)) as u64;
    let status = if timed_out {
        TestCommandStatus::TimedOut
    } else if exit_code == Some(0) {
        TestCommandStatus::Passed
    } else {
        TestCommandStatus::Failed
    };

    Ok(CommandExecutionOutput {
        status,
        exit_code,
        duration_ms,
        stdout_summary,
        stderr_summary,
        timed_out,
    })
}

fn join_output_reader(handle: Option<thread::JoinHandle<String>>) -> String {
    handle
        .and_then(|handle| handle.join().ok())
        .unwrap_or_default()
}

fn read_output_summary(mut reader: impl Read, max_output_bytes: usize) -> String {
    let mut stored = Vec::new();
    let mut truncated = false;
    let mut buffer = [0u8; 8192];

    loop {
        match reader.read(&mut buffer) {
            Ok(0) => break,
            Ok(read_bytes) => {
                let remaining = max_output_bytes.saturating_sub(stored.len());
                if remaining > 0 {
                    stored.extend_from_slice(&buffer[..read_bytes.min(remaining)]);
                }
                if read_bytes > remaining {
                    truncated = true;
                }
            }
            Err(error) => {
                if !stored.ends_with(b"\n") && !stored.is_empty() {
                    stored.push(b'\n');
                }
                stored.extend_from_slice(format!("[read error: {error}]").as_bytes());
                break;
            }
        }
    }

    let mut summary = String::from_utf8_lossy(&stored).into_owned();
    if truncated {
        if !summary.ends_with('\n') && !summary.is_empty() {
            summary.push('\n');
        }
        summary.push_str(&format!(
            "[truncated] output exceeded {max_output_bytes} bytes"
        ));
    }
    summary
}

fn tokenize_invocation_command(command: &str) -> DesktopResult<Vec<String>> {
    let mut tokens = Vec::new();
    let mut current = String::new();
    let mut active_quote: Option<char> = None;
    let mut token_started = false;

    for character in command.chars() {
        if let Some(quote) = active_quote {
            if character == quote {
                active_quote = None;
            } else {
                current.push(character);
            }
            continue;
        }

        if character == '\'' || character == '"' {
            active_quote = Some(character);
            token_started = true;
        } else if character.is_whitespace() {
            if token_started {
                tokens.push(std::mem::take(&mut current));
                token_started = false;
            }
        } else {
            current.push(character);
            token_started = true;
        }
    }

    if active_quote.is_some() {
        return Err(crate::error::DesktopError::InvalidInput(
            "command contains an unterminated quoted argument".to_string(),
        ));
    }

    if token_started {
        tokens.push(current);
    }

    if tokens.is_empty() {
        return Err(crate::error::DesktopError::InvalidInput(
            "command produced no invocation tokens".to_string(),
        ));
    }

    Ok(tokens)
}

fn validate_invocation_tokens(tokens: &[String]) -> DesktopResult<()> {
    let executable = tokens.first().map(String::as_str).ok_or_else(|| {
        crate::error::DesktopError::InvalidInput(
            "command produced no invocation tokens".to_string(),
        )
    })?;
    let args = &tokens[1..];

    let valid = match executable {
        "flutter" | "dart" | "cargo" | "go" => args.first().is_some_and(|arg| arg == "test"),
        "npm" | "pnpm" => {
            args.first().is_some_and(|arg| arg == "test")
                || (args.first().is_some_and(|arg| arg == "run")
                    && args.get(1).is_some_and(|arg| arg == "test"))
        }
        "pytest" => true,
        _ => false,
    };

    if valid {
        Ok(())
    } else {
        Err(crate::error::DesktopError::InvalidInput(
            "test command invocation tokens are not allowed".to_string(),
        ))
    }
}

fn test_command_approval_summary(
    approver: &str,
    normalized_command: &str,
    plan_decision: &TestCommandPlanDecision,
    approved: bool,
) -> String {
    match (plan_decision, approved) {
        (TestCommandPlanDecision::RequiresApproval, true) => {
            format!("{approver} approved test command '{normalized_command}' for execution.")
        }
        (TestCommandPlanDecision::RequiresApproval, false) => {
            format!("{approver} rejected test command '{normalized_command}'.")
        }
        (TestCommandPlanDecision::Rejected, false) => {
            format!("{approver} confirmed blocked test command '{normalized_command}'.")
        }
        (TestCommandPlanDecision::Rejected, true) => {
            "System rejected test command cannot be approved.".to_string()
        }
    }
}

fn test_command_decision_id(
    plan: &TestCommandExecutionPlan,
    approver: &str,
    approved: bool,
    reason: &str,
    created_at: &str,
) -> String {
    let key = format!(
        "{}\0{}\0{}\0{}\0{}\0{}\0{}",
        plan.project_path,
        plan.working_directory,
        plan.normalized_command,
        approver,
        approved,
        reason,
        created_at
    );

    format!("test_command_decision_{}", fnv1a_64(key.as_bytes()))
}

fn current_unix_millis_string() -> String {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_millis().to_string())
        .unwrap_or_else(|_| "0".to_string())
}

fn has_blocked_shell_pattern(command: &str) -> bool {
    const BLOCKED_PATTERNS: [&str; 11] =
        ["&&", "||", "&", ";", "|", ">", "<", "`", "$(", "\n", "\r"];

    BLOCKED_PATTERNS
        .iter()
        .any(|pattern| command.contains(pattern))
}

fn is_allowed_test_command(command: &str) -> bool {
    const ALLOWED_PREFIXES: [&str; 9] = [
        "flutter test",
        "dart test",
        "cargo test",
        "npm test",
        "npm run test",
        "pnpm test",
        "pnpm run test",
        "pytest",
        "go test",
    ];

    ALLOWED_PREFIXES.iter().any(|prefix| {
        command == *prefix
            || command
                .strip_prefix(prefix)
                .is_some_and(|suffix| suffix.starts_with(char::is_whitespace))
    })
}

pub fn execution_ledger_events(
    project_id: String,
    conversation_id: String,
) -> Vec<ExecutionLedgerEvent> {
    let project_id = project_id.trim();
    let conversation_id = conversation_id.trim();
    if project_id.is_empty() || conversation_id.is_empty() {
        return Vec::new();
    }

    seeded_execution_ledger()
        .events()
        .iter()
        .filter(|event| event.project_id == project_id && event.conversation_id == conversation_id)
        .cloned()
        .collect()
}

pub fn execution_trace_snapshot(
    project_id: String,
    conversation_id: String,
) -> ExecutionTraceSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_execution_trace_snapshot(project_id, conversation_id);
    }

    seeded_execution_trace_snapshots()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_execution_trace_snapshot(project_id, conversation_id))
}

pub fn diff_preview(project_id: String, conversation_id: String) -> DiffPreviewSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_diff_preview(project_id, conversation_id);
    }

    seeded_diff_previews()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_diff_preview(project_id, conversation_id))
}

pub fn spec_document_snapshot(project_id: String, conversation_id: String) -> SpecDocumentSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_spec_document_snapshot(project_id, conversation_id);
    }

    seeded_spec_document_snapshots()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_spec_document_snapshot(project_id, conversation_id))
}

fn empty_spec_document_snapshot(
    project_id: String,
    conversation_id: String,
) -> SpecDocumentSnapshot {
    SpecDocumentSnapshot {
        project_id,
        conversation_id,
        spec_id: String::new(),
        title: String::new(),
        status: SpecDocumentStatus::Draft,
        sections: Vec::new(),
        updated_at: String::new(),
    }
}

fn spec_document_section(
    id: &str,
    kind: SpecSectionKind,
    title: &str,
    content: &str,
    order: u32,
) -> SpecDocumentSection {
    SpecDocumentSection {
        id: id.to_string(),
        kind,
        title: title.to_string(),
        content: content.to_string(),
        order,
    }
}

fn seeded_spec_document_snapshots() -> Vec<SpecDocumentSnapshot> {
    vec![
        SpecDocumentSnapshot {
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            spec_id: "spec_order_api_validation".to_string(),
            title: "Order API validation spec".to_string(),
            status: SpecDocumentStatus::Ready,
            sections: vec![
                spec_document_section(
                    "spec_order_goal",
                    SpecSectionKind::Goal,
                    "Goal",
                    "Make order validation errors easier for backend engineers to diagnose.",
                    1,
                ),
                spec_document_section(
                    "spec_order_context",
                    SpecSectionKind::Context,
                    "Context",
                    "The Billing Service order API currently returns broad validation failures.",
                    2,
                ),
                spec_document_section(
                    "spec_order_requirements",
                    SpecSectionKind::Requirements,
                    "Requirements",
                    "Return actionable validation messages for missing customer and empty item inputs.",
                    3,
                ),
                spec_document_section(
                    "spec_order_acceptance",
                    SpecSectionKind::AcceptanceCriteria,
                    "Acceptance Criteria",
                    "Focused unit tests cover customer id and item list validation failures.",
                    4,
                ),
                spec_document_section(
                    "spec_order_risks",
                    SpecSectionKind::Risks,
                    "Risks",
                    "Changing error text may affect consumers that assert exact messages.",
                    5,
                ),
                spec_document_section(
                    "spec_order_open_questions",
                    SpecSectionKind::OpenQuestions,
                    "Open Questions",
                    "Confirm whether downstream clients parse validation error bodies.",
                    6,
                ),
            ],
            updated_at: "2026-05-22T10:00:28+08:00".to_string(),
        },
        SpecDocumentSnapshot {
            project_id: "project_data".to_string(),
            conversation_id: "conv_schema_review".to_string(),
            spec_id: "spec_schema_review".to_string(),
            title: "Warehouse schema review spec".to_string(),
            status: SpecDocumentStatus::Draft,
            sections: vec![
                spec_document_section(
                    "spec_schema_goal",
                    SpecSectionKind::Goal,
                    "Goal",
                    "Flag risky joins before drafting Text2SQL queries.",
                    1,
                ),
                spec_document_section(
                    "spec_schema_context",
                    SpecSectionKind::Context,
                    "Context",
                    "Warehouse tables include ambiguous relationship notes.",
                    2,
                ),
                spec_document_section(
                    "spec_schema_requirements",
                    SpecSectionKind::Requirements,
                    "Requirements",
                    "Summarize uncertain foreign keys and missing cardinality hints.",
                    3,
                ),
                spec_document_section(
                    "spec_schema_acceptance",
                    SpecSectionKind::AcceptanceCriteria,
                    "Acceptance Criteria",
                    "The review identifies ambiguous joins before SQL generation.",
                    4,
                ),
                spec_document_section(
                    "spec_schema_risks",
                    SpecSectionKind::Risks,
                    "Risks",
                    "Incorrect joins can produce plausible but misleading SQL drafts.",
                    5,
                ),
            ],
            updated_at: "2026-05-22T11:14:30+08:00".to_string(),
        },
    ]
}

pub fn database_schema_snapshot(
    project_id: String,
    conversation_id: String,
) -> DatabaseSchemaSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_database_schema_snapshot(project_id, conversation_id);
    }

    seeded_database_schema_snapshots()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_database_schema_snapshot(project_id, conversation_id))
}

pub fn text2sql_draft_snapshot(
    project_id: String,
    conversation_id: String,
) -> Text2SqlDraftSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_text2sql_draft_snapshot(project_id, conversation_id);
    }

    seeded_text2sql_draft_snapshots()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_text2sql_draft_snapshot(project_id, conversation_id))
}

fn empty_database_schema_snapshot(
    project_id: String,
    conversation_id: String,
) -> DatabaseSchemaSnapshot {
    DatabaseSchemaSnapshot {
        project_id,
        conversation_id,
        datasource_id: String::new(),
        name: String::new(),
        engine: DatabaseEngine::Unknown,
        tables: Vec::new(),
        relations: Vec::new(),
        updated_at: String::new(),
    }
}

fn empty_text2sql_draft_snapshot(
    project_id: String,
    conversation_id: String,
) -> Text2SqlDraftSnapshot {
    Text2SqlDraftSnapshot {
        project_id,
        conversation_id,
        draft_id: String::new(),
        question: String::new(),
        sql: String::new(),
        status: Text2SqlDraftStatus::Draft,
        risk_level: RiskLevel::Low,
        explanation: String::new(),
        referenced_tables: Vec::new(),
        warnings: Vec::new(),
        created_at: String::new(),
        updated_at: String::new(),
    }
}

fn database_column(
    name: &str,
    data_type: &str,
    nullable: bool,
    primary_key: bool,
    description: &str,
) -> DatabaseSchemaColumn {
    DatabaseSchemaColumn {
        name: name.to_string(),
        data_type: data_type.to_string(),
        nullable,
        primary_key,
        description: description.to_string(),
    }
}

fn database_table(
    name: &str,
    description: &str,
    columns: Vec<DatabaseSchemaColumn>,
) -> DatabaseSchemaTable {
    DatabaseSchemaTable {
        name: name.to_string(),
        description: description.to_string(),
        columns,
    }
}

fn database_relation(
    id: &str,
    from_table: &str,
    from_column: &str,
    to_table: &str,
    to_column: &str,
    kind: DatabaseRelationKind,
    description: &str,
) -> DatabaseSchemaRelation {
    DatabaseSchemaRelation {
        id: id.to_string(),
        from_table: from_table.to_string(),
        from_column: from_column.to_string(),
        to_table: to_table.to_string(),
        to_column: to_column.to_string(),
        kind,
        description: description.to_string(),
    }
}

fn seeded_database_schema_snapshots() -> Vec<DatabaseSchemaSnapshot> {
    vec![
        warehouse_schema_snapshot(
            "project_data",
            "conv_schema_review",
            "ds_warehouse",
            "Warehouse Analytics",
        ),
        warehouse_schema_snapshot(
            "project_billing",
            "conv_refactor_order_api",
            "ds_billing_orders",
            "Billing Orders Warehouse",
        ),
    ]
}

fn warehouse_schema_snapshot(
    project_id: &str,
    conversation_id: &str,
    datasource_id: &str,
    name: &str,
) -> DatabaseSchemaSnapshot {
    DatabaseSchemaSnapshot {
        project_id: project_id.to_string(),
        conversation_id: conversation_id.to_string(),
        datasource_id: datasource_id.to_string(),
        name: name.to_string(),
        engine: DatabaseEngine::PostgreSql,
        tables: vec![
            database_table(
                "customers",
                "Customer dimension table used for revenue segmentation.",
                vec![
                    database_column("customer_id", "uuid", false, true, "Stable customer key."),
                    database_column("name", "text", false, false, "Display name."),
                    database_column("segment", "text", true, false, "Commercial segment."),
                ],
            ),
            database_table(
                "orders",
                "Order fact table with customer and revenue metadata.",
                vec![
                    database_column("order_id", "uuid", false, true, "Stable order key."),
                    database_column("customer_id", "uuid", false, false, "Owning customer key."),
                    database_column("total_amount", "numeric", false, false, "Order total."),
                    database_column(
                        "created_at",
                        "timestamp",
                        false,
                        false,
                        "Order creation time.",
                    ),
                ],
            ),
            database_table(
                "order_items",
                "Line-item fact table for product-level revenue analysis.",
                vec![
                    database_column("order_item_id", "uuid", false, true, "Stable item key."),
                    database_column("order_id", "uuid", false, false, "Owning order key."),
                    database_column("sku", "text", false, false, "Product SKU."),
                    database_column("quantity", "integer", false, false, "Purchased quantity."),
                ],
            ),
        ],
        relations: vec![
            database_relation(
                "rel_customers_orders",
                "customers",
                "customer_id",
                "orders",
                "customer_id",
                DatabaseRelationKind::OneToMany,
                "One customer can place many orders.",
            ),
            database_relation(
                "rel_orders_order_items",
                "orders",
                "order_id",
                "order_items",
                "order_id",
                DatabaseRelationKind::OneToMany,
                "One order can contain many line items.",
            ),
        ],
        updated_at: "2026-05-22T11:12:30+08:00".to_string(),
    }
}

fn seeded_text2sql_draft_snapshots() -> Vec<Text2SqlDraftSnapshot> {
    vec![
        revenue_by_segment_draft(
            "project_data",
            "conv_schema_review",
            "draft_monthly_revenue_by_customer",
        ),
        revenue_by_segment_draft(
            "project_billing",
            "conv_refactor_order_api",
            "draft_billing_revenue_by_segment",
        ),
    ]
}

fn revenue_by_segment_draft(
    project_id: &str,
    conversation_id: &str,
    draft_id: &str,
) -> Text2SqlDraftSnapshot {
    Text2SqlDraftSnapshot {
        project_id: project_id.to_string(),
        conversation_id: conversation_id.to_string(),
        draft_id: draft_id.to_string(),
        question: "Show monthly revenue by customer segment.".to_string(),
        sql: "SELECT c.segment, date_trunc('month', o.created_at) AS revenue_month, SUM(o.total_amount) AS revenue\nFROM customers c\nJOIN orders o ON o.customer_id = c.customer_id\nGROUP BY c.segment, revenue_month\nORDER BY revenue_month DESC, revenue DESC;"
            .to_string(),
        status: Text2SqlDraftStatus::Ready,
        risk_level: RiskLevel::Medium,
        explanation:
            "The draft joins customers to orders and aggregates total_amount by customer segment and month."
                .to_string(),
        referenced_tables: vec!["customers".to_string(), "orders".to_string()],
        warnings: vec![
            "Confirm that orders.total_amount excludes refunded line items.".to_string(),
            "Add an order status filter before running against production data.".to_string(),
        ],
        created_at: "2026-05-22T11:13:00+08:00".to_string(),
        updated_at: "2026-05-22T11:14:00+08:00".to_string(),
    }
}

pub fn test_command_result_snapshot(
    project_id: String,
    conversation_id: String,
) -> TestCommandResultSnapshot {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_test_command_result_snapshot(project_id, conversation_id);
    }

    seeded_test_command_result_snapshots()
        .into_iter()
        .find(|snapshot| {
            snapshot.project_id == project_id && snapshot.conversation_id == conversation_id
        })
        .unwrap_or_else(|| empty_test_command_result_snapshot(project_id, conversation_id))
}

fn empty_test_command_result_snapshot(
    project_id: String,
    conversation_id: String,
) -> TestCommandResultSnapshot {
    TestCommandResultSnapshot {
        project_id,
        conversation_id,
        result_id: String::new(),
        title: String::new(),
        status: TestCommandStatus::NotRun,
        commands: Vec::new(),
        total_passed: 0,
        total_failed: 0,
        total_skipped: 0,
        summary: String::new(),
        updated_at: String::new(),
    }
}

fn test_command_summary(
    command: &str,
    working_directory: &str,
    status: TestCommandStatus,
    exit_code: Option<i32>,
    duration_ms: u64,
    stdout_summary: &str,
    stderr_summary: &str,
    started_at: &str,
    finished_at: &str,
) -> TestCommandSummary {
    TestCommandSummary {
        command: command.to_string(),
        working_directory: working_directory.to_string(),
        status,
        exit_code,
        duration_ms,
        stdout_summary: stdout_summary.to_string(),
        stderr_summary: stderr_summary.to_string(),
        started_at: started_at.to_string(),
        finished_at: finished_at.to_string(),
    }
}

fn seeded_test_command_result_snapshots() -> Vec<TestCommandResultSnapshot> {
    let billing_workspace = seeded_workspace_path("billing");
    let billing_native_workspace = seeded_workspace_path("billing/native");
    let data_workspace = seeded_workspace_path("data-pipeline");
    vec![
        TestCommandResultSnapshot {
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            result_id: "test_order_api_validation".to_string(),
            title: "Order API validation tests".to_string(),
            status: TestCommandStatus::Passed,
            commands: vec![
                test_command_summary(
                    "flutter test test/orders/orders_service_test.dart",
                    &billing_workspace,
                    TestCommandStatus::Passed,
                    Some(0),
                    18_000,
                    "34 tests passed; 2 skipped.",
                    "",
                    "2026-05-22T10:00:44+08:00",
                    "2026-05-22T10:01:02+08:00",
                ),
                test_command_summary(
                    "cargo test order_validation -- --nocapture",
                    &billing_native_workspace,
                    TestCommandStatus::Passed,
                    Some(0),
                    12_000,
                    "All order validation tests passed.",
                    "",
                    "2026-05-22T10:01:04+08:00",
                    "2026-05-22T10:01:16+08:00",
                ),
            ],
            total_passed: 34,
            total_failed: 0,
            total_skipped: 2,
            summary: "Focused validation tests passed for the order API refactor.".to_string(),
            updated_at: "2026-05-22T10:01:16+08:00".to_string(),
        },
        TestCommandResultSnapshot {
            project_id: "project_data".to_string(),
            conversation_id: "conv_schema_review".to_string(),
            result_id: "test_text2sql_regression".to_string(),
            title: "Text2SQL regression checks".to_string(),
            status: TestCommandStatus::Failed,
            commands: vec![test_command_summary(
                "pytest tests/text2sql/test_schema_regression.py -q",
                &data_workspace,
                TestCommandStatus::Failed,
                Some(1),
                9_000,
                "12 passed, 1 failed.",
                "test_monthly_revenue_requires_status_filter failed.",
                "2026-05-22T11:15:00+08:00",
                "2026-05-22T11:15:09+08:00",
            )],
            total_passed: 12,
            total_failed: 1,
            total_skipped: 0,
            summary: "Text2SQL regression found one missing status filter.".to_string(),
            updated_at: "2026-05-22T11:15:09+08:00".to_string(),
        },
    ]
}

fn empty_diff_preview(project_id: String, conversation_id: String) -> DiffPreviewSnapshot {
    DiffPreviewSnapshot {
        project_id,
        conversation_id,
        title: String::new(),
        summary: String::new(),
        approval_id: String::new(),
        approval_status: DiffApprovalStatus::NotRequired,
        approval_required: false,
        risk_level: RiskLevel::Low,
        files: Vec::new(),
        total_additions: 0,
        total_deletions: 0,
        created_at: String::new(),
        updated_at: String::new(),
    }
}

fn diff_preview_from_files(
    project_id: &str,
    conversation_id: &str,
    title: &str,
    summary: &str,
    approval_id: &str,
    approval_status: DiffApprovalStatus,
    approval_required: bool,
    risk_level: RiskLevel,
    created_at: &str,
    updated_at: &str,
    files: Vec<DiffFile>,
) -> DiffPreviewSnapshot {
    let total_additions = files.iter().map(|file| file.additions).sum();
    let total_deletions = files.iter().map(|file| file.deletions).sum();

    DiffPreviewSnapshot {
        project_id: project_id.to_string(),
        conversation_id: conversation_id.to_string(),
        title: title.to_string(),
        summary: summary.to_string(),
        approval_id: approval_id.to_string(),
        approval_status,
        approval_required,
        risk_level,
        files,
        total_additions,
        total_deletions,
        created_at: created_at.to_string(),
        updated_at: updated_at.to_string(),
    }
}

fn seeded_diff_previews() -> Vec<DiffPreviewSnapshot> {
    vec![
        diff_preview_from_files(
            "project_billing",
            "conv_refactor_order_api",
            "Order API validation patch",
            "Clarify validation errors and add focused unit coverage.",
            "approval_order_validation_patch",
            DiffApprovalStatus::Pending,
            true,
            RiskLevel::Medium,
            "2026-05-22T10:00:31+08:00",
            "2026-05-22T10:00:45+08:00",
            vec![
                DiffFile {
                    path: "lib/orders/orders_service.dart".to_string(),
                    change_kind: DiffChangeKind::Modified,
                    risk_level: RiskLevel::Medium,
                    additions: 5,
                    deletions: 2,
                    hunks: vec![DiffHunk {
                        header: "@@ -42,7 +42,10 @@ validateOrder".to_string(),
                        old_start: 42,
                        old_lines: 7,
                        new_start: 42,
                        new_lines: 10,
                        lines: vec![
                            DiffLine {
                                kind: DiffLineKind::Context,
                                content: "if (!order.hasCustomer) {".to_string(),
                                old_line_number: Some(42),
                                new_line_number: Some(42),
                            },
                            DiffLine {
                                kind: DiffLineKind::Deletion,
                                content: "  throw ValidationError('invalid order');".to_string(),
                                old_line_number: Some(43),
                                new_line_number: None,
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content: "  throw ValidationError('order requires a customer id');"
                                    .to_string(),
                                old_line_number: None,
                                new_line_number: Some(43),
                            },
                            DiffLine {
                                kind: DiffLineKind::Context,
                                content: "}".to_string(),
                                old_line_number: Some(44),
                                new_line_number: Some(44),
                            },
                            DiffLine {
                                kind: DiffLineKind::Deletion,
                                content: "if (order.items.isEmpty) return false;".to_string(),
                                old_line_number: Some(45),
                                new_line_number: None,
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content: "if (order.items.isEmpty) {".to_string(),
                                old_line_number: None,
                                new_line_number: Some(45),
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content:
                                    "  throw ValidationError('order requires at least one item');"
                                        .to_string(),
                                old_line_number: None,
                                new_line_number: Some(46),
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content: "}".to_string(),
                                old_line_number: None,
                                new_line_number: Some(47),
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content: "return true;".to_string(),
                                old_line_number: None,
                                new_line_number: Some(48),
                            },
                        ],
                    }],
                },
                DiffFile {
                    path: "test/orders/orders_service_test.dart".to_string(),
                    change_kind: DiffChangeKind::Modified,
                    risk_level: RiskLevel::Low,
                    additions: 2,
                    deletions: 1,
                    hunks: vec![DiffHunk {
                        header: "@@ -18,6 +18,7 @@ validation errors".to_string(),
                        old_start: 18,
                        old_lines: 6,
                        new_start: 18,
                        new_lines: 7,
                        lines: vec![
                            DiffLine {
                                kind: DiffLineKind::Context,
                                content: "test('rejects invalid order', () {".to_string(),
                                old_line_number: Some(18),
                                new_line_number: Some(18),
                            },
                            DiffLine {
                                kind: DiffLineKind::Deletion,
                                content: "  expect(error.message, 'invalid order');".to_string(),
                                old_line_number: Some(19),
                                new_line_number: None,
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content: "  expect(error.message, contains('customer id'));"
                                    .to_string(),
                                old_line_number: None,
                                new_line_number: Some(19),
                            },
                            DiffLine {
                                kind: DiffLineKind::Addition,
                                content:
                                    "  expect(itemError.message, contains('at least one item'));"
                                        .to_string(),
                                old_line_number: None,
                                new_line_number: Some(20),
                            },
                            DiffLine {
                                kind: DiffLineKind::Context,
                                content: "});".to_string(),
                                old_line_number: Some(20),
                                new_line_number: Some(21),
                            },
                        ],
                    }],
                },
            ],
        ),
        diff_preview_from_files(
            "project_data",
            "conv_schema_review",
            "Schema review notes",
            "Document ambiguous joins before drafting Text2SQL.",
            "",
            DiffApprovalStatus::NotRequired,
            false,
            RiskLevel::Low,
            "2026-05-22T11:15:00+08:00",
            "2026-05-22T11:15:20+08:00",
            vec![DiffFile {
                path: "docs/schema-review.md".to_string(),
                change_kind: DiffChangeKind::Added,
                risk_level: RiskLevel::Low,
                additions: 2,
                deletions: 0,
                hunks: vec![DiffHunk {
                    header: "@@ -0,0 +1,2 @@".to_string(),
                    old_start: 0,
                    old_lines: 0,
                    new_start: 1,
                    new_lines: 2,
                    lines: vec![
                        DiffLine {
                            kind: DiffLineKind::Addition,
                            content: "# Schema review".to_string(),
                            old_line_number: None,
                            new_line_number: Some(1),
                        },
                        DiffLine {
                            kind: DiffLineKind::Addition,
                            content: "- Flag ambiguous joins before Text2SQL.".to_string(),
                            old_line_number: None,
                            new_line_number: Some(2),
                        },
                    ],
                }],
            }],
        ),
    ]
}

fn empty_execution_trace_snapshot(
    project_id: String,
    conversation_id: String,
) -> ExecutionTraceSnapshot {
    ExecutionTraceSnapshot {
        project_id,
        conversation_id,
        current_phase: ExecutionTracePhase::NotStarted,
        steps: Vec::new(),
        total_duration_ms: 0,
        approval_required_count: 0,
        high_risk_count: 0,
        created_at: String::new(),
        updated_at: String::new(),
    }
}

fn execution_trace_snapshot_from_steps(
    project_id: &str,
    conversation_id: &str,
    current_phase: ExecutionTracePhase,
    created_at: &str,
    updated_at: &str,
    steps: Vec<ExecutionTraceStep>,
) -> ExecutionTraceSnapshot {
    let total_duration_ms = steps.iter().map(|step| step.duration_ms).sum();
    let approval_required_count = steps.iter().filter(|step| step.approval_required).count() as u32;
    let high_risk_count = steps
        .iter()
        .filter(|step| step.risk_level == RiskLevel::High)
        .count() as u32;

    ExecutionTraceSnapshot {
        project_id: project_id.to_string(),
        conversation_id: conversation_id.to_string(),
        current_phase,
        steps,
        total_duration_ms,
        approval_required_count,
        high_risk_count,
        created_at: created_at.to_string(),
        updated_at: updated_at.to_string(),
    }
}

fn seeded_execution_trace_snapshots() -> Vec<ExecutionTraceSnapshot> {
    vec![
        execution_trace_snapshot_from_steps(
            "project_billing",
            "conv_refactor_order_api",
            ExecutionTracePhase::Verification,
            "2026-05-22T10:00:00+08:00",
            "2026-05-22T10:01:02+08:00",
            vec![
                ExecutionTraceStep {
                    id: "trace_order_plan".to_string(),
                    phase: ExecutionTracePhase::Planning,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Prepared implementation plan".to_string(),
                    detail: "Mapped affected route, validation service, and tests.".to_string(),
                    risk_level: RiskLevel::Low,
                    approval_required: false,
                    started_at: "2026-05-22T10:00:00+08:00".to_string(),
                    finished_at: "2026-05-22T10:00:06+08:00".to_string(),
                    duration_ms: 6_000,
                },
                ExecutionTraceStep {
                    id: "trace_order_context".to_string(),
                    phase: ExecutionTracePhase::ContextGathering,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Read project context".to_string(),
                    detail: "Loaded order service and existing unit tests.".to_string(),
                    risk_level: RiskLevel::Low,
                    approval_required: false,
                    started_at: "2026-05-22T10:00:06+08:00".to_string(),
                    finished_at: "2026-05-22T10:00:14+08:00".to_string(),
                    duration_ms: 8_000,
                },
                ExecutionTraceStep {
                    id: "trace_order_tool".to_string(),
                    phase: ExecutionTracePhase::ToolExecution,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Drafted local patch".to_string(),
                    detail: "Prepared validation message changes without applying unrelated edits."
                        .to_string(),
                    risk_level: RiskLevel::Medium,
                    approval_required: false,
                    started_at: "2026-05-22T10:00:14+08:00".to_string(),
                    finished_at: "2026-05-22T10:00:26+08:00".to_string(),
                    duration_ms: 12_000,
                },
                ExecutionTraceStep {
                    id: "trace_order_approval".to_string(),
                    phase: ExecutionTracePhase::ApprovalGate,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Requested approval for file patch".to_string(),
                    detail: "Medium-risk file write required explicit user approval.".to_string(),
                    risk_level: RiskLevel::Medium,
                    approval_required: true,
                    started_at: "2026-05-22T10:00:26+08:00".to_string(),
                    finished_at: "2026-05-22T10:00:31+08:00".to_string(),
                    duration_ms: 5_000,
                },
                ExecutionTraceStep {
                    id: "trace_order_verify".to_string(),
                    phase: ExecutionTracePhase::Verification,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Verified focused tests".to_string(),
                    detail: "Unit tests passed for the order API refactor path.".to_string(),
                    risk_level: RiskLevel::Low,
                    approval_required: false,
                    started_at: "2026-05-22T10:00:31+08:00".to_string(),
                    finished_at: "2026-05-22T10:01:02+08:00".to_string(),
                    duration_ms: 31_000,
                },
            ],
        ),
        execution_trace_snapshot_from_steps(
            "project_data",
            "conv_schema_review",
            ExecutionTracePhase::Completed,
            "2026-05-22T11:10:00+08:00",
            "2026-05-22T11:15:00+08:00",
            vec![
                ExecutionTraceStep {
                    id: "trace_schema_context".to_string(),
                    phase: ExecutionTracePhase::ContextGathering,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Read schema context".to_string(),
                    detail: "Loaded warehouse tables and relationship notes.".to_string(),
                    risk_level: RiskLevel::Low,
                    approval_required: false,
                    started_at: "2026-05-22T11:10:00+08:00".to_string(),
                    finished_at: "2026-05-22T11:12:00+08:00".to_string(),
                    duration_ms: 120_000,
                },
                ExecutionTraceStep {
                    id: "trace_schema_answer".to_string(),
                    phase: ExecutionTracePhase::Completed,
                    status: ExecutionTraceStepStatus::Done,
                    summary: "Summarized schema risks".to_string(),
                    detail: "Flagged ambiguous joins before drafting SQL.".to_string(),
                    risk_level: RiskLevel::Low,
                    approval_required: false,
                    started_at: "2026-05-22T11:12:00+08:00".to_string(),
                    finished_at: "2026-05-22T11:15:00+08:00".to_string(),
                    duration_ms: 180_000,
                },
            ],
        ),
    ]
}

pub fn conversation_thread(project_id: String, conversation_id: String) -> ConversationThread {
    let project_id = project_id.trim().to_string();
    let conversation_id = conversation_id.trim().to_string();
    if project_id.is_empty() || conversation_id.is_empty() {
        return empty_conversation_thread(project_id, conversation_id);
    }

    seeded_conversation_threads()
        .into_iter()
        .find(|thread| thread.project_id == project_id && thread.conversation_id == conversation_id)
        .unwrap_or_else(|| empty_conversation_thread(project_id, conversation_id))
}

fn empty_conversation_thread(project_id: String, conversation_id: String) -> ConversationThread {
    ConversationThread {
        project_id,
        conversation_id,
        title: String::new(),
        messages: Vec::new(),
    }
}

fn seeded_conversation_threads() -> Vec<ConversationThread> {
    vec![
        ConversationThread {
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            title: "Refactor order API".to_string(),
            messages: vec![
                ConversationMessage {
                    id: "msg_order_system".to_string(),
                    role: MessageRole::System,
                    content: "Use the Billing Service project context and propose safe, testable changes.".to_string(),
                    created_at: "2026-05-22T09:58:00+08:00".to_string(),
                },
                ConversationMessage {
                    id: "msg_order_user".to_string(),
                    role: MessageRole::User,
                    content: "Refactor the order API so validation errors are easier to diagnose.".to_string(),
                    created_at: "2026-05-22T10:00:00+08:00".to_string(),
                },
                ConversationMessage {
                    id: "msg_order_assistant".to_string(),
                    role: MessageRole::Assistant,
                    content: "I will inspect the order route, service validation path, and existing tests before changing behavior.".to_string(),
                    created_at: "2026-05-22T10:00:05+08:00".to_string(),
                },
                ConversationMessage {
                    id: "msg_order_tool".to_string(),
                    role: MessageRole::Tool,
                    content: "Read lib/orders/orders_service.dart and test/orders_service_test.dart.".to_string(),
                    created_at: "2026-05-22T10:00:08+08:00".to_string(),
                },
            ],
        },
        ConversationThread {
            project_id: "project_data".to_string(),
            conversation_id: "conv_schema_review".to_string(),
            title: "Review warehouse schema".to_string(),
            messages: vec![
                ConversationMessage {
                    id: "msg_schema_user".to_string(),
                    role: MessageRole::User,
                    content: "Review the warehouse schema for risky joins before drafting Text2SQL.".to_string(),
                    created_at: "2026-05-22T11:10:00+08:00".to_string(),
                },
                ConversationMessage {
                    id: "msg_schema_assistant".to_string(),
                    role: MessageRole::Assistant,
                    content: "I will summarize table relationships and flag ambiguous foreign keys before generating SQL.".to_string(),
                    created_at: "2026-05-22T11:10:12+08:00".to_string(),
                },
            ],
        },
    ]
}

fn seeded_execution_ledger() -> ExecutionLedger {
    let mut ledger = ExecutionLedger::new();
    for event in [
        ExecutionLedgerEvent {
            id: "evt_order_prompt".to_string(),
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            kind: ExecutionEventKind::UserPrompt,
            summary: "User requested order API refactor".to_string(),
            created_at: "2026-05-22T10:00:00+08:00".to_string(),
        },
        ExecutionLedgerEvent {
            id: "evt_order_context".to_string(),
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            kind: ExecutionEventKind::ContextRead,
            summary: "Read order service and route context".to_string(),
            created_at: "2026-05-22T10:00:08+08:00".to_string(),
        },
        ExecutionLedgerEvent {
            id: "evt_order_plan".to_string(),
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            kind: ExecutionEventKind::ToolPlan,
            summary: "Prepared patch and verification plan".to_string(),
            created_at: "2026-05-22T10:00:18+08:00".to_string(),
        },
        ExecutionLedgerEvent {
            id: "evt_order_approval".to_string(),
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            kind: ExecutionEventKind::ApprovalRequested,
            summary: "Requested approval for medium-risk file patch".to_string(),
            created_at: "2026-05-22T10:00:31+08:00".to_string(),
        },
        ExecutionLedgerEvent {
            id: "evt_order_test".to_string(),
            project_id: "project_billing".to_string(),
            conversation_id: "conv_refactor_order_api".to_string(),
            kind: ExecutionEventKind::TestResult,
            summary: "Unit tests passed for order API refactor".to_string(),
            created_at: "2026-05-22T10:01:02+08:00".to_string(),
        },
        ExecutionLedgerEvent {
            id: "evt_schema_answer".to_string(),
            project_id: "project_data".to_string(),
            conversation_id: "conv_schema_review".to_string(),
            kind: ExecutionEventKind::FinalAnswer,
            summary: "Summarized schema review risks".to_string(),
            created_at: "2026-05-22T11:15:00+08:00".to_string(),
        },
    ] {
        ledger.record(event);
    }

    ledger
}

fn read_file_with_limit(path: &Path) -> DesktopResult<Vec<u8>> {
    let file = fs::File::open(path)
        .map_err(|error| crate::error::DesktopError::IoError(error.to_string()))?;
    let mut reader = file.take(MAX_READ_FILE_SIZE_BYTES + 1);
    let mut bytes = Vec::new();
    reader
        .read_to_end(&mut bytes)
        .map_err(|error| crate::error::DesktopError::IoError(error.to_string()))?;

    if bytes.len() as u64 > MAX_READ_FILE_SIZE_BYTES {
        return Err(crate::error::DesktopError::FileTooLarge(
            "project file is too large".to_string(),
        ));
    }

    Ok(bytes)
}

fn project_id(name: &str, path: &str) -> String {
    format!("project_{}_{}", slugify(name), fnv1a_64(path.as_bytes()))
}

fn canonical_path_to_string(path: &Path) -> DesktopResult<String> {
    let path = path.to_str().ok_or_else(|| {
        crate::error::DesktopError::InvalidInput(
            "project path contains unsupported characters".to_string(),
        )
    })?;

    Ok(normalize_windows_verbatim_path(path).into_owned())
}

fn normalize_windows_verbatim_path(path: &str) -> Cow<'_, str> {
    if let Some(stripped) = path.strip_prefix("\\\\?\\UNC\\") {
        Cow::Owned(format!("\\\\{stripped}"))
    } else if let Some(stripped) = path.strip_prefix("\\\\?\\") {
        Cow::Borrowed(stripped)
    } else {
        Cow::Borrowed(path)
    }
}

fn slugify(value: &str) -> String {
    let slug = value
        .chars()
        .map(|character| {
            if character.is_ascii_alphanumeric() {
                character.to_ascii_lowercase()
            } else {
                '_'
            }
        })
        .collect::<String>()
        .trim_matches('_')
        .to_string();

    if slug.is_empty() {
        "imported".to_string()
    } else {
        slug
    }
}

fn fnv1a_64(bytes: &[u8]) -> String {
    let mut hash = 0xcbf29ce484222325u64;
    for byte in bytes {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x100000001b3);
    }

    format!("{hash:016x}")
}

#[cfg(test)]
mod tests {
    use super::{
        boot, canonical_path_to_string, conversation_thread, database_schema_snapshot,
        diff_preview, dry_run_file_write, dry_run_mcp_launch, dry_run_test_command,
        execute_command_internal, execution_ledger_events, execution_trace_snapshot,
        import_project, normalize_windows_verbatim_path, plan_test_command_execution,
        prepare_test_command_invocation, read_project_file, record_test_command_approval_decision,
        run_test_command, spec_document_snapshot, test_command_result_snapshot,
        text2sql_draft_snapshot,
    };
    use crate::{
        model::{
            DatabaseEngine, DatabaseRelationKind, DiffApprovalStatus, DiffChangeKind, DiffLineKind,
            ExecutionEventKind, ExecutionTracePhase, ExecutorDryRunActionKind,
            ExecutorDryRunDecision, MessageRole, SpecDocumentStatus, SpecSectionKind,
            TestCommandApprovalDecision, TestCommandPlanDecision, TestCommandStatus,
            Text2SqlDraftStatus,
        },
        policy::RiskLevel,
    };
    use std::{fs, path::PathBuf};

    #[test]
    fn boot_returns_first_screen_snapshot() {
        let snapshot = boot().expect("boot should return seeded data");

        assert!(!snapshot.projects.is_empty());
        assert!(!snapshot.conversations.is_empty());
        assert!(snapshot.requires_attention());
    }

    #[test]
    fn import_project_returns_summary_for_existing_directory() {
        let dir = temp_path("directory");
        fs::create_dir_all(&dir).expect("temp project directory");

        let project = import_project(dir.to_string_lossy().to_string()).expect("project import");
        let canonical_path = dir
            .canonicalize()
            .expect("canonical temp project directory");
        let expected_path =
            canonical_path_to_string(&canonical_path).expect("normalized temp project path");

        assert_eq!(
            project.name,
            dir.file_name().unwrap().to_string_lossy().to_string()
        );
        assert_eq!(project.path, expected_path);
        assert_eq!(project.status, "imported");
        assert_eq!(project.pending_count, 0);
        assert!(project.id.starts_with("project_"));

        fs::remove_dir_all(dir).expect("cleanup temp project directory");
    }

    #[test]
    fn import_project_rejects_empty_path() {
        let error = import_project("   ".to_string()).expect_err("empty path should fail");

        assert!(error.to_string().contains("path is required"));
    }

    #[test]
    fn import_project_rejects_file_path() {
        let file_path = temp_path("file");
        fs::write(&file_path, "not a directory").expect("temp file");

        let error =
            import_project(file_path.to_string_lossy().to_string()).expect_err("file should fail");

        assert!(error
            .to_string()
            .contains("project path must be a directory"));

        fs::remove_file(file_path).expect("cleanup temp file");
    }

    #[test]
    fn read_project_file_returns_utf8_content_inside_project() {
        let project = temp_path("read-success");
        let src = project.join("src");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&src).expect("src directory");
        fs::write(src.join("main.rs"), "fn main() {}").expect("source file");

        let result = read_project_file(
            project.to_string_lossy().to_string(),
            "src/main.rs".to_string(),
        )
        .expect("file read");

        assert_eq!(result.relative_path, "src/main.rs");
        assert_eq!(result.content, "fn main() {}");
        assert_eq!(result.size_bytes, 12);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn read_project_file_rejects_empty_relative_path() {
        let project = temp_path("read-empty-relative");
        fs::create_dir_all(&project).expect("project directory");

        let error = read_project_file(project.to_string_lossy().to_string(), "  ".to_string())
            .expect_err("empty relative path should fail");

        assert!(error.to_string().contains("relative path is required"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn read_project_file_rejects_absolute_relative_path() {
        let project = temp_path("read-absolute-relative");
        fs::create_dir_all(&project).expect("project directory");
        let absolute_path = temp_path("absolute-target");

        let error = read_project_file(
            project.to_string_lossy().to_string(),
            absolute_path.to_string_lossy().to_string(),
        )
        .expect_err("absolute relative path should fail");

        assert!(error
            .to_string()
            .contains("relative path must not be absolute"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn read_project_file_rejects_path_traversal_outside_project() {
        let base = temp_path("read-traversal-base");
        let project = base.join("project");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::write(base.join("secret.txt"), "secret").expect("outside file");

        let error = read_project_file(
            project.to_string_lossy().to_string(),
            "../secret.txt".to_string(),
        )
        .expect_err("path traversal should fail");

        assert!(error
            .to_string()
            .contains("project file must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[cfg(unix)]
    #[test]
    fn read_project_file_rejects_symlink_escape_outside_project() {
        use std::os::unix::fs::symlink;

        let base = temp_path("read-symlink-base");
        let project = base.join("project");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::write(base.join("secret.txt"), "secret").expect("outside file");
        symlink(base.join("secret.txt"), project.join("linked-secret.txt"))
            .expect("symlink to outside file");

        let error = read_project_file(
            project.to_string_lossy().to_string(),
            "linked-secret.txt".to_string(),
        )
        .expect_err("symlink escape should fail");

        assert!(error
            .to_string()
            .contains("project file must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[test]
    fn read_project_file_rejects_directory_targets() {
        let project = temp_path("read-directory-target");
        fs::create_dir_all(project.join("src")).expect("src directory");

        let error = read_project_file(project.to_string_lossy().to_string(), "src".to_string())
            .expect_err("directory target should fail");

        assert!(error.to_string().contains("project file must be a file"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn read_project_file_rejects_non_utf8_content() {
        let project = temp_path("read-non-utf8");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::write(project.join("binary.dat"), [0xff, 0xfe]).expect("binary file");

        let error = read_project_file(
            project.to_string_lossy().to_string(),
            "binary.dat".to_string(),
        )
        .expect_err("non UTF-8 content should fail");

        assert!(error.to_string().contains("project file must be UTF-8"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn read_project_file_rejects_oversized_files() {
        let project = temp_path("read-too-large");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");
        let file = fs::File::create(project.join("large.txt")).expect("large file");
        file.set_len(2 * 1024 * 1024 + 1).expect("set file length");

        let error = read_project_file(
            project.to_string_lossy().to_string(),
            "large.txt".to_string(),
        )
        .expect_err("large file should fail");

        assert!(error.to_string().contains("project file is too large"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn execution_ledger_events_returns_seeded_events_in_order() {
        let events = execution_ledger_events(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(events.len(), 5);
        assert_eq!(events[0].kind, ExecutionEventKind::UserPrompt);
        assert_eq!(events[1].kind, ExecutionEventKind::ContextRead);
        assert_eq!(events[2].kind, ExecutionEventKind::ToolPlan);
        assert_eq!(events[3].kind, ExecutionEventKind::ApprovalRequested);
        assert_eq!(events[4].kind, ExecutionEventKind::TestResult);
    }

    #[test]
    fn execution_ledger_events_filters_project_and_conversation() {
        let events =
            execution_ledger_events("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(events.len(), 1);
        assert_eq!(events[0].project_id, "project_data");
        assert_eq!(events[0].conversation_id, "conv_schema_review");
        assert_eq!(events[0].kind, ExecutionEventKind::FinalAnswer);
    }

    #[test]
    fn execution_ledger_events_returns_empty_for_unknown_scope() {
        let events =
            execution_ledger_events("project_unknown".to_string(), "conv_missing".to_string());

        assert!(events.is_empty());
    }

    #[test]
    fn execution_trace_snapshot_returns_seeded_steps_in_phase_order() {
        let snapshot = execution_trace_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.current_phase, ExecutionTracePhase::Verification);
        assert_eq!(snapshot.steps.len(), 5);
        assert_eq!(snapshot.steps[0].phase, ExecutionTracePhase::Planning);
        assert_eq!(
            snapshot.steps[1].phase,
            ExecutionTracePhase::ContextGathering
        );
        assert_eq!(snapshot.steps[2].phase, ExecutionTracePhase::ToolExecution);
        assert_eq!(snapshot.steps[3].phase, ExecutionTracePhase::ApprovalGate);
        assert_eq!(snapshot.steps[4].phase, ExecutionTracePhase::Verification);
    }

    #[test]
    fn execution_trace_snapshot_aggregates_duration_and_counts() {
        let snapshot = execution_trace_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.total_duration_ms, 62_000);
        assert_eq!(snapshot.approval_required_count, 1);
        assert_eq!(snapshot.high_risk_count, 0);
        assert!(snapshot
            .steps
            .iter()
            .any(|step| step.approval_required && step.risk_level == RiskLevel::Medium));
    }

    #[test]
    fn execution_trace_snapshot_keeps_steps_scoped_to_project_and_conversation() {
        let snapshot =
            execution_trace_snapshot("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(snapshot.current_phase, ExecutionTracePhase::Completed);
        assert_eq!(snapshot.steps.len(), 2);
        assert_eq!(snapshot.total_duration_ms, 300_000);
        assert!(snapshot
            .steps
            .iter()
            .all(|step| step.id.starts_with("trace_schema_")));
    }

    #[test]
    fn execution_trace_snapshot_returns_empty_snapshot_for_unknown_scope() {
        let snapshot =
            execution_trace_snapshot("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert_eq!(snapshot.current_phase, ExecutionTracePhase::NotStarted);
        assert_eq!(snapshot.total_duration_ms, 0);
        assert_eq!(snapshot.approval_required_count, 0);
        assert_eq!(snapshot.high_risk_count, 0);
        assert!(snapshot.steps.is_empty());
    }

    #[test]
    fn diff_preview_returns_seeded_pending_approval_snapshot() {
        let snapshot = diff_preview(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.approval_status, DiffApprovalStatus::Pending);
        assert!(snapshot.approval_required);
        assert_eq!(snapshot.risk_level, RiskLevel::Medium);
        assert_eq!(snapshot.files.len(), 2);
        assert_eq!(snapshot.total_additions, 7);
        assert_eq!(snapshot.total_deletions, 3);
    }

    #[test]
    fn diff_preview_contains_file_hunks_and_line_kinds() {
        let snapshot = diff_preview(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );
        let file = &snapshot.files[0];
        let hunk = &file.hunks[0];

        assert_eq!(file.path, "lib/orders/orders_service.dart");
        assert_eq!(file.change_kind, DiffChangeKind::Modified);
        assert_eq!(file.additions, 5);
        assert_eq!(file.deletions, 2);
        assert!(hunk.header.starts_with("@@"));
        assert!(hunk
            .lines
            .iter()
            .any(|line| line.kind == DiffLineKind::Deletion && line.old_line_number.is_some()));
        assert!(hunk
            .lines
            .iter()
            .any(|line| line.kind == DiffLineKind::Addition && line.new_line_number.is_some()));
    }

    #[test]
    fn diff_preview_keeps_files_scoped_to_project_and_conversation() {
        let snapshot = diff_preview("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(snapshot.approval_status, DiffApprovalStatus::NotRequired);
        assert!(!snapshot.approval_required);
        assert_eq!(snapshot.risk_level, RiskLevel::Low);
        assert_eq!(snapshot.files.len(), 1);
        assert_eq!(snapshot.files[0].path, "docs/schema-review.md");
        assert_eq!(snapshot.total_additions, 2);
        assert_eq!(snapshot.total_deletions, 0);
    }

    #[test]
    fn diff_preview_returns_empty_snapshot_for_unknown_scope() {
        let snapshot = diff_preview("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert_eq!(snapshot.approval_status, DiffApprovalStatus::NotRequired);
        assert!(!snapshot.approval_required);
        assert_eq!(snapshot.risk_level, RiskLevel::Low);
        assert_eq!(snapshot.total_additions, 0);
        assert_eq!(snapshot.total_deletions, 0);
        assert!(snapshot.files.is_empty());
    }

    #[test]
    fn dry_run_file_write_consumes_local_approval_without_mutating_files() {
        let result = dry_run_file_write(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
            "file_write_approval_order_validation_patch".to_string(),
            Some("approval_decision_local_1".to_string()),
            Some(true),
            Some("Approved once in right rail".to_string()),
        )
        .expect("file write dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WouldExecute);
        assert!(result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_local_1".to_string())
        );
        assert_eq!(
            result.approval_item_id,
            "file_write_approval_order_validation_patch"
        );
        assert!(result.blocked_action.contains("Apply patch"));
        assert!(result.safety_boundary.contains("No file writes"));
    }

    #[test]
    fn dry_run_file_write_waits_when_no_local_decision_exists() {
        let result = dry_run_file_write(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
            "file_write_approval_order_validation_patch".to_string(),
            None,
            None,
            None,
        )
        .expect("file write dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WaitingForApproval);
        assert!(!result.would_execute);
        assert_eq!(result.consumed_decision_id, None);
        assert!(result.summary.contains("waiting for local approval"));
    }

    #[test]
    fn dry_run_file_write_stops_on_local_rejection() {
        let result = dry_run_file_write(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
            "file_write_approval_order_validation_patch".to_string(),
            Some("approval_decision_local_reject".to_string()),
            Some(false),
            Some("Needs narrower patch".to_string()),
        )
        .expect("file write dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::BlockedByRejection);
        assert!(!result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_local_reject".to_string())
        );
        assert!(result.summary.contains("local rejection"));
    }

    #[test]
    fn spec_document_snapshot_returns_seeded_billing_spec() {
        let snapshot = spec_document_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.spec_id, "spec_order_api_validation");
        assert_eq!(snapshot.title, "Order API validation spec");
        assert_eq!(snapshot.status, SpecDocumentStatus::Ready);
        assert_eq!(snapshot.sections.len(), 6);
        assert_eq!(snapshot.sections[0].kind, SpecSectionKind::Goal);
        assert_eq!(snapshot.sections[0].order, 1);
        assert_eq!(
            snapshot.sections[3].kind,
            SpecSectionKind::AcceptanceCriteria
        );
    }

    #[test]
    fn spec_document_snapshot_keeps_sections_scoped_to_project_and_conversation() {
        let snapshot =
            spec_document_snapshot("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(snapshot.project_id, "project_data");
        assert_eq!(snapshot.conversation_id, "conv_schema_review");
        assert_eq!(snapshot.spec_id, "spec_schema_review");
        assert_eq!(snapshot.status, SpecDocumentStatus::Draft);
        assert_eq!(snapshot.sections.len(), 5);
        assert!(snapshot
            .sections
            .iter()
            .all(|section| section.id.starts_with("spec_schema_")));
    }

    #[test]
    fn spec_document_snapshot_preserves_section_order() {
        let snapshot = spec_document_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        let orders = snapshot
            .sections
            .iter()
            .map(|section| section.order)
            .collect::<Vec<_>>();

        assert_eq!(orders, vec![1, 2, 3, 4, 5, 6]);
    }

    #[test]
    fn spec_document_snapshot_returns_empty_snapshot_for_unknown_scope() {
        let snapshot =
            spec_document_snapshot("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert!(snapshot.spec_id.is_empty());
        assert!(snapshot.title.is_empty());
        assert_eq!(snapshot.status, SpecDocumentStatus::Draft);
        assert!(snapshot.sections.is_empty());
        assert!(snapshot.updated_at.is_empty());
    }

    #[test]
    fn database_schema_snapshot_returns_seeded_warehouse_schema() {
        let snapshot =
            database_schema_snapshot("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(snapshot.project_id, "project_data");
        assert_eq!(snapshot.conversation_id, "conv_schema_review");
        assert_eq!(snapshot.datasource_id, "ds_warehouse");
        assert_eq!(snapshot.engine, DatabaseEngine::PostgreSql);
        assert_eq!(snapshot.tables.len(), 3);
        assert_eq!(snapshot.tables[0].name, "customers");
        assert!(snapshot.tables[0]
            .columns
            .iter()
            .any(|column| column.name == "customer_id" && column.primary_key));
        assert_eq!(snapshot.relations.len(), 2);
        assert_eq!(snapshot.relations[0].kind, DatabaseRelationKind::OneToMany);
    }

    #[test]
    fn database_schema_snapshot_returns_default_billing_schema() {
        let snapshot = database_schema_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.datasource_id, "ds_billing_orders");
        assert!(!snapshot.tables.is_empty());
    }

    #[test]
    fn database_schema_snapshot_returns_empty_snapshot_for_unknown_scope() {
        let snapshot =
            database_schema_snapshot("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert!(snapshot.datasource_id.is_empty());
        assert!(snapshot.name.is_empty());
        assert_eq!(snapshot.tables.len(), 0);
        assert_eq!(snapshot.relations.len(), 0);
        assert!(snapshot.updated_at.is_empty());
    }

    #[test]
    fn text2sql_draft_snapshot_returns_seeded_ready_draft() {
        let snapshot =
            text2sql_draft_snapshot("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(snapshot.project_id, "project_data");
        assert_eq!(snapshot.conversation_id, "conv_schema_review");
        assert_eq!(snapshot.draft_id, "draft_monthly_revenue_by_customer");
        assert_eq!(snapshot.status, Text2SqlDraftStatus::Ready);
        assert_eq!(snapshot.risk_level, RiskLevel::Medium);
        assert!(snapshot.sql.contains("SELECT"));
        assert_eq!(snapshot.referenced_tables, vec!["customers", "orders"]);
        assert_eq!(snapshot.warnings.len(), 2);
    }

    #[test]
    fn text2sql_draft_snapshot_returns_default_billing_draft() {
        let snapshot = text2sql_draft_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.draft_id, "draft_billing_revenue_by_segment");
        assert_eq!(snapshot.status, Text2SqlDraftStatus::Ready);
        assert!(snapshot.sql.starts_with("SELECT"));
    }

    #[test]
    fn text2sql_draft_references_seeded_schema_tables() {
        let schema =
            database_schema_snapshot("project_data".to_string(), "conv_schema_review".to_string());
        let draft =
            text2sql_draft_snapshot("project_data".to_string(), "conv_schema_review".to_string());
        let table_names = schema
            .tables
            .iter()
            .map(|table| table.name.as_str())
            .collect::<Vec<_>>();

        assert!(draft
            .referenced_tables
            .iter()
            .all(|table| table_names.contains(&table.as_str())));
    }

    #[test]
    fn text2sql_draft_snapshot_returns_empty_snapshot_for_unknown_scope() {
        let snapshot =
            text2sql_draft_snapshot("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert!(snapshot.draft_id.is_empty());
        assert!(snapshot.question.is_empty());
        assert!(snapshot.sql.is_empty());
        assert_eq!(snapshot.status, Text2SqlDraftStatus::Draft);
        assert_eq!(snapshot.risk_level, RiskLevel::Low);
        assert!(snapshot.referenced_tables.is_empty());
        assert!(snapshot.warnings.is_empty());
    }

    #[test]
    fn plan_test_command_execution_requires_approval_for_project_test_command() {
        let project = temp_path("plan-valid");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "  cargo test --release  ".to_string(),
        )
        .expect("test command execution plan");
        let canonical_project = project.canonicalize().expect("canonical project directory");
        let expected_path =
            canonical_path_to_string(&canonical_project).expect("normalized project path");

        assert_eq!(plan.project_path, expected_path);
        assert_eq!(plan.working_directory, expected_path);
        assert_eq!(plan.command, "  cargo test --release  ");
        assert_eq!(plan.normalized_command, "cargo test --release");
        assert_eq!(plan.decision, TestCommandPlanDecision::RequiresApproval);
        assert_eq!(plan.risk_level, RiskLevel::Medium);
        assert!(plan.approval_required);
        assert!(plan.reason.contains("requires approval"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn plan_test_command_execution_rejects_shell_control_patterns() {
        let project = temp_path("plan-injection");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "npm test && echo hacked".to_string(),
        )
        .expect("test command execution plan");

        assert_eq!(plan.normalized_command, "npm test && echo hacked");
        assert_eq!(plan.decision, TestCommandPlanDecision::Rejected);
        assert_eq!(plan.risk_level, RiskLevel::High);
        assert!(!plan.approval_required);
        assert!(plan.reason.contains("blocked shell pattern"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn plan_test_command_execution_rejects_single_ampersand_shell_control_pattern() {
        let project = temp_path("plan-single-ampersand");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test & echo hacked".to_string(),
        )
        .expect("test command execution plan");

        assert_eq!(plan.decision, TestCommandPlanDecision::Rejected);
        assert_eq!(plan.risk_level, RiskLevel::High);
        assert!(!plan.approval_required);
        assert!(plan.reason.contains("blocked shell pattern"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn plan_test_command_execution_rejects_non_test_commands() {
        let project = temp_path("plan-non-test");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo run".to_string(),
        )
        .expect("test command execution plan");

        assert_eq!(plan.decision, TestCommandPlanDecision::Rejected);
        assert_eq!(plan.risk_level, RiskLevel::Medium);
        assert!(!plan.approval_required);
        assert!(plan.reason.contains("not an allowed test command"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn plan_test_command_execution_rejects_empty_command_as_invalid_input() {
        let project = temp_path("plan-empty-command");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "  ".to_string(),
        )
        .expect_err("empty command should fail");

        assert!(error.to_string().contains("command is required"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn plan_test_command_execution_rejects_working_directory_outside_project() {
        let base = temp_path("plan-outside-base");
        let project = base.join("project");
        let outside = base.join("outside");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::create_dir_all(&outside).expect("outside directory");

        let error = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            outside.to_string_lossy().to_string(),
            "cargo test".to_string(),
        )
        .expect_err("outside working directory should fail");

        assert!(error
            .to_string()
            .contains("working directory must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[cfg(unix)]
    #[test]
    fn plan_test_command_execution_rejects_symlink_escape_working_directory() {
        use std::os::unix::fs::symlink;

        let base = temp_path("plan-symlink-base");
        let project = base.join("project");
        let outside = base.join("outside");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::create_dir_all(&outside).expect("outside directory");
        symlink(&outside, project.join("linked-outside")).expect("symlink outside project");

        let error = plan_test_command_execution(
            project.to_string_lossy().to_string(),
            project.join("linked-outside").to_string_lossy().to_string(),
            "cargo test".to_string(),
        )
        .expect_err("symlink escape should fail");

        assert!(error
            .to_string()
            .contains("working directory must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[test]
    fn record_test_command_approval_decision_records_approved_test_command() {
        let project = temp_path("approval-approved");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let record = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "  cargo test --release  ".to_string(),
            "  sunwei  ".to_string(),
            true,
            "  Ship it  ".to_string(),
        )
        .expect("approval decision record");

        assert!(record.decision_id.starts_with("test_command_decision_"));
        assert_eq!(record.command, "  cargo test --release  ");
        assert_eq!(record.normalized_command, "cargo test --release");
        assert_eq!(
            record.plan_decision,
            TestCommandPlanDecision::RequiresApproval
        );
        assert_eq!(record.decision, TestCommandApprovalDecision::Approved);
        assert_eq!(record.risk_level, RiskLevel::Medium);
        assert!(record.approved);
        assert_eq!(record.approver, "sunwei");
        assert_eq!(record.reason, "Ship it");
        assert!(record.created_at.parse::<u128>().is_ok());
        assert!(record.summary.contains("approved"));
        assert!(record.summary.contains("cargo test --release"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_records_user_rejection_for_allowed_command() {
        let project = temp_path("approval-user-rejected");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let record = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "npm run test -- --watch=false".to_string(),
            "qa".to_string(),
            false,
            "Needs a narrower test target".to_string(),
        )
        .expect("approval decision record");

        assert_eq!(
            record.plan_decision,
            TestCommandPlanDecision::RequiresApproval
        );
        assert_eq!(record.decision, TestCommandApprovalDecision::Rejected);
        assert_eq!(record.risk_level, RiskLevel::Medium);
        assert!(!record.approved);
        assert_eq!(record.approver, "qa");
        assert_eq!(record.reason, "Needs a narrower test target");
        assert!(record.summary.contains("rejected"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_rejects_forced_approval_of_system_rejected_command() {
        let project = temp_path("approval-forced-rejected");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test && echo hacked".to_string(),
            "sunwei".to_string(),
            true,
            "I accept the risk".to_string(),
        )
        .expect_err("system rejected command cannot be approved");

        assert!(error
            .to_string()
            .contains("system rejected test command cannot be approved"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_records_denial_of_system_rejected_command() {
        let project = temp_path("approval-denied-system-rejected");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let record = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test && echo hacked".to_string(),
            "sunwei".to_string(),
            false,
            "".to_string(),
        )
        .expect("system rejection can be recorded as denied");

        assert_eq!(record.plan_decision, TestCommandPlanDecision::Rejected);
        assert_eq!(record.decision, TestCommandApprovalDecision::Rejected);
        assert_eq!(record.risk_level, RiskLevel::High);
        assert!(!record.approved);
        assert!(record.reason.is_empty());
        assert!(record.summary.contains("blocked"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_rejects_empty_approver() {
        let project = temp_path("approval-empty-approver");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test".to_string(),
            "  ".to_string(),
            true,
            "".to_string(),
        )
        .expect_err("empty approver should fail");

        assert!(error.to_string().contains("approver is required"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_rejects_overlong_approver() {
        let project = temp_path("approval-long-approver");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test".to_string(),
            "a".repeat(129),
            true,
            "".to_string(),
        )
        .expect_err("overlong approver should fail");

        assert!(error
            .to_string()
            .contains("approver must be at most 128 characters"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn record_test_command_approval_decision_reuses_plan_working_directory_boundary() {
        let base = temp_path("approval-outside-base");
        let project = base.join("project");
        let outside = base.join("outside");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::create_dir_all(&outside).expect("outside directory");

        let error = record_test_command_approval_decision(
            project.to_string_lossy().to_string(),
            outside.to_string_lossy().to_string(),
            "cargo test".to_string(),
            "sunwei".to_string(),
            true,
            "".to_string(),
        )
        .expect_err("outside working directory should fail");

        assert!(error
            .to_string()
            .contains("working directory must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[test]
    fn dry_run_test_command_consumes_local_approval_without_spawning_process() {
        let project = temp_path("dry-run-test-approved");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = dry_run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --release".to_string(),
            "shell_test_cargo_release".to_string(),
            Some("approval_decision_shell_1".to_string()),
            Some(true),
            Some("Approved focused tests".to_string()),
        )
        .expect("test command dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WouldExecute);
        assert!(result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_shell_1".to_string())
        );
        assert_eq!(result.approval_item_id, "shell_test_cargo_release");
        assert!(result.blocked_action.contains("cargo test --release"));
        assert!(result.safety_boundary.contains("No shell/test command"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn dry_run_test_command_stops_on_local_rejection() {
        let project = temp_path("dry-run-test-rejected");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = dry_run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "npm run test -- --watch=false".to_string(),
            "shell_test_npm".to_string(),
            Some("approval_decision_shell_reject".to_string()),
            Some(false),
            Some("Too broad".to_string()),
        )
        .expect("test command dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::BlockedByRejection);
        assert!(!result.would_execute);
        assert_eq!(
            result.consumed_decision_id,
            Some("approval_decision_shell_reject".to_string())
        );
        assert!(result.summary.contains("local rejection"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn dry_run_test_command_blocks_policy_rejected_command_before_approval() {
        let project = temp_path("dry-run-test-policy");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = dry_run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test && echo hacked".to_string(),
            "shell_test_blocked".to_string(),
            Some("approval_decision_shell_unsafe".to_string()),
            Some(true),
            Some("Trying to force approve".to_string()),
        )
        .expect("test command dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::BlockedByPolicy);
        assert!(!result.would_execute);
        assert_eq!(result.consumed_decision_id, None);
        assert!(result.summary.contains("blocked by local policy"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn dry_run_mcp_launch_allows_trusted_stdio_without_spawning_process() {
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
        assert_eq!(result.risk_level, RiskLevel::Medium);
        assert!(result.blocked_action.contains("Launch MCP server"));
        assert!(result.summary.contains("trusted local MCP server"));
        assert!(result.safety_boundary.contains("No MCP process"));
    }

    #[test]
    fn dry_run_mcp_launch_waits_for_untrusted_stdio() {
        let result = dry_run_mcp_launch(
            "filesystem".to_string(),
            "stdio".to_string(),
            Some("npx".to_string()),
            None,
            2,
            "Medium".to_string(),
            "/workspace/mcp.json".to_string(),
            false,
        )
        .expect("mcp launch dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::WaitingForApproval);
        assert!(!result.would_execute);
        assert!(result.summary.contains("waiting for local trust"));
    }

    #[test]
    fn dry_run_mcp_launch_blocks_trusted_remote_transport_in_p2() {
        let result = dry_run_mcp_launch(
            "remote-search".to_string(),
            "http".to_string(),
            None,
            Some("mcp.example.com".to_string()),
            3,
            "High".to_string(),
            "/workspace/mcp.json".to_string(),
            true,
        )
        .expect("mcp launch dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::BlockedByPolicy);
        assert!(!result.would_execute);
        assert_eq!(result.risk_level, RiskLevel::High);
        assert!(result.summary.contains("Remote MCP transports"));
    }

    #[test]
    fn dry_run_mcp_launch_blocks_invalid_metadata() {
        let result = dry_run_mcp_launch(
            " ".to_string(),
            "stdio".to_string(),
            Some("npx".to_string()),
            None,
            1,
            "Medium".to_string(),
            "/workspace/mcp.json".to_string(),
            true,
        )
        .expect("mcp launch dry-run");

        assert_eq!(result.decision, ExecutorDryRunDecision::BlockedByPolicy);
        assert!(!result.would_execute);
        assert!(result.summary.contains("missing a server name"));
    }

    #[test]
    fn prepare_test_command_invocation_parses_cargo_test_arguments() {
        let project = temp_path("invocation-cargo");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --release".to_string(),
        )
        .expect("invocation plan");

        assert_eq!(plan.executable, "cargo");
        assert_eq!(plan.arguments, vec!["test", "--release"]);
        assert_eq!(plan.normalized_command, "cargo test --release");
        assert_eq!(plan.risk_level, RiskLevel::Medium);
        assert!(plan.approval_required);
        assert!(plan.reason.contains("no-shell"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_parses_npm_run_test_arguments() {
        let project = temp_path("invocation-npm");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "npm run test -- --watch=false".to_string(),
        )
        .expect("invocation plan");

        assert_eq!(plan.executable, "npm");
        assert_eq!(plan.arguments, vec!["run", "test", "--", "--watch=false"]);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_preserves_quoted_pytest_arguments() {
        let project = temp_path("invocation-pytest-quotes");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "pytest -k \"user login\"".to_string(),
        )
        .expect("invocation plan");

        assert_eq!(plan.executable, "pytest");
        assert_eq!(plan.arguments, vec!["-k", "user login"]);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_supports_inline_quoted_arguments() {
        let project = temp_path("invocation-inline-quotes");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let plan = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "dart test --name='my test'".to_string(),
        )
        .expect("invocation plan");

        assert_eq!(plan.executable, "dart");
        assert_eq!(plan.arguments, vec!["test", "--name=my test"]);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_rejects_system_rejected_commands() {
        let project = temp_path("invocation-rejected");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test && echo hacked".to_string(),
        )
        .expect_err("system rejected command should not produce invocation");

        assert!(error
            .to_string()
            .contains("rejected test command cannot be prepared for invocation"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_rejects_non_test_commands() {
        let project = temp_path("invocation-non-test");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo build".to_string(),
        )
        .expect_err("non-test command should not produce invocation");

        assert!(error
            .to_string()
            .contains("rejected test command cannot be prepared for invocation"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_rejects_unterminated_quotes() {
        let project = temp_path("invocation-unclosed-quote");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "pytest -k \"user login".to_string(),
        )
        .expect_err("unterminated quote should fail");

        assert!(error
            .to_string()
            .contains("command contains an unterminated quoted argument"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn prepare_test_command_invocation_reuses_plan_working_directory_boundary() {
        let base = temp_path("invocation-outside-base");
        let project = base.join("project");
        let outside = base.join("outside");
        fs::remove_dir_all(&base).ok();
        fs::create_dir_all(&project).expect("project directory");
        fs::create_dir_all(&outside).expect("outside directory");

        let error = prepare_test_command_invocation(
            project.to_string_lossy().to_string(),
            outside.to_string_lossy().to_string(),
            "cargo test".to_string(),
        )
        .expect_err("outside working directory should fail");

        assert!(error
            .to_string()
            .contains("working directory must stay inside project"));

        fs::remove_dir_all(base).expect("cleanup base");
    }

    #[test]
    fn run_test_command_executes_cargo_help_successfully() {
        let project = temp_path("run-cargo-help");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --help".to_string(),
            5_000,
        )
        .expect("cargo help should execute");

        assert_eq!(result.executable, "cargo");
        assert_eq!(result.arguments, vec!["test", "--help"]);
        assert_eq!(result.status, TestCommandStatus::Passed);
        assert_eq!(result.exit_code, Some(0));
        assert!(!result.timed_out);
        assert!(
            result.stdout_summary.contains("Usage")
                || result.stdout_summary.contains("Execute all unit")
        );
        assert!(result.duration_ms <= 5_000);
        assert!(!result.started_at.is_empty());
        assert!(!result.finished_at.is_empty());

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn run_test_command_returns_failed_for_nonzero_exit() {
        let project = temp_path("run-cargo-failed");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo test --bad-flag".to_string(),
            5_000,
        )
        .expect("cargo bad flag should return a structured failure");

        assert_eq!(result.status, TestCommandStatus::Failed);
        assert_ne!(result.exit_code, Some(0));
        assert!(!result.timed_out);
        assert!(
            result.stderr_summary.contains("error")
                || result.stderr_summary.contains("unexpected argument")
        );

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn run_test_command_rejects_non_test_commands() {
        let project = temp_path("run-non-test");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let error = run_test_command(
            project.to_string_lossy().to_string(),
            project.to_string_lossy().to_string(),
            "cargo build".to_string(),
            5_000,
        )
        .expect_err("non-test command should not execute");

        assert!(error
            .to_string()
            .contains("rejected test command cannot be prepared for invocation"));

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[cfg(unix)]
    #[test]
    fn run_test_command_internal_times_out_and_kills_child() {
        let project = temp_path("run-timeout");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = execute_command_internal(
            "sh",
            &["-c".to_string(), "sleep 2".to_string()],
            &project.to_string_lossy(),
            1_000,
            64 * 1024,
        )
        .expect("timeout execution result");

        assert_eq!(result.status, TestCommandStatus::TimedOut);
        assert_eq!(result.exit_code, None);
        assert!(result.timed_out);
        assert!(result.duration_ms >= 1_000);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn run_test_command_internal_truncates_stdout() {
        let project = temp_path("run-truncate");
        fs::remove_dir_all(&project).ok();
        fs::create_dir_all(&project).expect("project directory");

        let result = execute_command_internal(
            "cargo",
            &["test".to_string(), "--help".to_string()],
            &project.to_string_lossy(),
            5_000,
            32,
        )
        .expect("truncated execution result");

        assert_eq!(result.status, TestCommandStatus::Passed);
        assert!(result.stdout_summary.contains("[truncated]"));
        assert!(result.stdout_summary.len() < 256);

        fs::remove_dir_all(project).expect("cleanup project");
    }

    #[test]
    fn test_command_result_snapshot_returns_seeded_passed_result() {
        let snapshot = test_command_result_snapshot(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_billing");
        assert_eq!(snapshot.conversation_id, "conv_refactor_order_api");
        assert_eq!(snapshot.result_id, "test_order_api_validation");
        assert_eq!(snapshot.status, TestCommandStatus::Passed);
        assert_eq!(snapshot.commands.len(), 2);
        assert_eq!(snapshot.commands[0].status, TestCommandStatus::Passed);
        assert_eq!(snapshot.commands[0].exit_code, Some(0));
        assert_eq!(snapshot.total_passed, 34);
        assert_eq!(snapshot.total_failed, 0);
        assert_eq!(snapshot.total_skipped, 2);
    }

    #[test]
    fn boot_seeded_billing_test_command_can_be_planned() {
        let home = boot().expect("home snapshot");
        let project = home
            .projects
            .iter()
            .find(|project| project.id == "project_billing")
            .expect("billing project");
        let conversation = home
            .conversations
            .iter()
            .find(|conversation| conversation.id == "conv_refactor_order_api")
            .expect("billing conversation");
        let result = test_command_result_snapshot(project.id.clone(), conversation.id.clone());
        let command = result.commands.first().expect("seed test command");

        let plan = plan_test_command_execution(
            project.path.clone(),
            command.working_directory.clone(),
            command.command.clone(),
        )
        .expect("seed command should be plannable");
        let invocation = prepare_test_command_invocation(
            project.path.clone(),
            command.working_directory.clone(),
            command.command.clone(),
        )
        .expect("seed command should be invocable");

        assert_eq!(plan.decision, TestCommandPlanDecision::RequiresApproval);
        assert_eq!(invocation.executable, "flutter");
    }

    #[test]
    fn test_command_result_snapshot_returns_seeded_failed_result() {
        let snapshot = test_command_result_snapshot(
            "project_data".to_string(),
            "conv_schema_review".to_string(),
        );

        assert_eq!(snapshot.project_id, "project_data");
        assert_eq!(snapshot.conversation_id, "conv_schema_review");
        assert_eq!(snapshot.status, TestCommandStatus::Failed);
        assert_eq!(snapshot.commands.len(), 1);
        assert_eq!(snapshot.commands[0].status, TestCommandStatus::Failed);
        assert_eq!(snapshot.commands[0].exit_code, Some(1));
        assert_eq!(snapshot.total_failed, 1);
        assert!(snapshot.summary.contains("regression"));
        assert!(!snapshot.commands[0].stderr_summary.is_empty());
    }

    #[test]
    fn test_command_result_snapshot_returns_empty_snapshot_for_unknown_scope() {
        let snapshot =
            test_command_result_snapshot("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(snapshot.project_id, "project_unknown");
        assert_eq!(snapshot.conversation_id, "conv_missing");
        assert!(snapshot.result_id.is_empty());
        assert!(snapshot.title.is_empty());
        assert_eq!(snapshot.status, TestCommandStatus::NotRun);
        assert!(snapshot.commands.is_empty());
        assert_eq!(snapshot.total_passed, 0);
        assert_eq!(snapshot.total_failed, 0);
        assert_eq!(snapshot.total_skipped, 0);
        assert!(snapshot.updated_at.is_empty());
    }

    #[test]
    fn conversation_thread_returns_seeded_project_messages_in_order() {
        let thread = conversation_thread(
            "project_billing".to_string(),
            "conv_refactor_order_api".to_string(),
        );

        assert_eq!(thread.project_id, "project_billing");
        assert_eq!(thread.conversation_id, "conv_refactor_order_api");
        assert_eq!(thread.title, "Refactor order API");
        assert_eq!(thread.messages.len(), 4);
        assert_eq!(thread.messages[0].role, MessageRole::System);
        assert_eq!(thread.messages[1].role, MessageRole::User);
        assert_eq!(thread.messages[2].role, MessageRole::Assistant);
        assert_eq!(thread.messages[3].role, MessageRole::Tool);
    }

    #[test]
    fn conversation_thread_keeps_messages_scoped_to_project_and_conversation() {
        let thread =
            conversation_thread("project_data".to_string(), "conv_schema_review".to_string());

        assert_eq!(thread.title, "Review warehouse schema");
        assert_eq!(thread.messages.len(), 2);
        assert!(thread
            .messages
            .iter()
            .all(|message| message.id.starts_with("msg_schema_")));
    }

    #[test]
    fn conversation_thread_returns_empty_thread_for_unknown_scope() {
        let thread = conversation_thread("project_unknown".to_string(), "conv_missing".to_string());

        assert_eq!(thread.project_id, "project_unknown");
        assert_eq!(thread.conversation_id, "conv_missing");
        assert!(thread.title.is_empty());
        assert!(thread.messages.is_empty());
    }

    #[test]
    fn windows_verbatim_paths_are_normalized_for_display() {
        assert_eq!(
            normalize_windows_verbatim_path(r"\\?\C:\Users\sunwei\app").as_ref(),
            r"C:\Users\sunwei\app"
        );
        assert_eq!(
            normalize_windows_verbatim_path(r"\\?\UNC\server\share\app").as_ref(),
            r"\\server\share\app"
        );
    }

    fn temp_path(kind: &str) -> PathBuf {
        std::env::temp_dir().join(format!("schemaplexai-import-{}-{kind}", std::process::id()))
    }
}
