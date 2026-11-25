> **历史文档 · 2026-11-19 已取代**：本文记录旧独立本地原型，不再作为当前产品或验收要求。其中独立 Agent、离线等效 Web/Server、不调用 Server 等约束全部失效。当前定位是企业全员客户端，由 Server 统一执行 Agent；以 [当前设计](../DESIGN.md)为准。旧验收数字不代表新架构已完成。

# UI Redesign Notes

## Main Function Points

SchemaPlexAI Desktop home is a local AI engineering command center. The first screen should make five things clear without navigation:

- Current workspace/project context.
- AI task composer for Project, Spec, Database, and Test work.
- Recent projects and conversations for fast resumption.
- Pending approvals and risk state before local actions execute.
- Execution/policy status so users trust what the agent is allowed to do.

## gstack Design Baseline

The gstack AI mockup generator could not run because the local gstack OpenAI API key is not configured. As a fallback, a static design baseline was created and rendered through `gstack browse`.

- Mockup HTML: `../../.gstack-design/improve-desktop-ui/home-redesign.html`
- Mockup screenshot: `../../.gstack-design/improve-desktop-ui/home-redesign.png`

The selected direction is a quiet desktop operations layout:

- Left rail: product identity, workspace navigation, recent projects.
- Center: command center header, prompt composer, status metrics, conversations/actions.
- Right rail: execution trace and policy note.
- Palette: off-white surfaces, slate text, restrained primary blue, teal success, amber warning, red risk.

## Flutter Implementation Scope

The implemented Flutter UI keeps the existing data contracts and upgrades the presentation:

- `HomeScreen` now uses a responsive desktop layout with a three-column wide view and a stacked narrow view.
- The macOS Runner now opens the app at a 1440x900 desktop-first size, and the Flutter breakpoint keeps the three-column workspace visible on normal laptop widths.
- `PromptComposer` is now the central command surface with selected project context, mode signal, workflow chips, reasoning effort control, local safety copy, and submit action.
- `ProjectList`, `ConversationList`, and `ActionList` use richer summary rows with icons, overlines, badges, and risk color.
- `SummaryCard` is now a compact reusable interactive row instead of a default Material list tile.
- `SettingsScreen` is reachable from the workspace rail and compact navigation. It provides a local runtime profile, model route, Inline Execution toggle, bridge fallback toggle, approval threshold, file/shell/SQL safety gates, workspace indexing, telemetry toggle, and a settings status rail.
- Settings preferences now persist locally through a small JSON settings store, so model route, per-model local enablement, Inline Execution, bridge fallback, safety gates, indexing, and telemetry choices survive reopening the home shell.
- `HomeSnapshot` now carries P2 role workflow profiles, and `HomeScreen` renders Product Manager, Backend/Full-stack Engineer, QA Engineer, and Data Engineer cards in the Command Center with planned step chips, risk, artifact, and gate metadata. Selecting a card preconfigures the prompt composer mode and suggested task prompt while keeping the current three-column workbench.
- Selected role workbenches now render directly below the prompt composer and above the role card deck, so the native desktop first viewport prioritizes the active workbench instead of forcing users to scroll past all role cards first.
- Product Manager, QA Engineer, Backend/Full-stack Engineer, and Data Engineer cards now open role-specific local workbenches. The Backend Workbench converts AgentRuntime, DiffPreview, PendingToolApprovalService, and approval-center concepts into patch plan, diff preview, file write approval, and execution ledger panels. The Data Workbench converts Database/Text2SQL source capability into schema snapshot, SQL risk gate, Text2SQL draft, and referenced table panels.
- The left workspace rail is now functional navigation: Projects opens a local project overview, Specs opens the project-scoped Spec Workbench, Database opens the local schema/Text2SQL workbench, and Test Runs opens the QA Workbench with approval and no-shell invocation state. The compact navigation uses wrapping destination buttons so all destinations remain reachable in narrower windows.
- Command Center and Projects header Import actions now open a desktop `Import Local Project` dialog. The flow accepts a local path, calls the native project import bridge, persists the imported project in a desktop-local catalog, adds the result to the current project list, and selects it in the Projects workspace while preserving the current quiet operations layout.
- Reopened imported projects now resolve their local path status as `available`, `missing`, `moved`, or `unavailable`, so stale folders are visible in the existing project status surfaces instead of silently staying `imported`.
- Settings now exposes local model runtime groups, a Route Catalog, a Route Decision Preview powered by `LocalModelRoutePlanner`, model enablement controls, and a Budget Admission Preview in addition to the active route. This converts the original Web `SystemConfig` tabs for model routes/model groups and `ModelCardList` disable semantics, plus server-side `AIModelRouter` fallback ordering and token cost estimation fields, into a desktop-first runtime view with health, latency, error-rate, cost, reasoning, match dimension, route trigger, routing strategy, fallback order, local active/inactive preference, effective selected model, local execution chain, budget usage, projected request cost, and admission strategy signals. It includes a `cost_budget` route guard and a by-price `Budget safe fallback` group to mirror the Web/Server cost-aware routing concepts, while P2 local persistence stores user runtime preferences only and keeps real spend admission for a later local-budget slice.
- Settings now includes a `Local Configuration Preview` section that reads cc-switch style safe metadata, provider pointers, local Skill metadata, and MCP/model catalog presence without importing provider secrets.
- The local configuration preview now also reads local MCP manifests as metadata only. It shows MCP server count plus compact `name transport risk` labels, while explicitly stating that MCP servers are not launched in preview mode.
- Settings and Command Center now share a local reasoning effort contract. Settings persists the default Quick/Balanced/Deep choice, Home resolves it against the selected local model's `supportedReasoningEfforts`, and PromptComposer submits the effective effort while showing a visible downgrade note for unsupported combinations such as Deep on DeepSeek Coder.
- Backend Workbench now includes an `Activity Timeline` that converts local trace, diff approval, and ledger snapshots into plan, visible thinking summary, tool progress, approval required, and ledger rows. It explicitly labels the boundary as `Visible reasoning summary only` and does not expose hidden chain-of-thought or mutate approvals.
- Project Workspace now includes a `Local Memory` panel. It keeps memory promotion explicit with `Manual promotion only`, shows `Visible conversation summary` as the saved source boundary, persists project-scoped memories through a desktop-local JSON store, and reloads them after reopening the Home shell.
- The Settings overview and status rail now read the active desktop runtime mode from `NativeDesktopClient`, so Bridge/Rust bridge indicators distinguish Native bridge, Sample fallback, and Pending states instead of using hard-coded fallback labels.
- `SchemaPlexDesktopApp` theme now defines the desktop palette, compact density, input/button shape, and surface treatment.

