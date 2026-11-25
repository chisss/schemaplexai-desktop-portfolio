# SchemaPlex Desktop

SchemaPlex Desktop 是面向企业所有员工的 Agent 工作客户端。用户连接企业 SchemaPlex Server，使用已配置且有权限的 Agent 完成工作、跟踪任务，并在授权后操作本机文件与开发工具。

本仓库是 SchemaPlex Desktop 的公开作品快照。

## 三端分工

| 产品 | 主要职责 |
| --- | --- |
| Server | Agent 执行核心、模型调用、企业知识、权限、预算与审计 |
| Web | 企业管理员和业务负责人维护能力平面与治理配置 |
| Desktop | 员工任务、对话、进展、产物和受控设备操作 |

- [服务端](https://github.com/chisss/schemaplexai-server-portfolio)
- [管理端 Web](https://github.com/chisss/schemaplexai-web-portfolio)
- [产品官网](https://github.com/chisss/schemapplexai-official-web-portfolio)

Agent 运行在 Server。本地仓库、测试环境和 Git 身份可以保留在员工设备，通过 Server 发起的工具请求完成本地工作。文件内容与工具输出可能回传 Server，须遵循企业数据策略。

## 技术结构

```text
app/       Flutter 界面、Server 客户端、受控本地执行
native/    保留兼容的 Rust/FRB 模块
scripts/   初始化、检查和构建脚本
docs/      开发指南与历史记录
```

当前员工入口使用真实企业登录、active Agent 列表、任务提交、执行状态/输出/日志、审批和停止任务；按 Agent 加载最近 100 条历史，重新登录后恢复 conversationId 继续对话；设备工具通过 Server 注册、轮询、执行前核验与结果回传。旧本地预览模块和 Rust 接口保留兼容；独立模型、企业预算和 Agent 运行时方案已被取代。

## 员工工作台

- **开始工作**：选择企业 Agent、填写任务目标，可选本机目录。
- **我的任务**：搜索已加载任务、按状态筛选、重载当前 Agent 最近 100 条历史，查看输出与日志并继续对话。
- **本地操作**：预览与逐次确认，核对操作结果和回传状态；记录只保留当前会话最近 100 项。
- **工作产物**：汇集已加载任务的文本与同 Server 产物，预览、返回任务或保存。
- **个人与设备**：查看企业连接、管理目录授权和退出登录；空闲时可撤销目录授权。

员工工作区支持系统深浅色、可拖动的侧栏、窄屏抽屉导航和 Cmd/Ctrl+Enter 发送。实际入口见 [员工工作空间](app/lib/features/employee/README.md)。

聊天中的执行过程会实时显示当前步骤。点击「正在处理」或「执行过程」查看完整步骤列表，再点击某一步查看说明、工具、路径、耗时与退出码等可用详情。重新打开会话可回看服务端已保存的活动。

- 从左栏「项目」旁的加号新建项目或导入现有本机目录。项目详情可查看、更换或移除本机绑定。
- 从任务或项目顶部打开 **Git** 查看分支及文件状态，打开 **Diff** 逐个审阅文件差异。审阅使用当前项目目录。普通任务可以查看已授权的工作目录，也可临时选择目录。

## 开发与验证

需要 Flutter/Dart、Git；运行旧 Rust 模块测试或打包该模块时还需要 Rust 工具链。

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build macos --debug
```

Server 地址、企业身份与授权 Agent 由运行时连接提供。启动应用时可通过 `SCHEMAPLEX_SERVER_URL` 预填地址，例如本机 Docker 将 Server 发布到 8088 时可设置为 `http://127.0.0.1:8088/api`。Desktop 不要求配置模型厂商 API Key，也不应在连接失败后自动显示示例任务。

macOS 构建需要完整 Xcode，当前采用企业 Developer ID 直接分发方向，应用本身设置 `app-sandbox=false`。本机工具的 macOS Shell 子进程使用系统沙箱。签名、公证及 Windows 平台行为需目标环境验收，Mac App Store 沙箱和书签方案尚未交付。

新入口默认不打包 legacy native framework，可通过 `SCHEMAPLEX_LEGACY_NATIVE=1` 显式兼容构建。旧缺失模块引用测试已归档到 `docs/archive/*.dart.disabled`，当前生产入口与测试不再引用。

## 设计与范围

- [当前设计与边界](DESIGN.md)
- [开发指南](docs/development.md)
- [工作台重构验收与截图](docs/workspace-redesign-acceptance.md)

本机工具支持 `sys.read/ls/stat/mkdir/glob/grep/write/edit/bash`。选定本机目录后，可在聊天中选择「请求批准」「帮我批准」或「完全访问权限」。「帮我批准」自动处理只读元数据操作。「完全访问权限」自动处理目录内文件工具和支持隔离运行的命令。macOS 的手动与自动 Shell 共用工作区沙箱。其他平台须逐次批准 Shell，再以本机用户权限执行。Server 的命令白名单与企业风控均适用。所有 sys 工具支持 `workdir`，兼容 `workingDirectory`。

在 macOS Shell 运行 Java 或 Maven 时，可在启动桌面应用前设置 `SCHEMAPLEX_LOCAL_JAVA_HOME` 和 `SCHEMAPLEX_LOCAL_MAVEN_HOME`，将对应的工具链目录以只读方式提供给手动和自动批准的命令。

当前 Server 权限主要为租户隔离与 `agent:execute` 功能码，逐员工/部门 Agent 授权仍需补齐；不能将 active 列表等同完整授权。设备 broker 为单机内存实现，120 秒超时，重启丢失 pending。Desktop 登录态、当前列表与去重在内存，退出清除，历史从 Server 重新加载；401/停止撤销旧调用，不提供离线 Agent。分页历史、本机执行及会话访问已增加 owner 隔离。

产物支持当前 Server 链接自动卡片或手工打开、元数据/文本、图片预览；PDF/视频显示格式并可下载保存到授权目录（32 MiB，不覆盖），没有原生 PDF/视频内嵌播放器，也不访问外网产物地址。

搜索当前限定目录一层与最多 500 个条目。读取输出截断至 24,000 字符，Shell stdout/stderr 各限 8,000 字符，错误摘要最多 4,000 字符。敏感文件专项策略、可靠进程树隔离、跨页历史检索、需求计划面板和设备断点恢复仍需接入。

## 权利声明

本仓库不授予任何开源许可证。版权所有，保留所有权利（All Rights Reserved）。
