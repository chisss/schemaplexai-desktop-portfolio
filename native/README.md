# Rust Native Core

This directory will hold the local runtime for:

- project workspace operations
- agent loop orchestration
- approvals and policy gates
- context indexing and retrieval
- database helpers
- MCP tool execution

The goal is to keep high-risk and system-facing work in Rust, with Flutter/Dart
serving as the UI and application layer.

Current modules:

- `commands`: callable command boundary
- `model`: home, project, conversation, and ledger models
- `policy`: tool categories and risk defaults
- `error`: typed native errors
