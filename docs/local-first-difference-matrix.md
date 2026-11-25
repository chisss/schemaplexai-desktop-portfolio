> **历史文档 · 2026-11-19 已取代**：本文记录旧独立本地原型，不再作为当前产品或验收要求。其中独立 Agent、离线等效 Web/Server、不调用 Server 等约束全部失效。当前定位是企业全员客户端，由 Server 统一执行 Agent；以 [当前设计](../DESIGN.md)为准。旧验收数字不代表新架构已完成。

# Desktop Local-First Difference Matrix

Date: 2026-05-30

## Purpose

This document defines how SchemaPlexAI Desktop should differ from the original Web and cloud/server product while preserving the same core capability model. It is the design checkpoint before coding any P2+ module that touches local projects, memory, model configuration, MCP/Skill configuration, thinking trace display, reasoning strength, or permission approval.

Desktop is not a Web shell. It must run as a local-first macOS/Windows tool, use the user's local files and local configuration as first-class inputs, and avoid calling the original `schemaplexai-server`.

## Source Evidence

| Capability | Original Web/Server evidence | Current desktop evidence |
| --- | --- | --- |
| Project import | `schemaplexai-web/src/pages/integration/project/ProjectImport.tsx`, `schemaplexai-web/src/api/workspace.ts`, `schemaplexai-server/.../Workspace.java` | `LocalProjectCatalogStore`, `NativeDesktopClient.importProject`, `Projects` workspace |
| Memory/context | `UserMemoryPreferences.tsx`, `ContextController`, `AgentMemory`, `AgentMemoryConsolidationTask`, `MilvusVectorService` | P2-F/P2-M have `LocalMemoryStore` JSON persistence, explicit Project Workspace memory promotion, local search, edit, and delete |
| Model config | `SystemConfig.tsx`, `ModelCardList.tsx`, `RouteRuleList.tsx`, `ModelGroupTab.tsx`, server `AIModelRouter` | Settings model runtime, local settings JSON, local enablement, route planner, budget preview |
| MCP/Skill | `McpServerList.tsx`, `SkillList.tsx`, `AgentToolBinding`, `McpServerService`, `CustomToolRegistry` | P2-D has read-only local MCP/Skill config discovery with risk labels and no server launch |
| Thinking process | `useAgentChat.ts` handles `THINKING`, `PLAN_STEP`, `TOOL_START`, `TOOL_END`, and `APPROVAL_REQUIRED` events | Backend Workbench now derives a local Activity Timeline from trace, diff approval, and ledger snapshots; live local execution streaming is not implemented yet |
| Reasoning strength | `useAgentChat.ts` sends `reasoningStrength`; model profiles expose reasoning capability | Settings persists default reasoning effort, Home resolves unsupported choices against the selected local model, and `PromptComposer` submits the effective effort in `HomeTaskIntent` |
| Permission approval | `ApprovalCenter.tsx`, `ApprovalCenterServiceImpl`, security incidents, workflow review | Local diff approval, test command approval, SQL risk gate, Settings approval gates, execution ledger snapshots, unified `Pending Approvals` rail, and local decision ledger |

## Local-First Product Differences

