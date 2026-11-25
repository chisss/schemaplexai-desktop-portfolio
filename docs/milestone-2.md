> **历史文档 · 2026-11-19 已取代**：本文记录旧独立本地原型，不再作为当前产品或验收要求。其中独立 Agent、离线等效 Web/Server、不调用 Server 等约束全部失效。当前定位是企业全员客户端，由 Server 统一执行 Agent；以 [当前设计](../DESIGN.md)为准。旧验收数字不代表新架构已完成。

# Milestone 2: Role Workflows and Model Runtime

## Goal

P2 turns the desktop app from a first-screen prototype into a local role workflow workbench. It keeps the current Command Center design and converts the original Web/Server capabilities into offline-first desktop contracts instead of calling `schemaplexai-server`.

## Source Capability Map

| Original capability | Web source | Server source | Desktop conversion |
| --- | --- | --- | --- |
| AI model management | `schemaplexai-web/src/pages/system/SystemConfig.tsx`, `ModelCardList.tsx` | `SystemConfigService`, `AiModel`, `AiModelConfig` | Local model runtime snapshot, provider/protocol metadata, health, pricing, timeout, token limits |
| Model routing, fallback, and budget admission | `RouteRuleList.tsx`, `ModelGroupTab.tsx`, `types/cost.ts` | `AIModelRouter`, `AiModelRoute`, `AiModelGroup`, `BudgetAdmissionService`, `CostStatisticsTask` | Local route chain preview, model group fallback ordering, and read-only budget admission preview |
| Product requirement to Spec | `SpecCreate.tsx`, `SpecEditor.tsx` | Spec service and workflow review models | Project-scoped spec drafting workflow with approval checkpoints |
| QA change to tests | `QualityList.tsx`, `QualityRuleConfig.tsx` | Quality evaluation and test result services | Local test planning, command approval, result capture, quality gate snapshot |
| Backend task to patch | Agent pages, approval center, diff preview | Agent execution, approval, workflow node review | Inline execution ledger, diff preview, file patch approval flow |
| Data schema to safe SQL | Database and Text2SQL pages | Database schema and SQL risk services | Local schema snapshot, Text2SQL draft, write-risk gate |

## P2 Product Scope

- Role entry points: Product Manager, Backend/Full-stack Engineer, QA Engineer, and Data Engineer.
- Command Center stays the first screen and routes tasks by workflow lens.
- Selected role workbenches must appear before the role deck after a user chooses a role, keeping the active workflow visible in the first desktop viewport.
- Settings gains a model runtime view that mirrors the original system model center without enterprise admin weight.
- Settings persists local model/runtime, safety, indexing, and telemetry preferences to a desktop-local JSON file.
- Settings runtime health must reflect the actual local runtime mode: Native bridge, Sample fallback, or Pending.
- Each role workflow must show: context, planned actions, approval needs, execution trace, and verification state.
- Left workspace navigation must open real local destinations for Projects, Specs, Database, and Test Runs instead of acting as decorative labels.
- Reopened imported local projects must show whether their path is available, missing, moved, or unavailable.
- Project Workspace must let users explicitly promote visible conversation summaries into project-scoped local memory without server calls or hidden chain-of-thought storage.
- P2 remains single-machine and local-first. Team Agent, enterprise policy sync, shared archives, and collaboration backends stay P3+.

## P2 Engineering Slices

1. **Model runtime snapshot**
   - Add Rust/Dart contract for models, model groups, route chains, health, latency, token limits, and reasoning support.
   - Surface it in Settings with the existing desktop visual language.
   - Status: implemented and optimized. Settings now shows the active route chain, Route Catalog with match dimension and trigger summary, per-model health/latency/error/context/cost signals, local model groups with routing strategy and primary fallback order, and a local route planner that computes the effective selected model/fallback chain from local enablement and snapshot health. This converts original `SystemConfig`, `RouteRuleList`, `ModelGroupTab`, server `AIModelRouter`, and server cost-estimation concepts into a desktop-local runtime view. The model runtime now includes both `task_type` and `cost_budget` route dimensions plus manual, by-performance, and by-price model group strategies, with a local read-only budget admission preview mapped from the original `BudgetAdmissionService` and `CostStatisticsTask` alert thresholds.

