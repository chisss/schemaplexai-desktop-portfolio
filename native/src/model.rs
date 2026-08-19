use crate::policy::RiskLevel;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProjectSummary {
    pub id: String,
    pub name: String,
    pub path: String,
    pub status: String,
    pub pending_count: u32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FileReadResult {
    pub project_path: String,
    pub relative_path: String,
    pub absolute_path: String,
    pub content: String,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConversationSummary {
    pub id: String,
    pub title: String,
    pub project_name: String,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MessageRole {
    System = 0,
    User = 1,
    Assistant = 2,
    Tool = 3,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConversationMessage {
    pub id: String,
    pub role: MessageRole,
    pub content: String,
    pub created_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConversationThread {
    pub project_id: String,
    pub conversation_id: String,
    pub title: String,
    pub messages: Vec<ConversationMessage>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PendingAction {
    pub id: String,
    pub title: String,
    pub scope: String,
    pub risk: RiskLevel,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RoleWorkflowStep {
    pub label: String,
    pub detail: String,
    pub status: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RoleWorkflowProfile {
    pub id: String,
    pub role_name: String,
    pub task_mode: String,
    pub headline: String,
    pub description: String,
    pub context_summary: String,
    pub source_capability: String,
    pub primary_artifact: String,
    pub approval_summary: String,
    pub suggested_prompt: String,
    pub risk: RiskLevel,
    pub pending_count: u32,
    pub steps: Vec<RoleWorkflowStep>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HomeSnapshot {
    pub projects: Vec<ProjectSummary>,
    pub conversations: Vec<ConversationSummary>,
    pub pending_actions: Vec<PendingAction>,
    pub role_workflows: Vec<RoleWorkflowProfile>,
}

impl HomeSnapshot {
    pub fn empty() -> Self {
        Self {
            projects: Vec::new(),
            conversations: Vec::new(),
            pending_actions: Vec::new(),
            role_workflows: Vec::new(),
        }
    }

    pub fn requires_attention(&self) -> bool {
        !self.pending_actions.is_empty()
    }
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExecutionEventKind {
    UserPrompt = 0,
    ContextRead = 1,
    ToolPlan = 2,
    ApprovalRequested = 3,
    ToolExecuted = 4,
    DiffGenerated = 5,
    TestResult = 6,
    FinalAnswer = 7,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExecutionLedgerEvent {
    pub id: String,
    pub project_id: String,
    pub conversation_id: String,
    pub kind: ExecutionEventKind,
    pub summary: String,
    pub created_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExecutionTracePhase {
    NotStarted = 0,
    Planning = 1,
    ContextGathering = 2,
    ToolExecution = 3,
    ApprovalGate = 4,
    Verification = 5,
    Completed = 6,
    Failed = 7,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExecutionTraceStepStatus {
    Pending = 0,
    Running = 1,
    Done = 2,
    Skipped = 3,
    Blocked = 4,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExecutionTraceStep {
    pub id: String,
    pub phase: ExecutionTracePhase,
    pub status: ExecutionTraceStepStatus,
    pub summary: String,
    pub detail: String,
    pub risk_level: RiskLevel,
    pub approval_required: bool,
    pub started_at: String,
    pub finished_at: String,
    pub duration_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExecutionTraceSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub current_phase: ExecutionTracePhase,
    pub steps: Vec<ExecutionTraceStep>,
    pub total_duration_ms: u64,
    pub approval_required_count: u32,
    pub high_risk_count: u32,
    pub created_at: String,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DiffApprovalStatus {
    NotRequired = 0,
    Pending = 1,
    Approved = 2,
    Rejected = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DiffChangeKind {
    Added = 0,
    Modified = 1,
    Deleted = 2,
    Renamed = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DiffLineKind {
    Context = 0,
    Addition = 1,
    Deletion = 2,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiffLine {
    pub kind: DiffLineKind,
    pub content: String,
    pub old_line_number: Option<u32>,
    pub new_line_number: Option<u32>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiffHunk {
    pub header: String,
    pub old_start: u32,
    pub old_lines: u32,
    pub new_start: u32,
    pub new_lines: u32,
    pub lines: Vec<DiffLine>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiffFile {
    pub path: String,
    pub change_kind: DiffChangeKind,
    pub risk_level: RiskLevel,
    pub additions: u32,
    pub deletions: u32,
    pub hunks: Vec<DiffHunk>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiffPreviewSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub title: String,
    pub summary: String,
    pub approval_id: String,
    pub approval_status: DiffApprovalStatus,
    pub approval_required: bool,
    pub risk_level: RiskLevel,
    pub files: Vec<DiffFile>,
    pub total_additions: u32,
    pub total_deletions: u32,
    pub created_at: String,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SpecDocumentStatus {
    Draft = 0,
    Ready = 1,
    Approved = 2,
    Archived = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SpecSectionKind {
    Goal = 0,
    Context = 1,
    Requirements = 2,
    AcceptanceCriteria = 3,
    Risks = 4,
    OpenQuestions = 5,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecDocumentSection {
    pub id: String,
    pub kind: SpecSectionKind,
    pub title: String,
    pub content: String,
    pub order: u32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecDocumentSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub spec_id: String,
    pub title: String,
    pub status: SpecDocumentStatus,
    pub sections: Vec<SpecDocumentSection>,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DatabaseEngine {
    Unknown = 0,
    PostgreSql = 1,
    MySql = 2,
    Sqlite = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DatabaseRelationKind {
    OneToOne = 0,
    OneToMany = 1,
    ManyToOne = 2,
    ManyToMany = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Text2SqlDraftStatus {
    Draft = 0,
    Ready = 1,
    Blocked = 2,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DatabaseSchemaColumn {
    pub name: String,
    pub data_type: String,
    pub nullable: bool,
    pub primary_key: bool,
    pub description: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DatabaseSchemaTable {
    pub name: String,
    pub description: String,
    pub columns: Vec<DatabaseSchemaColumn>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DatabaseSchemaRelation {
    pub id: String,
    pub from_table: String,
    pub from_column: String,
    pub to_table: String,
    pub to_column: String,
    pub kind: DatabaseRelationKind,
    pub description: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DatabaseSchemaSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub datasource_id: String,
    pub name: String,
    pub engine: DatabaseEngine,
    pub tables: Vec<DatabaseSchemaTable>,
    pub relations: Vec<DatabaseSchemaRelation>,
    pub updated_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Text2SqlDraftSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub draft_id: String,
    pub question: String,
    pub sql: String,
    pub status: Text2SqlDraftStatus,
    pub risk_level: RiskLevel,
    pub explanation: String,
    pub referenced_tables: Vec<String>,
    pub warnings: Vec<String>,
    pub created_at: String,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TestCommandStatus {
    NotRun = 0,
    Running = 1,
    Passed = 2,
    Failed = 3,
    Blocked = 4,
    TimedOut = 5,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TestCommandPlanDecision {
    RequiresApproval = 0,
    Rejected = 1,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandExecutionPlan {
    pub project_path: String,
    pub working_directory: String,
    pub command: String,
    pub normalized_command: String,
    pub decision: TestCommandPlanDecision,
    pub risk_level: RiskLevel,
    pub approval_required: bool,
    pub reason: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TestCommandApprovalDecision {
    Approved = 0,
    Rejected = 1,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandApprovalDecisionRecord {
    pub decision_id: String,
    pub project_path: String,
    pub working_directory: String,
    pub command: String,
    pub normalized_command: String,
    pub plan_decision: TestCommandPlanDecision,
    pub decision: TestCommandApprovalDecision,
    pub risk_level: RiskLevel,
    pub approved: bool,
    pub approver: String,
    pub reason: String,
    pub created_at: String,
    pub summary: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandInvocationPlan {
    pub project_path: String,
    pub working_directory: String,
    pub command: String,
    pub normalized_command: String,
    pub executable: String,
    pub arguments: Vec<String>,
    pub risk_level: RiskLevel,
    pub approval_required: bool,
    pub reason: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandRunResult {
    pub project_path: String,
    pub working_directory: String,
    pub command: String,
    pub normalized_command: String,
    pub executable: String,
    pub arguments: Vec<String>,
    pub status: TestCommandStatus,
    pub exit_code: Option<i32>,
    pub duration_ms: u64,
    pub stdout_summary: String,
    pub stderr_summary: String,
    pub started_at: String,
    pub finished_at: String,
    pub timed_out: bool,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExecutorDryRunActionKind {
    FileWrite = 0,
    ShellTest = 1,
    McpLaunch = 2,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExecutorDryRunDecision {
    WouldExecute = 0,
    WaitingForApproval = 1,
    BlockedByRejection = 2,
    BlockedByPolicy = 3,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExecutorDryRunResult {
    pub project_id: String,
    pub conversation_id: String,
    pub action_kind: ExecutorDryRunActionKind,
    pub action_id: String,
    pub approval_item_id: String,
    pub consumed_decision_id: Option<String>,
    pub decision: ExecutorDryRunDecision,
    pub would_execute: bool,
    pub risk_level: RiskLevel,
    pub blocked_action: String,
    pub summary: String,
    pub safety_boundary: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandSummary {
    pub command: String,
    pub working_directory: String,
    pub status: TestCommandStatus,
    pub exit_code: Option<i32>,
    pub duration_ms: u64,
    pub stdout_summary: String,
    pub stderr_summary: String,
    pub started_at: String,
    pub finished_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestCommandResultSnapshot {
    pub project_id: String,
    pub conversation_id: String,
    pub result_id: String,
    pub title: String,
    pub status: TestCommandStatus,
    pub commands: Vec<TestCommandSummary>,
    pub total_passed: u32,
    pub total_failed: u32,
    pub total_skipped: u32,
    pub summary: String,
    pub updated_at: String,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AiModelHealthStatus {
    Healthy = 0,
    Degraded = 1,
    Unavailable = 2,
    Unknown = 3,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AiModelRoutingStrategy {
    Manual = 0,
    ByPrice = 1,
    ByPerformance = 2,
}

// FRB encodes this enum by variant ordinal; append new variants instead of reordering.
#[repr(i32)]
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum BudgetAdmissionStrategy {
    Allow = 0,
    Alert = 1,
    Downgrade = 2,
    Block = 3,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AiModelProfile {
    pub id: String,
    pub name: String,
    pub provider: String,
    pub provider_code: String,
    pub protocol: String,
    pub model_id: String,
    pub use_case: String,
    pub status: String,
    pub health_status: AiModelHealthStatus,
    pub last_test_status: String,
    pub last_test_latency_ms: u32,
    pub runtime_request_count_1m: u32,
    pub runtime_error_rate_basis_points: u32,
    pub runtime_p95_latency_ms: u32,
    pub input_price_per_thousand_tokens_micros: u32,
    pub output_price_per_thousand_tokens_micros: u32,
    pub max_tokens: u32,
    pub context_window_tokens: u32,
    pub timeout_seconds: u32,
    pub retry_count: u32,
    pub supported_reasoning_efforts: String,
    pub multimodal: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AiModelGroupProfile {
    pub id: String,
    pub name: String,
    pub description: String,
    pub routing_strategy: AiModelRoutingStrategy,
    pub status: String,
    pub use_case: String,
    pub model_ids: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AiModelRoutePlan {
    pub id: String,
    pub name: String,
    pub match_dimension: String,
    pub primary_model_id: String,
    pub fallback_model_ids: Vec<String>,
    pub trigger_summary: String,
    pub status: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ModelBudgetProfile {
    pub id: String,
    pub name: String,
    pub budget_level: String,
    pub target_name: String,
    pub budget_cycle: String,
    pub currency: String,
    pub budget_amount_cents: u32,
    pub used_amount_cents: u32,
    pub remaining_amount_cents: u32,
    pub usage_rate_basis_points: u32,
    pub alert_threshold_basis_points: u32,
    pub hard_limit_basis_points: u32,
    pub projected_request_cents: u32,
    pub strategy: BudgetAdmissionStrategy,
    pub allowed: bool,
    pub action_required: bool,
    pub route_id: String,
    pub fallback_group_id: String,
    pub message: String,
    pub cycle_start: String,
    pub cycle_end: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ModelRuntimeSnapshot {
    pub default_model_id: String,
    pub active_route_id: String,
    pub models: Vec<AiModelProfile>,
    pub groups: Vec<AiModelGroupProfile>,
    pub routes: Vec<AiModelRoutePlan>,
    pub budget: ModelBudgetProfile,
    pub updated_at: String,
}

#[cfg(test)]
mod tests {
    use super::{HomeSnapshot, PendingAction};
    use crate::policy::RiskLevel;

    #[test]
    fn empty_snapshot_does_not_require_attention() {
        assert!(!HomeSnapshot::empty().requires_attention());
    }

    #[test]
    fn pending_actions_require_attention() {
        let snapshot = HomeSnapshot {
            projects: Vec::new(),
            conversations: Vec::new(),
            pending_actions: vec![PendingAction {
                id: "act_1".to_string(),
                title: "Approve file patch".to_string(),
                scope: "orders.rs".to_string(),
                risk: RiskLevel::Medium,
            }],
            role_workflows: Vec::new(),
        };

        assert!(snapshot.requires_attention());
    }
}
