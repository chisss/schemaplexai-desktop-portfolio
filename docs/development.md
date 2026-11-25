# SchemaPlex Desktop 开发指南

> 2026-11-19 · 当前企业客户端架构；旧独立本地运行时指南已取代。

## 环境

- Flutter/Dart，启用 macOS 与 Windows Desktop。
- 可访问的企业 SchemaPlex Server 和有权限的测试用户。
- macOS 构建需要完整 Xcode；Windows 构建需要对应 Visual Studio 工具链。
- 旧 Rust/FRB 模块的构建与回归需要 Cargo 和匹配的 bridge 工具。

## 日常开发

```bash
cd schemaplexai-desktop/app
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

生产入口连接真实 Server，使用企业登录与授权 Agent。Server 认证、地址或 API 错误必须向用户呈现，不能静默切换到本地示例执行。

Desktop 不直接调用模型厂商，不配置模型密钥，不复制服务端知识、预算与 Agent 编排。业务能力扩展应先确认 Server 现有 API，再增加桌面交互。

## 本地执行开发

- 仅在测试临时目录或明确授权的工作目录中验证文件操作。
- 验证相对路径、真实路径边界、符号链接、文件大小和敏感文件限制。
- 修改文件前验证期望原文；测试外部变更导致的冲突。
- `sys.bash` 经明确批准后使用本机 shell，验证完整命令展示、拒绝、超时、输出截断与退出码；cwd 限制不是 OS 沙箱。
- 每次副作用操作都要经过当前调用的批准，不能复用其他请求的批准结果。
- 测试重复调用、断线回传失败和重启后的行为，避免自动重放副作用。
- 不把真实密码、token、完整主目录或无关文件写入日志、fixture 和工具结果；测试凭据必须是无效样例。

## 构建与回归

```bash
cd schemaplexai-desktop/app
flutter build macos --debug
```

根目录 `scripts/check.sh` 可运行 Flutter 与 Rust 检查，但工具缺失时旧脚本会跳过相应检查，跳过不能记作通过。Rust API 未改变时，无需为新 Server 客户端重复生成旧 FRB 绑定。

```bash
cd schemaplexai-desktop/native
cargo fmt --check
cargo test
```

新企业入口默认不打包旧 native framework；需要兼容构建时显式开启：

```bash
SCHEMAPLEX_LEGACY_NATIVE=1 flutter build macos --debug
```

旧原生模块可独立运行 `scripts/build_native.sh`；修改其 API 时再运行 `scripts/generate_bridge.sh`。macOS Runner build phase 仅在上述兼容开关开启时打包 framework。

macOS 当前采用企业 Developer ID 直发方案，Debug/Release 都是 `app-sandbox=false` 并开启出站网络。这是本地开发工具访问文件与子进程的明确发布选择，保护机制为逐次用户批准和 Server 治理；签名/公证尚需发布验收，Mac App Store 沙箱及 security-scoped bookmarks 未实现。

## 当前接口与测试

客户端 API 在 `app/lib/features/enterprise/server_api.dart`；本机 HTTP 契约测试在 `app/test/enterprise/server_api_test.dart`，使用随机端口测试鉴权、分页、执行与设备协议、401、重定向和提交失败不重发。

```bash
cd schemaplexai-desktop/app
flutter test test/enterprise/server_api_test.dart
```

Agent 执行 context 为 `desktopDeviceId/desktopWorkspaceId`。设备注册/领取/执行前核验/回传/注销分别使用 `POST /desktop/devices`、`GET /desktop/devices/{id}/calls`、`GET /desktop/devices/{id}/calls/{callId}`、`POST /desktop/devices/{id}/calls/{callId}/result` 和 `DELETE /desktop/devices/{id}`（相对 `/api`）。401、退出或停止任务撤销旧调用。Server broker 为单机内存，工具调用 120 秒超时。领取返回 403 时，客户端重新登记设备并保留目录授权和任务草稿，旧设备上的执行需重新提交。已执行的本机操作不会重放。

按 Agent 加载最近 100 条服务端历史，重新登录后恢复 conversationId 继续对话；分页历史、本机执行与会话访问已增加 owner 隔离。逐员工/部门 Agent 分配授权仍需补齐，完整历史检索与需求计划面板尚未提供。

文件与参数上限 1 MiB；读取输出回传截断至 24,000 字符，shell stdout/stderr 各 8,000，错误摘要最多 4,000。搜索目前只处理一层、最多 500 条目；敏感文件专项策略和 OS 进程隔离尚未提供。命令需先通过 Server `SandboxGuard` 白名单，管理员应配置 `git/mvn/npm` 等允许程序，桌面批准不能放宽白名单。

产物实现位于 `app/lib/features/enterprise/artifact_client.dart` 与 `artifact_view.dart`：只接受当前 Server 的产物链接，不跟随跳转和访问外网；输出链接自动卡片，支持手工打开、元数据/文本及 `Image.memory` 图片预览。PDF/视频显示格式并支持受控下载，尚无内嵌 PDF/视频播放器。下载最多 32 MiB，保存到有效会话下用户确认的授权目录，不覆盖已有文件。

旧 `local_provider_response_capture_preview_test.dart` 引用不存在的模块，已以 `.dart.disabled` 移到 `docs/archive/`，当前测试不再加载；保留历史文件不代表已交付该 preview 模块。所有 sys 工具工作目录字段采用 `workdir`，客户端兼容旧 `workingDirectory`。

## 验收与限制

员工会话的执行详情显示当前企业策略审批及工具参数。Team 成员的决定提交到父执行，随后在本机操作弹窗里查看并逐次确认绑定设备收到的请求。

以真实身份、真实 Agent、真实执行结果和受控本地工具为验收依据。旧 P2 的预览卡片、seed 数据与历史测试数字不代表新客户端能力已经接入。

设备离线、Server 重启、超时和回传失败必须留有明确状态。Windows、签名、公证和企业分发需目标环境独立验收。当前设计决策见 [DESIGN.md](../DESIGN.md)。