2. **Local settings persistence**
   - Persist desktop runtime choices outside the original Web/Server admin plane.
   - Store default model route, local model enablement, approval threshold, inline execution, bridge fallback, file/shell/SQL approvals, indexing, and telemetry flags in a local JSON file.
   - Status: implemented. `LocalSettingsStore` writes to `%APPDATA%/SchemaPlexAI Desktop/settings.json` on Windows or `$HOME/.schemaplexai-desktop/settings.json` on macOS/Linux, with an injectable file path for tests. `HomeScreen` passes the store into `SettingsScreen`, and Settings loads/saves preferences as users change controls. Model cards now include a persisted `Enabled locally` / `Disabled locally` switch, mapping original Web model disable and server `AiModel.status active/inactive` semantics into a desktop-local preference. The local `Route Decision Preview` now uses `LocalModelRoutePlanner` to show the selected local model, fallback execution chain, disabled/missing skips, and blocked state after local enablement preferences are applied.

3. **Role workflow dashboard**
   - Add role cards to Command Center using current project and pending action context.
   - Selecting a role preconfigures prompt composer mode and acceptance hints.
   - Status: implemented. `HomeSnapshot` now includes Product Manager, Backend/Full-stack Engineer, QA Engineer, and Data Engineer workflow profiles mapped from the original Spec, Agent approval, Quality, and Text2SQL capabilities. Command Center cards show context, planned steps, risk, artifact, approval gate, and role-specific prompt seeds.

4. **Spec workflow workbench**
   - Convert product-manager task prompts into spec sections and approval checkpoints.
   - Reuse existing `SpecDocumentSnapshot` contract.
   - Status: implemented. Selecting Product Manager opens a local Spec Workbench with drafted sections and approval checkpoints.

5. **QA workflow workbench**
   - Convert code change/test prompts into approved no-shell test command plans.
   - Reuse `TestCommandExecutionPlan`, `TestCommandInvocationPlan`, and result snapshots.
   - Status: implemented. Selecting QA Engineer opens a local QA Workbench with quality gate, approval gate, no-shell invocation, and captured result sections.

6. **Backend patch workflow**
   - Expand diff preview from sample snapshot into project-scoped file patch planning.
   - Preserve explicit approval before file writes.
   - Status: implemented. Selecting Backend/Full-stack Engineer opens a local Backend Workbench with patch plan, diff preview, file write approval, and execution ledger sections.

7. **Data workflow**
   - Connect schema snapshot and Text2SQL draft into a safe SQL review surface.
   - Keep destructive SQL rejected unless an explicit future approval flow exists.
   - Status: implemented. Selecting Data Engineer opens a local Data Workbench with schema snapshot, SQL risk gate, Text2SQL draft, referenced tables, and write-SQL blocking. Billing's default project/conversation now has native Rust schema/Text2SQL seed data, so the first-screen Data workflow is not an empty state.

8. **Workspace navigation closure**
   - Convert the left rail from visual navigation into real desktop destinations.
   - Route Projects to a project workspace overview, Specs to the local Spec Workbench, Database to the Data Workbench, and Test Runs to the QA Workbench.
   - Status: implemented. The wide left rail and compact navigation now expose clickable destinations backed by widget tests. Native Rust seed workspaces use local temporary project directories so the QA no-shell test-command planner can validate seeded commands without calling `schemaplexai-server`.

9. **Local project import UX**
   - Convert the original Web `ProjectImport` local source flow and server `Workspace.localPath/sourceType/status` concepts into a desktop-first local path import.
   - Keep P2 import single-machine and read-only by default: no Git credential flow, no clone operation, no server workspace mutation.
   - Status: implemented. Command Center and Projects header import actions open an `Import Local Project` dialog, call `NativeDesktopClient.importProject(path)`, persist imported project summaries to a desktop-local `projects.json` catalog, merge the catalog into the Home snapshot, select the imported project, and show it in Projects/Recent Projects after reopening without calling `schemaplexai-server`.

10. **Local-first difference checkpoint**
   - Before coding new desktop modules, compare the original Web/cloud assumption with the required local desktop behavior.
   - Required checkpoint areas: local project import, local memory, local model config discovery, MCP/Skill config, thinking trace display, reasoning effort, and permission approval.
   - Status: design checkpoint added in `docs/local-first-difference-matrix.md`. P2-B local config discovery preview is implemented in Settings: it reads cc-switch safe metadata, current provider pointers, local Skill metadata, and MCP/model catalog presence without importing provider secrets or opening secret-bearing rows.