## Verification

- `flutter test` passes 70 tests.
- `flutter analyze` reports no issues.
- `cargo test --manifest-path native/Cargo.toml` passes 94 tests.
- `script/build_and_run.sh --verify` builds and launches the native macOS debug app with the bundled Rust bridge framework, then verifies a visible on-screen app window through WindowServer metadata.
- Native macOS window inspection has previously confirmed the Command Center, role workflow cards, Projects, Specs, Database, Test Runs, Backend Workbench, Data Workbench, Settings Route Catalog, and model runtime views render with the left workspace rail and right status rail.
- Widget and native contract tests now also cover the cost-budget route, by-price model group, and budget admission preview data used by Settings.
- Widget tests now cover local Settings persistence, per-model enablement persistence, and the route decision preview/local route planner after reopening the home shell.
- Widget tests now cover the local configuration preview and its no-secret-import boundary.
- Widget tests now cover local MCP manifest preview with stdio/SSE transport risk labels and the no-server-launch boundary.
- Widget tests now cover default reasoning effort persistence, PromptComposer reasoning intent submission, and unsupported effort downgrade messaging in Home.
- Widget tests now cover Backend Workbench Activity Timeline rendering and the visible-summary-only boundary.
- Widget tests now cover the local project import dialog, imported project selection state, imported project persistence after reopening the Home shell, and the save-failure path that keeps unsaved imports out of the workspace catalog.
- Unit and widget tests now cover local memory JSON persistence, idempotent explicit promotion, Project Workspace memory rendering, and reopened visibility from the same store.
- Unit and widget tests now cover local project stale-path detection and reopened Home rendering of a missing imported project.

## Known Gaps

- Flutter web preview is not configured, so gstack cannot inspect the live Flutter app through a browser yet.
