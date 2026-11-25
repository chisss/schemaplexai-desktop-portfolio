> **历史文档 · 2026-11-19 已取代**：本文记录旧独立本地原型，不再作为当前产品或验收要求。其中独立 Agent、离线等效 Web/Server、不调用 Server 等约束全部失效。当前定位是企业全员客户端，由 Server 统一执行 Agent；以 [当前设计](../DESIGN.md)为准。旧验收数字不代表新架构已完成。

# P2 Acceptance Audit

Date: 2026-06-02

## Scope

This audit checks the current SchemaPlexAI Desktop P2 scope against the active objective:

- Keep the current desktop Command Center design.
- Convert original `schemaplexai-web` and `schemaplexai-server` capabilities into local desktop equivalents.
- Implement P2 feature slices and UI upgrades.
- Further optimize the model runtime area.
- Do not call the original `schemaplexai-server`.

## Source Evidence Reviewed

- Product/engineering scope: `docs/milestone-2.md`
- UI direction: `docs/ui-redesign.md`
- Desktop UI: `app/lib/features/home/home_screen.dart`, `app/lib/features/settings/settings_screen.dart`
- Local memory store: `app/lib/features/home/data/local_memory_store.dart`
- Local approval decision store: `app/lib/features/home/data/local_approval_decision_store.dart`
- Flutter tests: `app/test/home_screen_test.dart`, `app/test/native_desktop_client_test.dart`
- Rust contracts: `native/src/model.rs`, `native/src/commands.rs`, `native/src/api.rs`
- Original Web references:
  - `schemaplexai-web/src/hooks/useAgentChat.ts`
  - `schemaplexai-web/src/pages/dashboard/components/ChatBubble.tsx`
  - `schemaplexai-web/src/pages/dashboard/components/AIChatAssistant.tsx`
  - `schemaplexai-web/src/types/cost.ts`
  - `schemaplexai-web/src/pages/system/components/ModelCardList.tsx`
  - `schemaplexai-web/src/pages/system/components/RouteRuleList.tsx`
  - `schemaplexai-web/src/pages/system/components/RouteRuleFormModal.tsx`
  - `schemaplexai-web/src/pages/system/components/ModelGroupTab.tsx`
  - `schemaplexai-web/src/pages/profile/UserMemoryPreferences.tsx`
  - `schemaplexai-web/src/api/userMemory.ts`
  - `schemaplexai-web/src/types/approvalCenter.ts`
  - `schemaplexai-web/src/pages/approval/ApprovalCenter.tsx`