11. **Reasoning effort preference**
   - Convert the original Web `AIChatAssistant.reasoningStrength` control and server `AiModelConfig.supportedReasoningEfforts` check into a desktop-local preference and prompt intent contract.
   - Keep P2 local-only: no calls to `schemaplexai-server`, no provider request execution yet, and no hidden chain-of-thought exposure.
   - Status: implemented. `LocalSettingsStore` now persists the default reasoning effort, Settings exposes Quick/Balanced/Deep as `Default reasoning effort`, `PromptComposer` shows a compact reasoning control, `HomeTaskIntent` carries the effective effort, and `LocalModelRoutePlanner.resolveReasoningEffort` downgrades unsupported choices against the selected local model capability with a visible note such as `Deep is not supported by DeepSeek Coder; using Balanced.`

12. **Local MCP/Skill discovery**
   - Convert the original Web MCP/Skill integration management into a desktop-local discovery preview.
   - Keep P2 read-only: do not launch stdio MCP processes, probe HTTP/SSE endpoints, health-check servers, discover live tools, import secrets, or mark anything trusted.
   - Status: implemented. `LocalConfigDiscovery` now parses cc-switch-style `mcp.json`, `mcp-servers.json`, and safe `settings.json.mcpServers` metadata, redacts launch args/env/auth/header data, classifies `stdio` as Medium risk and HTTP/SSE as High risk, counts declared tool metadata, and Settings renders MCP server count plus name/transport/risk labels next to local Skill metadata.

13. **Thinking and approval activity rail**
   - Convert original Web/Server agent stream events (`THINKING`, `PLAN_STEP`, `TOOL_START`, `TOOL_END`, `APPROVAL_REQUIRED`) into a desktop-local timeline.
   - Keep P2 read-only and safe: do not expose hidden chain-of-thought, execute tools, mutate approvals, or call `schemaplexai-server`.
   - Status: implemented. Backend Workbench now derives an `Activity Timeline` from `ExecutionTraceSnapshot`, `DiffPreviewSnapshot`, and `ExecutionLedgerEvent` snapshots. It shows `Plan Step`, `Thinking Summary`, `Tool Progress`, `Approval Required`, and `Ledger Event` rows with local risk/source metadata and the explicit `Visible reasoning summary only` boundary.

14. **Local memory promotion**
   - Convert original Web/Server `UserMemory` explicit creation and memory list concepts into a desktop-local, project-scoped seed memory system.
   - Keep P2 explicit-only: no automatic extraction, no hidden chain-of-thought storage, no vector index, no prompt injection, and no calls to `schemaplexai-server`.
   - Status: implemented. `LocalMemoryStore` persists `LocalMemoryEntry` rows to `%APPDATA%/SchemaPlexAI Desktop/memory.json` on Windows or `$HOME/.schemaplexai-desktop/memory.json` on macOS/Linux. Project Workspace renders `Local Memory`, labels `Manual promotion only` and `Visible conversation summary`, promotes the selected conversation through `Promote Current Summary`, scopes the saved list to the selected project, and reloads entries after reopening the Home shell.

15. **Local project stale-path state**
   - Convert original Web/Server workspace `localPath/workspaceStatus` assumptions into a desktop-local path availability check.
   - Keep P2 metadata-only: no recursive indexing, no repair heuristics, no automatic catalog deletion, and no server calls.
   - Status: implemented. `LocalProjectCatalogStore.loadWithPathStatus()` resolves persisted imported paths to `available`, `missing`, `moved`, or `unavailable`, and `HomeScreen` uses that status-aware load path when merging the local catalog.

16. **Unified local pending approvals rail**
   - Convert original Web/Server `ApprovalCenterItem` aggregation into a desktop-local, action-scoped pending approvals surface.
   - Keep P2 read-only: no approve/reject buttons, no approval mutation, no tool execution, no local ledger writes, and no calls to `schemaplexai-server`.
   - Status: implemented. `LocalPendingApprovalItem` normalizes pending local evidence from `DiffPreviewSnapshot`, `TestCommandExecutionPlan`, `Text2SqlDraftSnapshot`, optional future policy sources, and legacy `HomeSnapshot.pendingActions`. The Home right rail renders `Pending Approvals` with File write, Shell/Test, SQL write, source/risk labels, and `Local preview only` boundaries while retaining the existing execution trace and policy sections.

