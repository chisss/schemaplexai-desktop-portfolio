> **历史文档 · 2026-11-19 已取代**：本文记录旧独立本地原型，不再作为当前产品或验收要求。其中独立 Agent、离线等效 Web/Server、不调用 Server 等约束全部失效。当前定位是企业全员客户端，由 Server 统一执行 Agent；以 [当前设计](../DESIGN.md)为准。旧验收数字不代表新架构已完成。

# Milestones

## P0: Desktop Runtime Spike

- Flutter app shell with the home contract
- Rust native core with first-screen snapshot
- Flutter/Rust bridge generation through `flutter_rust_bridge`
- Native library bundle loading for macOS and Windows release builds
- Bridge-level project import prototype with directory validation and `ProjectSummary`
- Read-only project file access with path containment and UTF-8 limits
- Execution ledger event stream snapshot contract

## P1: Single-Machine MVP

- Project-scoped chat snapshot contract
- Solo agent execution trace snapshot contract
- Diff preview and approval snapshot contract
- Spec document snapshots (snapshot contract completed)
- Database schema read and Text2SQL draft (snapshot contract completed)
- Test command execution and result capture (snapshot contract completed)
- Test command approval decision audit (snapshot contract completed)
- Test command no-shell invocation plan (contract completed)
- Test command controlled local runner (minimal execution contract completed)
- Home prompt composer task intent interaction (UI contract completed)
- Home project selection feeds task intent context (UI contract completed)

## P2: Role Workflows and Model Runtime

- Local model runtime snapshot derived from the original Web/Server model center
- Settings model runtime UI with provider, route, fallback, health, latency, token, and reasoning metadata
- Product manager requirement-to-Spec workflow
- QA change-to-test workflow
- Backend task-to-patch workflow
- Data schema-to-safe-SQL workflow

## P3: Advanced Agent

- Team Agent state graph
- Tool policy templates
- Signed MCP trust policy
- Cost budget and execution limits

## P4: Team Collaboration

- Shared project metadata
- Shared knowledge package
- Team execution archive
- Policy synchronization

## P5: Enterprise Governance

- Organization policy
- Audit export
- Control tower
- Industry templates
- Independent collaboration backend