- Original Server references:
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/entity/AiModel.java`
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/entity/AiModelRoute.java`
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/entity/AiModelGroup.java`
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/vo/cost/BudgetAdmissionVO.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/config/impl/AiModelGroupServiceImpl.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/cost/impl/BudgetAdmissionServiceImpl.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/ai/AiModelConfig.java`
  - `schemaplexai-server/schemaplexai-common/src/main/java/com/schemaplexai/common/enums/AgentExecutionEventTypeEnum.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/agent/execution/AgentExecutionEngine.java`
  - `schemaplexai-server/schemaplexai-task/src/main/java/com/schemaplexai/task/CostStatisticsTask.java`
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/entity/UserMemory.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/user/impl/UserMemoryServiceImpl.java`
  - `schemaplexai-server/schemaplexai-model/src/main/java/com/schemaplexai/model/vo/approval/ApprovalCenterItemVO.java`
  - `schemaplexai-server/schemaplexai-service/src/main/java/com/schemaplexai/service/approval/impl/ApprovalCenterServiceImpl.java`

## Requirement Matrix

| Requirement | Evidence | Status |
| --- | --- | --- |
| First-screen Command Center remains the desktop entry | `HomeScreen` still defaults to `_HomeDestination.commandCenter`; native window opens on Command Center | Passed |
| First users are Product Manager, Backend/Full-stack Engineer, QA Engineer, Data Engineer | `HomeSnapshot.roleWorkflows`; Command Center cards; `home_screen_test.dart` role workflow assertions | Passed |
| Selected role workbench appears before role deck | `_CommandCenter` renders `selectedWorkbench` before `_RoleWorkflowDeck`; Data Workbench test compares vertical order | Passed |
| Product Manager converts Spec capability | `SpecDocumentSnapshot`; `Spec Workbench`; test opens PM role and validates spec sections/checkpoints | Passed |
| Backend/Full-stack converts Agent/Diff/Approval capability | `DiffPreviewSnapshot`, `ExecutionTraceSnapshot`, execution ledger; Backend Workbench test validates patch plan/diff/approval/ledger | Passed |
| QA converts Quality/Test Runner capability | `TestCommandResultSnapshot`, `TestCommandExecutionPlan`, `TestCommandInvocationPlan`; QA Workbench test validates gate, approval, no-shell invocation, captured result | Passed |
| Data converts Database/Text2SQL capability | `DatabaseSchemaSnapshot`, `Text2SqlDraftSnapshot`; Data Workbench test validates schema, SQL risk, draft, referenced tables | Passed |
| Left workspace rail opens real destinations | Widget test `workspace rail opens project and workflow destinations`; native window inspection confirmed Projects, Specs, Database, Test Runs | Passed |
| Local project import is usable from the desktop UI | Header Import actions open `Import Local Project`, call `NativeDesktopClient.importProject(path)`, persist imported summaries through `LocalProjectCatalogStore`, merge imported projects into Home state, and select them only after catalog save succeeds; widget tests `project import dialog adds local project and selects it`, `imported project persists after reopening home screen`, `local project catalog store saves and loads project summaries`, and `project import save failure keeps catalog out of workspace` | Passed |
| Imported project stale paths are visible | `LocalProjectCatalogStore.loadWithPathStatus()` maps local project paths to `available`, `missing`, `moved`, or `unavailable`; Home uses that load path and widget test `reopened imported project shows missing path status` validates stale status rendering | Passed |
| Imported local projects are manageable without server calls | Project Workspace actions show `Reveal Path`, `Relink`, and `Remove from Catalog`; `LocalProjectCatalogStore.removeById()` removes only catalog metadata, `relinkProject()` preserves the existing project id while replacing the local path, and widget tests prove reveal feedback, relink persistence, and no disk deletion on remove | Passed |
| Local memory promotion is explicit and project-scoped | `LocalMemoryStore` persists `LocalMemoryEntry` rows locally, `Project Workspace` renders `Local Memory`, `Manual promotion only`, and `Visible conversation summary`, and widget/unit tests prove explicit promotion, idempotency, project scoping, and reopened visibility without server calls | Passed |
| Local memory management is explicit and local | `LocalMemoryStore.updateContent/deleteById/searchProjectMemories`; Project Workspace `Local Memory` renders local search, edit dialog, delete confirmation, and widget tests prove search filtering plus edit/delete persistence after reopening Home without prompt injection or server calls | Passed |
| Prompt context assembly preview is local and non-executing | `LocalPromptContextAssemblyPreview` assembles staged prompt, selected local project, selected conversation summary, local memory attribution, model/reasoning state, and P2 safety boundary; Command Center renders `Prompt Context Preview` and widget tests prove it updates from `Waiting for prompt` to `Staged` without sending prompts or exposing hidden reasoning | Passed |
| Prompt request draft preview is local and non-sending | `LocalPromptRequestDraftPreview` maps staged prompt context into visible `model_direct` or `role_workflow` draft fields mirroring `DirectChatRequest` and `AgentExecuteDTO`; Command Center renders `Prompt Request Draft`, changes to `Draft ready` after submit, and keeps `Request draft is local only.` visible without constructing provider payloads or calling `schemaplexai-server` | Passed |
| Provider adapter dry-run is local and secret-safe | `LocalProviderAdapterDryRunPreview` maps selected `AiModelProfile` protocol/provider/model id plus safe `LocalConfigDiscoverySnapshot` provider pointers into a Command Center `Provider Adapter Dry Run`; it shows adapter family/readiness, `Provider secrets are not imported.`, and `No provider request is sent in P2.` without reading API keys, instantiating SDK clients, probing endpoints, or calling `schemaplexai-server` | Passed |
| Local-first module differences are explicitly tracked before coding | `docs/local-first-difference-matrix.md` maps project import, memory, model config, MCP/Skill, thinking trace, reasoning strength, and approval from Web/cloud assumptions to desktop-local behavior | Passed |
| Settings mirrors model center without enterprise admin weight | Settings exposes model route, model cards, runtime health, safety gates, route catalog, model groups | Passed |
| Settings previews local cc-switch style configuration safely | `LocalConfigDiscovery` reads safe `settings.json` provider pointers, local proxy/failover flags, Skill metadata, and `cc-switch.db` presence; Settings shows `Local Configuration Preview` and states secrets are not imported | Passed |
| Local MCP/Skill discovery is read-only and risk-labeled | `LocalConfigDiscovery.mcpServers` parses local MCP manifests, redacts args/env/auth/header data, classifies stdio/http/sse risk, and Settings shows `MCP Servers N`, server transport/risk labels, local Skills, and the no-launch/no-secret boundary | Passed |
| Local MCP/Skill trust is explicit and local | `LocalToolTrustStore` persists trusted MCP/Skill ids to `tool-trust.json`; Settings `Local Tool Trust` rows show `Preview only` or `Trusted locally`; toggles persist after reopening while preserving the no-launch/no-secret boundary | Passed |
| Reasoning effort is local, persisted, and model-capability aware | `LocalSettingsStore.reasoningEffort`; Settings `Default reasoning effort`; `PromptComposer` Quick/Balanced/Deep control; `HomeTaskIntent.reasoningEffort`; `LocalModelRoutePlanner.resolveReasoningEffort` downgrades unsupported choices by selected local model support | Passed |
| Thinking/activity display converts Web stream events safely | `WorkSessionActivityItem` derives `Plan Step`, `Thinking Summary`, `Tool Progress`, `Approval Required`, and `Ledger Event` rows from local trace/diff/ledger snapshots; Backend Workbench widget test validates the rail and `Visible reasoning summary only` boundary | Passed |
| Permission approval converts Web Approval Center locally | `LocalPendingApprovalItem` and `buildLocalPendingApprovalItems` normalize local file write, shell/test, SQL, future policy, and legacy pending evidence; Home right rail renders `Pending Approvals`, source/risk labels, `Approve once` / `Reject once` for eligible file/shell items, `Decision unavailable` for ineligible items, and local decision status from `LocalApprovalDecisionStore` | Passed |
| Approval decisions persist locally without execution | `LocalApprovalDecisionStore` saves one latest local decision per approval item to `approvals.json`; Home right rail reopens with `Approved locally` / `Rejected locally` and `Local decision only`; widget and unit tests prove no executor call is needed for persistence | Passed |
| Workbenches preview executor-side approval consumption | Backend Workbench reads `LocalApprovalDecisionStore` through `localFileWriteApprovalItemId(diff)` and QA Workbench reads it through `localShellTestApprovalItemId(plan)`; both render `Executor Decision`, `Preview only`, and the local consume/stop/no-record message without executing tools; an active Backend Workbench refreshes after a right-rail approval decision | Passed |
| Approval-aware executor dry-run contracts are local and non-mutating | Rust/Dart bridge exposes `ExecutorDryRunResult` through `dryRunFileWrite` and `dryRunTestCommand`; Backend and QA workbenches render `Dry Run Contract`; Rust tests prove file-write dry-run never applies hunks and shell/test dry-run never calls command execution | Passed |
| Model management converts provider/protocol/health/pricing/token/reasoning fields | `AiModelProfile` includes provider/protocol, health, latency, error, context, reasoning, input/output cost; Settings displays these | Passed |
| Route rules convert fallback chain and match dimension | Settings shows active route and `Route Catalog` with `Match: task_type`, `Match: cost_budget`, trigger summary, primary model, and fallback models | Passed |
| Model groups convert fallback ordering and routing strategy | Settings `Model Groups` renders manual, by-performance, and by-price groups with primary fallback order, including `Budget safe fallback` | Passed |
| Budget admission converts cost control preview | `ModelRuntimeSnapshot.budget`; Settings `Budget Admission Preview`; tests validate usage, projected request, strategy, route, and fallback group | Passed |
| Settings preferences persist locally | `LocalSettingsStore`; `HomeScreen(settingsStore:)`; widget test `settings changes persist after reopening home screen` | Passed |
| Model enable/disable converts original active/inactive semantics | Original `ModelCardList` disable action and server `AiModel.status`; Settings model cards expose persisted local enablement switches; widget test `model enablement preferences persist after reopening settings` | Passed |
| Disabled model preferences affect route understanding | Settings `Route Decision Preview` uses `LocalModelRoutePlanner` to show available model count, disabled model names, selected local model, fallback execution chain, and blocked state when local preferences remove all route candidates | Passed |
| Local route planner avoids unavailable fallback promotion | Unit tests verify unavailable fallback candidates are not promoted even when runtime metrics look clean; exact 20% error and 30s P95 thresholds reroute to healthy fallback candidates | Passed |
| Runtime mode reflects actual bridge/sample/pending state | `NativeRuntimeMode`; Settings overview and status rail tests validate Native bridge mode | Passed |
| Local-first/no server dependency | Rust native APIs and sample data are local; no frontend code calls original `schemaplexai-server` endpoints for P2 surfaces | Passed |
| Native macOS launches | `app/script/build_and_run.sh --verify` returns `SchemaPlexAI Desktop is running with a visible app window.` | Passed |
| Bundled Rust bridge uses valid macOS framework layout | `package_native_framework.sh` creates `Versions/A/Resources/Info.plist` and root symlinks; `otool -D` and `codesign --verify --deep --strict` pass | Passed |

## Fresh Verification

- `flutter analyze`: passed with `No issues found`
- `flutter test`: passed 122 tests
- `cargo test --manifest-path native/Cargo.toml`: passed 107 tests
- `app/script/build_and_run.sh --verify`: built the native macOS debug app and confirmed a visible on-screen app window via WindowServer metadata
- Native window inspection from the prior P2 audit pass:
  - Command Center renders role workflow cards
  - Projects, Specs, Database, and Test Runs open real local destinations
  - Settings renders Route Catalog with active route, match dimension, trigger summary, and fallback chain
- Widget/native contract verification from this pass:
  - Settings renders Route Catalog with active route, `task_type` and `cost_budget` match dimensions, trigger summaries, and fallback chains
  - Settings renders Model Groups with manual, by-performance, and by-price routing strategies
  - Settings renders Budget Admission Preview with project monthly budget, 80.0% usage, alert strategy, projected request cost, and allowed-with-attention state
  - Settings renders Local Configuration Preview from a cc-switch style directory, including provider pointers, local Skill count, MCP/model catalog presence, and the no-secret-import boundary
  - Settings renders MCP manifest discovery with `figma sse High`, `filesystem stdio Medium`, and `MCP servers are not launched in preview mode.`
  - Settings persists the default reasoning effort after reopening the Home shell
  - PromptComposer submits `HomeTaskIntent.reasoningEffort`, and Home downgrades unsupported saved defaults such as Deep on DeepSeek Coder to Balanced with a visible note
  - Backend Workbench renders `Activity Timeline`, `Plan Step`, `Thinking Summary`, `Tool Progress`, `Approval Required`, `Ledger Event`, and `Visible reasoning summary only`
  - Home right rail renders unified local `Pending Approvals` with `File write`, `Shell/Test`, `SQL write`, `Local preview only`, `Approve once`, `Reject once`, and `Decision unavailable`
  - Home right rail records a local approval decision, then reopens with `Approved locally` and `Local decision only`
  - Home right rail records a local rejection decision and shows `Rejected locally`
  - `LocalApprovalDecisionStore` round-trips JSON records, indexes the latest decision by approval item id, replaces older decisions for the same item by parsed timestamp, and serializes concurrent decisions for different approval items
  - Backend Workbench previews a right-rail `Approve once` decision with `Executor would consume approval`
  - Backend Workbench refreshes its executor decision preview after a right-rail approval is recorded while the workbench is already open
  - QA Workbench previews a right-rail `Reject once` decision with `Executor would stop before execution`
  - Backend Workbench renders `Dry Run Contract`, file-write would-execute summary, and `No file writes occur in P2 dry-run mode.`
  - QA Workbench renders `Dry Run Contract`, shell/test would-execute summary, and `No shell/test command is spawned in P2 dry-run mode.`
  - Project Workspace renders `Local Memory`, promotes the current visible conversation summary into project memory, and shows the promoted memory after reopening the Home shell with the same local memory store
  - `LocalMemoryStore` round-trips JSON records, deduplicates promotion by stable id, scopes reads by project, stores visible-summary-only content, updates content while preserving metadata, rejects blank edits, deletes rows by id, and searches project rows case-insensitively
  - Project Workspace local memory UI filters rows through `Search local memories`, shows `Search is local only`, edits content through `project-memory-edit-content`, deletes only after `project-memory-delete-confirm`, and preserves those changes after reopening Home
  - Imported project catalog status detection covers `available`, `missing`, `moved`, and `unavailable`, and Home renders `missing` after reopening with a stale local path
  - Settings persists local runtime preferences after reopening the Home shell
  - Settings persists per-model local enablement after reopening the Home shell
  - Settings updates Route Decision Preview through `LocalModelRoutePlanner`; disabling DeepSeek makes `Cost budget guard` select Claude Sonnet and show the effective local execution chain
  - Local route planner keeps unavailable fallbacks out of promotion decisions and treats threshold equality as unhealthy
  - Project import dialog adds a local project, selects it in Projects workspace, keeps it visible/selectable after reopening HomeScreen with the same local project catalog, and blocks unsaved imports from appearing as cataloged projects when persistence fails
  - Project Workspace reveals the selected imported project's local path, relinks an imported project while preserving the original project id, and removes a catalog project without deleting its local directory
  - Settings renders `Local Tool Trust`, persists local MCP/Skill trusted ids, and reopens with `Trusted locally` without launching MCP servers or importing secrets
  - Command Center renders `Prompt Context Preview`, updates the user prompt section from `Waiting for prompt` to `Staged` after submit, and keeps `No prompt is sent in P2 preview mode.` visible
  - Command Center renders `Prompt Request Draft`, updates the draft from `Waiting for prompt` to `Draft ready`, shows `model_direct`, and keeps `Request draft is local only.` visible
  - Command Center renders `Provider Adapter Dry Run`, updates to `Dry-run ready` with an injected safe cc-switch provider pointer, shows `OpenAI-compatible`, and keeps provider-secret/no-provider-request boundaries visible

## Notes And Follow-Ups

- P2 scope is currently evidenced as green for implemented slices through P2-S.
- Flutter web preview is still not configured, so gstack cannot inspect the live Flutter app in a browser. Native macOS window inspection is the current UI evidence source.
- Future P2/P3+ work should cover real executor consumption of local approval decisions, live local activity streaming, opt-in memory prompt injection with attribution, Git/credential import modes, MCP process launch/tool schema discovery gated by trust, team/shared workflows, enterprise policy sync, full editable model catalogs, and real model-budget admission controls that use local spend history rather than the current P2 read-only route preview plus persisted runtime/model enablement preferences.