17. **Local approval decision ledger**
   - Convert original Web/Server approval review mutations into desktop-local, one-time decision records.
   - Keep P2 non-executing: decisions do not apply patches, run shell commands, execute SQL, launch MCP/Skill tools, or call `schemaplexai-server`.
   - Status: implemented. `LocalApprovalDecisionStore` persists `LocalApprovalDecisionRecord` rows to `%APPDATA%/SchemaPlexAI Desktop/approvals.json` on Windows or `$HOME/.schemaplexai-desktop/approvals.json` on macOS/Linux. The Home right rail now shows `Approve once` / `Reject once` for file-write and shell/test approvals, writes the latest local decision per approval item, and reopens with `Approved locally` or `Rejected locally` plus `Local decision only`. SQL, MCP/Skill, model config, memory, and legacy items remain `Decision unavailable` in P2.

18. **Approval decision consumption preview**
   - Connect the local decision ledger to the role workbenches without enabling execution.
   - Keep P2 preview-only: file patch and shell/test executors show what they would consume, but still do not apply patches, run commands, call SQL/MCP/Skill tools, or call `schemaplexai-server`.
   - Status: implemented. `localFileWriteApprovalItemId` and `localShellTestApprovalItemId` keep the right rail and workbenches aligned on the same approval ids. Backend Workbench `File Write Approval` and QA Workbench `Approval Gate` now render `Executor Decision`, `Preview only`, and either `Executor would consume approval`, `Executor would stop before execution`, or `No local decision recorded` based on `LocalApprovalDecisionStore`. Active workbenches refresh after a right-rail local decision, and Backend ledger preview falls back safely if the local stream does not emit quickly.

19. **Approval-aware executor dry-run contracts**
   - Convert approval consumption preview into native executor-adjacent dry-run contracts.
   - Keep P2 non-mutating: dry-run reports whether future file-write and shell/test executors would proceed, wait, stop on local rejection, or stop on local policy, but still does not write files or spawn shell/test commands.
   - Status: implemented. Rust/Dart bridge now exposes `ExecutorDryRunResult`, `ExecutorDryRunActionKind`, and `ExecutorDryRunDecision` plus `dryRunFileWrite` and `dryRunTestCommand`. Backend Workbench and QA Workbench render `Dry Run Contract` under the existing approval preview, showing the consumed local decision, would-execute/stop state, blocked action summary, and explicit P2 safety boundary.

20. **Local project management actions**
   - Convert original Web/Server workspace update/delete assumptions into desktop-local project catalog management.
   - Keep P2 catalog-only: reveal is path feedback only, relink updates the local `projects.json` entry after native path validation, and remove never deletes disk files or calls `schemaplexai-server`.
   - Status: implemented. Project Workspace now exposes `Reveal Path`, `Relink`, and `Remove from Catalog` for imported local projects. `LocalProjectCatalogStore.removeById()` persists catalog removal, `relinkProject()` preserves the existing project id while replacing local path metadata, and Home updates selected project state only after catalog persistence succeeds.

21. **Local MCP/Skill trust enablement**
   - Convert original Web/Server integration trust and tool binding assumptions into a desktop-local trust ledger.
   - Keep P2 non-executing: trust only records an allow-list for discovered MCP servers and Skills; it does not launch stdio MCP, probe HTTP/SSE, execute tools, import secrets, or call `schemaplexai-server`.
   - Status: implemented. `LocalToolTrustStore` persists trusted MCP/Skill ids to `tool-trust.json`, Settings renders `Local Tool Trust` rows for discovered MCP servers and Skills, each row shows `Preview only` or `Trusted locally`, and toggles persist after reopening Settings.

22. **Local memory management**
   - Convert original Web/Server `UserMemoryPreferences` list/filter/update/delete controls into desktop-local project memory management.
   - Keep P2 explicit and local: search is in-memory over JSON rows, edit updates visible content only, delete removes the selected local memory after confirmation, and no prompt injection, automatic extraction, vector/FTS index, sync, or `schemaplexai-server` call is introduced.
   - Status: implemented. `LocalMemoryStore` now supports `updateContent`, `deleteById`, and `searchProjectMemories`. Project Workspace `Local Memory` adds `Search local memories`, `Search is local only`, row edit/delete icon actions, an edit dialog, and delete confirmation. Widget tests prove search filtering, edit persistence after reopening Home, and delete persistence after reopening Home.

23. **Trusted MCP launch dry-run contract**
   - Convert original Web/Server MCP enablement, tool binding, and `McpToolExecutor` launch assumptions into a desktop-local native dry-run contract.
   - Keep P2 non-executing: the dry-run consumes sanitized local MCP discovery metadata and local trust state, but does not spawn stdio MCP, probe HTTP/SSE, enumerate live tools, import secrets, execute tools, or call `schemaplexai-server`.
   - Status: implemented. Rust/Dart bridge now exposes `dryRunMcpLaunch` and appends `McpLaunch` to `ExecutorDryRunActionKind`. Settings `Local Tool Trust` MCP rows render `Launch dry-run: Waiting for trust`, `Would launch later`, or `Blocked by policy` based on the local trust ledger, transport, and P2 safety policy.