| Module | Web/cloud assumption | Desktop local-first design | P2/P3 decision |
| --- | --- | --- | --- |
| Project import | Browser submits Git/local/manual metadata to server workspace APIs. The `localPath` is a server-side absolute path, and browser directory picking cannot reveal a real server path. | User imports a local folder from the desktop file system. The app stores authorized local paths in `projects.json`, validates stale/missing paths on startup, exposes selected-project path feedback, relinks moved directories by updating catalog metadata, and removes catalog rows without deleting disk files. Git clone/credential import remains separate from local folder import. | P2-A implemented local path import, catalog persistence, and stale-path status (`available`, `missing`, `moved`, `unavailable`). P2-K implemented reveal/relink/remove catalog actions. P3: Finder/Explorer reveal, Git clone, credentials, and project fingerprint checks. |
| Memory | User/Agent memories live in tenant database tables and can be consolidated by server tasks; vector search uses server-side Milvus. | Memory is local, inspectable, and project-scoped by default. The first store is JSON-backed, saves only explicit user promotion from visible conversation summaries, and lets the user search, edit, and delete local project memories. FTS/vector indexing and prompt injection come later after attribution and approval boundaries are designed. | P2-F implemented explicit project-scoped memory promotion. P2-M implemented local search/edit/delete. P3: SQLite or FTS/vector index, retrieval attribution, and opt-in prompt injection. |
| Model configuration | System model center is an admin plane backed by server model/group/route tables. | Desktop must merge three sources: built-in defaults, imported local config files, and user overrides. Candidate local sources include `~/.cc-switch`, known OpenAI-compatible client config files, and environment variables, but import must be read-only preview before saving secrets to Keychain/Credential Manager. | P2 has local runtime preview, preferences, route planning, and cc-switch safe metadata discovery. P3: editable model catalog, SQLite provider row parsing, and secret import. |
| MCP config | MCP servers are registered in Web integration pages and stored centrally. | Desktop discovers local MCP configs from known files, shows transport/command/tool count and risk, and requires explicit trust before enabling each server. Stdio MCP runs as a child process with per-tool permission declarations; HTTP MCP is treated as network access and should show endpoint risk. | P2-D implemented read-only discovery from cc-switch-style manifests; P2-L implemented local trust persistence. P3: MCP launch, HTTP probe, health check, live tool discovery, and secret import. |
| Skill config | Skill registry is a server-managed integration module with permissions. | Desktop reads local skill directories from configured roots and project-local `.codex/skills` style locations, then shows name, description, source path, version, and required permissions. Running a skill is just prompt/tool policy, not arbitrary code unless a tool grants it. | P2-D keeps Skill preview read-only and pairs it with MCP risk metadata; P2-L implemented local trust persistence. P3: editable user skill registry and signing/import flow. |
| Thinking process display | Web receives SSE events and appends thinking, plan, tool progress, and approval cards into chat. | Desktop displays a local execution timeline with plan steps, visible reasoning summaries, tool progress, approvals, and ledger events. It does not expose private chain-of-thought; it shows concise local summaries and tool-visible events. | P2-E implemented a snapshot-derived Backend Workbench Activity Timeline. P3 can replace derivation with live local execution events. |
| Reasoning strength | Chat DTO passes `reasoningStrength` to direct model and agent execution. | Desktop exposes a compact reasoning effort control near the prompt composer and a Settings default. It filters choices by selected local model support and route plan. Unsupported effort downgrades to the nearest supported value with a visible note. | P2-C implemented: persisted default, PromptComposer effective effort, and local model capability downgrade. Later execution engines should map the intent to provider-specific request options. |
| Permission approval | Web Approval Center aggregates workflow reviews, quality issues, and security incidents for teams. | Desktop approval is local and action-scoped: file writes, shell commands, SQL writes, MCP calls, network calls, model config imports, and memory promotion. P2 shows pending local evidence in one rail, records one-time local decisions for eligible file-write and shell/test items, previews which decision an executor would consume, and exposes dry-run contracts before real execution is enabled. | P2 implemented file/test/SQL gates, static ledger, unified local pending approvals rail, local decision persistence, executor-side consumption preview, and approval-aware dry-run contracts. P3: real executor consumption, reusable approvals, richer audit export, and team/shared policy sync. |

## Design Rules Before Coding

1. Every module must state the Web/cloud assumption it is replacing.
2. Local filesystem access must be explicit, path-scoped, and visible in the UI.
3. Secrets must never be copied from local config into app storage without user confirmation.
4. Any MCP, Skill, Shell, SQL, file write, memory promotion, or model config import requires a risk label before execution.
5. Thinking display must use summaries and execution events, not hidden model chain-of-thought.
6. Reasoning effort must be constrained by the selected local route/model capability.
7. P2 surfaces may be read-only previews when the execution engine is not ready; the UI must say what is preview versus what is active.