24. **Local memory injection attribution preview**
   - Convert original Web/Server `UserMemoryInjectionServiceImpl` prompt-section behavior into a desktop-local attribution preview.
   - Keep P2 preview-only: planner reads already-loaded local JSON memories, explains eligibility and exclusions, but does not build/send prompts, auto-extract memories, update usage counters, store hidden chain-of-thought, or call `schemaplexai-server`.
   - Status: implemented. `LocalMemoryInjectionPreview` derives included/excluded candidates from project-scoped active explicit normal memories, sorts pinned/newest first, caps included rows at three, and estimates visible context characters. Project Workspace `Local Memory` now renders `Memory Context Preview`, `Attribution preview only`, reference counts, inclusion reasons, exclusion count, and `No prompt is sent in P2 preview mode.`

25. **Local MCP/Skill tool approval request preview**
   - Convert original Web/Server `PendingToolApproval`, `ToolExecutionGate`, MCP tool binding, Skill execution, and Approval Center request concepts into desktop-local approval request previews.
   - Keep P2 non-executing: the preview consumes sanitized local MCP/Skill discovery metadata and local trust state, but does not launch MCP processes, probe HTTP/SSE endpoints, enumerate live tools, execute Skills, import secrets, mutate MCP/Skill approval decisions, or call `schemaplexai-server`.
   - Status: implemented. `LocalToolApprovalPreview` maps discovered MCP servers and local Skills into `LocalPendingApprovalSource` rows for the Home right rail. Untrusted rows show `Trust required`; trusted rows show `Approval preview`; MCP risk follows sanitized discovery risk; Skill rows remain Medium risk. The rail renders `MCP tool approval preview` and `Skill execution approval preview` under `Pending Approvals`, and P2 keeps these rows `Decision unavailable` so tool execution cannot be approved yet.

26. **Local prompt context assembly preview**
   - Convert original Web/Server `useAgentChat`, `DirectChatController`, `ContextInjector`, `AgentChatMemoryCompactor`, and `UserMemoryInjectionServiceImpl` prompt assembly concepts into a desktop-local Command Center context preview.
   - Keep P2 preview-only: the panel explains staged prompt, local project, selected conversation summary, local memory attribution, selected model/reasoning effort, and safety boundaries, but does not build a provider request, send prompts, expose hidden chain-of-thought, update memory usage, execute tools, or call `schemaplexai-server`.
   - Status: implemented. `LocalPromptContextAssemblyPreview` creates immutable preview sections with status labels and visible character estimates. Command Center stores the last staged `HomeTaskIntent`, renders `Prompt Context Preview` after the composer, updates from `Waiting for prompt` to `Staged` after submit, and keeps the exact `No prompt is sent in P2 preview mode.` safety boundary visible.

27. **Local prompt request draft preview**
   - Convert original Web/Server `useAgentChat`, `DirectChatController.DirectChatRequest`, and `AgentExecuteDTO` request payload fields into a desktop-local request draft preview.
   - Keep P2 preview-only: the panel shows direct-model or role-workflow draft fields, effective local model/reasoning effort, context section ids, output format, empty attachments, and safe execution flags, but does not construct a provider request, send prompts, import secrets, execute tools, write memory usage, or call `schemaplexai-server`.
   - Status: implemented. `LocalPromptRequestDraftPreview` maps staged `HomeTaskIntent` plus `LocalPromptContextAssemblyPreview` into visible `model_direct` or `role_workflow` draft fields. Command Center renders `Prompt Request Draft` after the context preview, moves from `Waiting for prompt` to `Draft ready` after submit, and keeps `Request draft is local only.` visible.

28. **Local provider adapter dry-run preview**
   - Convert original Web/Server model form, `AiModelConfig`, `AIModelRouter`, and `LangChain4jModelFactory` adapter assumptions into a desktop-local provider readiness preview.
   - Keep P2 preview-only: the panel shows selected local provider/protocol/model id, adapter family, effective reasoning effort, safe cc-switch provider pointer metadata, proxy/failover flags, and secret/no-network safety boundaries, but does not read API keys, instantiate provider SDKs, probe HTTP endpoints, send prompts, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderAdapterDryRunPreview` combines `LocalPromptRequestDraftPreview`, selected `AiModelProfile`, `LocalConfigDiscoverySnapshot`, and reasoning resolution into `Dry-run ready`, `Config missing`, `Provider pointer missing`, or `Unsupported protocol` states. Command Center renders `Provider Adapter Dry Run` after the request draft and keeps `Provider secrets are not imported.` plus `No provider request is sent in P2.` visible.

29. **Local provider request approval gate**
   - Convert original Web/Server direct chat request, model router, provider adapter, budget admission, and approval-center assumptions into a desktop-local model request gate.
   - Keep P2 preview-only: the gate shows network access, projected model pricing, visible request fields, provider readiness, and explicit approval requirement, but does not read secrets, instantiate SDK clients, probe endpoints, send prompts, approve model requests, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderRequestApprovalGate` consumes `LocalPromptRequestDraftPreview`, `LocalProviderAdapterDryRunPreview`, and selected `AiModelProfile` to produce `Waiting for provider readiness`, `Blocked by local policy`, or `Approval required`. Command Center renders `Provider Request Approval Gate` after the adapter dry-run, and the Home right rail now shows `Model request` pending approval evidence with `Decision unavailable` in P2.

30. **Local provider request export package preview**
   - Convert original Web/Server direct chat and agent execution request fields into a desktop-local export package summary that can be reviewed before any future provider execution.
   - Keep P2 preview-only: the package shows request kind, provider/model/adapter, reasoning effort, conversation id, context section ids, visible field count, and safety flags, but does not create a provider HTTP body, write an export file, import secrets, execute tools, update memory usage, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderRequestExportPackagePreview` consumes the request draft, provider adapter dry-run, provider request approval gate, and selected model profile to produce `Waiting for approval gate`, `Blocked by local policy`, or `Export ready`. Command Center renders `Provider Request Export Package` after the approval gate and keeps `sendProviderRequest=false`, `importProviderSecrets=false`, `executeTools=false`, and `memoryWriteEnabled=false` visible.

31. **Local provider execution policy simulator**
   - Convert original Web/Server `AgentRuntimeOrchestrator`, `AIModelRouter`, `BudgetAdmissionService`, `SystemConfigServiceImpl`, and Approval Center execution assumptions into a desktop-local model execution policy simulator.
   - Keep P2 non-executing: the simulator shows model approval, provider network, provider secrets, budget admission, tool execution, memory write, telemetry, and indexing outcomes, but does not approve model requests, construct HTTP URLs/headers/bodies, read secrets, instantiate SDKs, write audit records, execute tools, mutate memory, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderExecutionPolicySimulation` consumes the export package preview, provider request approval gate, selected model profile, and `LocalSettingsPreferences` to produce `Waiting for export package`, `Blocked by local policy`, or `Waiting for model approval`. Command Center renders `Provider Execution Policy Simulator` after the export package and makes the P2 network/secrets/tool/memory boundaries visible.

32. **Local model request decision ledger**
   - Convert original Web/Server model approval review mutations into a desktop-local audit decision for staged provider requests.
   - Keep P2 non-executing: approving or rejecting a model request only writes a local ledger record; it does not send provider requests, read provider secrets, instantiate SDKs, execute tools, mutate memory, or call `schemaplexai-server`.
   - Status: implemented. The Home right rail now treats `Model request` as eligible for `Approve once` / `Reject once`, writes `LocalPendingApprovalKind.modelRequest` records through `LocalApprovalDecisionStore`, and re-renders the row as `Approved locally` or `Rejected locally` with `Local decision only`. SQL, MCP/Skill, model config, memory, and legacy rows remain decision-unavailable in P2.