## Next Development Slices

| Priority | Slice | User value | Suggested tests |
| --- | --- | --- | --- |
| P2-A | Local project stale-path state | Implemented: imported local projects show `available`, `missing`, `moved`, or `unavailable` instead of silently failing later. | Implemented with Dart store status tests and Home reopen widget test. |
| P2-B | Local config discovery preview | Settings can read cc-switch-style safe metadata, provider pointers, Skill metadata, and MCP/model catalog presence without saving secrets. | Implemented with parser and Settings widget tests. |
| P2-C | Reasoning effort preference | Users can set default thinking strength and see unsupported effort fallback. | Implemented with Settings persistence, PromptComposer widget, Home downgrade, and route planner compatibility tests. |
| P2-D | Local MCP/Skill discovery | Users see what local tools/skills are available before enabling them. | Implemented with MCP manifest parser, Skill metadata preview, transport/risk labels, and Settings discovery UI test. |
| P2-E | Thinking and approval activity rail | Implemented: Backend Workbench shows plan, thinking summary, tool progress, pending approval, and ledger events in one local Activity Timeline. | Implemented with pure Dart timeline ordering test and Backend Workbench widget test. |
| P2-F | Local memory store and promotion | Users can save visible conversation summaries into project-scoped local memory without calling the server. | Implemented with store round-trip/idempotency test and Project Workspace promotion/reopen widget test. |
| P2-G | Unified local pending approvals rail | Implemented: Home right rail normalizes file write, shell/test, SQL, future policy, and legacy pending evidence into one local approval surface. | Implemented with pure Dart local approval builder tests and Home right-rail widget tests that confirm File write, Shell/Test, SQL write, preview boundaries, decision buttons, and unavailable decisions for ineligible items. |
| P2-H | Local approval decision persistence | Implemented: eligible file-write and shell/test approvals can record one-time local approve/reject decisions in a desktop JSON ledger without executing tools. | Implemented with local approval ledger round-trip/upsert tests and Home right-rail persistence/reopen widget tests. |
| P2-I | Approval decision consumption preview | Implemented: Backend and QA workbenches read the local ledger and show what file-write or shell/test executors would consume, while execution remains disabled. | Implemented with widget tests for Backend approval consumption preview, QA rejection consumption preview, and active Backend refresh after a right-rail approval decision. |
| P2-J | Approval-aware executor dry-run contracts | Implemented: Native file-write and shell/test dry-run APIs consume local approval metadata and return structured would-execute/wait/stop results without mutating files or running commands. | Implemented with Rust dry-run/API tests, NativeDesktopClient bridge tests, and Backend/QA workbench widget tests. |
| P2-K | Local project management actions | Implemented: imported projects can reveal their visible local path, relink to a new validated local directory while preserving project id, and remove the catalog row without deleting files. | Implemented with catalog store remove/relink tests and Home Project Workspace widget tests for reveal, relink, and remove. |
| P2-L | Local MCP/Skill trust enablement | Implemented: discovered MCP servers and Skills can be marked `Trusted locally` in Settings, persisted to a local trust ledger, without launching tools or importing secrets. | Implemented with local trust store tests and Settings widget persistence test. |
| P2-M | Local memory management | Implemented: users can search, edit, and delete project-scoped local memories without server calls or prompt injection. | Implemented with Store update/delete/search tests and Home Project Workspace widget tests for search, edit persistence, and delete confirmation/persistence. |
| P3 | Local memory injection and retrieval | Users can choose when saved local memories are injected into model context with attribution. | Retrieval source attribution test; prompt injection boundary test; approval/disable test. |

## Immediate Recommendation

The next coding slice should move from local memory management to **trusted MCP process launch preview** or **memory injection attribution design**, while keeping prompt injection and tool execution gated behind explicit local approvals.