33. **Local provider execution audit package preview**
   - Convert original Web/Server Approval Center audit export and direct chat runtime persistence assumptions into a desktop-local audit package preview.
   - Keep P2 non-executing: the package joins sanitized export package, policy simulator status, provider gate status, and local model request decision, but does not write audit files, send provider requests, build HTTP payloads, read secrets, execute tools, mutate memory, persist chat messages, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderExecutionAuditPackagePreview` produces `Waiting for export package`, `Blocked by local policy`, `Waiting for local model decision`, `Rejected locally`, or `Audit ready`. Command Center renders `Provider Execution Audit Package` after the policy simulator, reads the matching `modelRequest` record from `LocalApprovalDecisionStore`, refreshes after right-rail local approval, and keeps `sendProviderRequest=false`, `readyForExecution=false`, `writeAuditFile=false`, `executeTools=false`, and `memoryWriteEnabled=false` visible.

34. **Local provider execution audit store**
   - Convert original Web/Server Approval Center audit export and processed approval history into a desktop-local JSON audit ledger.
   - Keep P2 non-executing: saving an audit package only records safe visible metadata and false execution flags; it does not write provider HTTP bodies, read secrets, send model requests, execute tools, persist chat messages, mutate memory, or call `schemaplexai-server`.
   - Status: implemented. `LocalProviderExecutionAuditPackageStore` persists `provider-execution-audits.json`, returns empty on missing/invalid JSON, upserts the latest record per `auditPackageId`, and filters secret-bearing field keys. The audit panel shows `Save audit package` when the preview is `Audit ready`, writes through the injected local store, and refreshes to `Saved locally`.

35. **Local provider execution runbook preview**
   - Convert original Web/Server `AgentRuntimeOrchestrator`, `AgentExecuteDTO`, `AgentExecutionEngine`, chat memory persistence, output security, and Approval Center audit export assumptions into a desktop-local runbook preview.
   - Keep P2 non-executing: the runbook explains the future handoff sequence after a saved audit exists, but provider send, secret loading, SDK creation, chat persistence, memory writes, and tool execution remain disabled.
   - Status: implemented. `LocalProviderExecutionRunbookPreview` produces `Waiting for audit package`, `Blocked by local policy`, `Rejected locally`, `Waiting for saved audit`, or `Runbook ready`. The existing `Provider Execution Audit Package` panel now includes `Provider Execution Runbook Preview`, reuses the saved audit record loaded from `LocalProviderExecutionAuditPackageStore`, and keeps `sendProviderRequest=false`, `readProviderSecrets=false`, `instantiateProviderSdk=false`, `persistChatMessages=false`, `memoryWriteEnabled=false`, and `executeTools=false` visible.

## Acceptance Gates

- `flutter analyze` and `flutter test` pass after every slice.
- Rust tests pass for new native contracts.
- `./script/build_and_run.sh --verify` launches the macOS app and verifies a visible on-screen app window.
- UI remains consistent with the current three-column Command Center and Settings workbench.

## Current Verification

- `flutter analyze` passes.
- `flutter test` passes 155 tests.
- `cargo test --manifest-path native/Cargo.toml` passes 107 tests.
- `app/script/build_and_run.sh --verify` launches the native macOS app and verifies a visible on-screen app window.
- Native framework packaging uses a macOS versioned framework layout under `Versions/A`, so full Xcode validation accepts the bundled Rust bridge.
- Window inspection confirms role workflow cards render in Command Center; Product Manager, QA Engineer, Backend/Full-stack Engineer, and Data Engineer now open their local workbenches without calling `schemaplexai-server`.
- Window inspection confirms the left rail opens Projects, Specs, Database, and Test Runs as real local destinations; the native Test Runs destination shows QA Workbench, no-shell invocation, approval gate, and captured results.
- Widget and native contract tests confirm Settings renders Route Catalog with active route, `task_type` and `cost_budget` match dimensions, trigger summaries, fallback chains, model groups including the by-price `Budget safe fallback`, the local route planner, and the local `Budget Admission Preview`.
- Local route planner unit tests now cover unavailable fallback protection plus exact unhealthy boundary behavior for error rate >= 20% and P95 >= 30s.
- Widget tests confirm Settings preferences and model enablement choices persist after reopening HomeScreen through `LocalSettingsStore`, and that disabling DeepSeek updates the local route planner for the cost-budget route to select Claude Sonnet.
- Widget tests confirm Settings renders `Local Configuration Preview` from a cc-switch style local directory, including current provider pointers, local Skill count, MCP/model catalog presence, and the explicit preview-mode no-secret-import boundary.
- Widget tests confirm Settings renders read-only MCP manifest discovery with server count, transport/risk labels, and the explicit no-server-launch boundary.
- Widget tests confirm Settings persists the default reasoning effort, PromptComposer submits the effective reasoning effort, and Home shows a visible downgrade note when the saved default is unsupported by the selected local model.
- Widget tests confirm Backend Workbench renders the local Activity Timeline with plan, safe thinking summary, tool progress, approval required, and ledger event rows.
- Unit and widget tests confirm the Home right rail renders a unified local `Pending Approvals` surface from file write, shell/test, SQL, and legacy pending evidence, persists one-time local approve/reject decisions for eligible file-write and shell/test items without executing tools, serializes concurrent ledger writes, and keeps same-item decisions ordered by parsed timestamp.
- Widget tests confirm Backend and QA workbenches preview which local approval decision an executor would consume, including a right-rail decision refresh path, without triggering patch application or shell/test execution.
- Rust, native-client, and widget tests confirm file-write and shell/test executor dry-run contracts return structured would-execute/wait/stop results while keeping file mutation and shell execution disabled.
- Widget and store tests confirm imported local projects can reveal the visible local path, relink to a new local directory while preserving project id, and remove the catalog row without deleting files on disk.
- Store and widget tests confirm local MCP/Skill trust preferences default empty, persist trusted ids, recover from invalid JSON, derive stable ids from discovered local metadata, render Settings trust rows, and keep trusted state after reopening.
- Widget tests confirm the local project import dialog adds a project, selects it, displays its local path in the Projects workspace, keeps the imported project visible/selectable after reopening the Home shell with the same local catalog, and does not present an unsaved import as cataloged when local catalog persistence fails.
- Unit and widget tests confirm local memory store round-trip/idempotent promotion, Project Workspace explicit memory promotion, project-scoped rendering, local search filtering, content edit persistence, delete confirmation, and persisted visibility/removal after reopening the Home shell with the same store.
- Unit and widget tests confirm imported local projects are reloaded with `available`, `missing`, `moved`, or `unavailable` path status and that a reopened Home shell renders `missing` for a stale project path.
- Rust, native-client, and widget tests confirm trusted local stdio MCP servers produce a future-launch dry-run, untrusted MCP rows wait for local trust, remote HTTP/SSE transports remain policy-blocked, and Settings keeps the no-MCP-launch safety boundary visible.
- Unit and widget tests confirm local memory injection attribution preview includes only project-scoped active explicit normal memories, sorts pinned/newest first, caps references at three, explains excluded rows, and renders Project Workspace preview copy without sending prompts or mutating memory usage.
- Unit and widget tests confirm sanitized local MCP/Skill discovery plus local trust state produce Home right-rail tool approval request previews, including `Trust required`, `Approval preview`, local discovery source labels, and `Decision unavailable` for all MCP/Skill rows in P2.
- Unit and widget tests confirm Command Center renders a local `Prompt Context Preview`, assembles staged prompt/project/conversation/memory/model-reasoning/safety sections, updates after prompt submit, estimates visible character counts, and avoids sending prompts or duplicating hidden reasoning.
- Unit and widget tests confirm Command Center renders a local `Prompt Request Draft`, maps direct-model and role-workflow request fields from staged prompt context, updates from waiting to draft-ready after submit, and keeps the local-only no-send boundary visible.
- Unit and widget tests confirm Command Center renders a local `Provider Adapter Dry Run`, maps selected model protocol/provider metadata to a future adapter family, consumes safe cc-switch provider pointers, and keeps provider secrets/network calls blocked in P2.
- Unit and widget tests confirm Command Center renders a local `Provider Request Approval Gate`, shows model request network/cost/context approval evidence after prompt submit, and adds a right-rail `Model request` pending approval preview with `Decision unavailable`.
- Unit and widget tests confirm Command Center renders a local `Provider Request Export Package`, blocks export package preview until the approval gate is ready, shows an export-ready sanitized package summary after prompt submit, and excludes secret-bearing fields such as API keys, base URLs, headers, auth, and env.
- Unit and widget tests confirm Command Center renders a local `Provider Execution Policy Simulator`, waits for the export package, blocks when provider policy blocks, reflects local telemetry/indexing preferences, and keeps provider network, provider secrets, tool execution, and memory writes disabled in P2.
- Store and widget tests confirm Home right-rail `Model request` rows can record local approve/reject decisions into the approval ledger and reopen as local-only decisions without enabling provider execution.
- Unit and widget tests confirm Command Center renders a local `Provider Execution Audit Package`, waits for the export package and local model decision, refreshes to `Audit ready` after right-rail model approval, and keeps provider send, execution, audit-file write, tool execution, and memory write disabled in P2.
- Store and widget tests confirm `Audit ready` packages can be saved to the desktop-local audit ledger, refresh to `Saved locally`, persist one latest record per audit package, tolerate invalid JSON, and filter secret-bearing field keys.
- Unit and widget tests confirm the audit package panel renders a local `Provider Execution Runbook Preview`, waits for saved audit evidence, refreshes to `Runbook ready`, and keeps provider send, secret loading, SDK creation, chat persistence, memory writes, and tool execution disabled in P2.
