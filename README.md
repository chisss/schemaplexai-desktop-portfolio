# SchemaPlexAI Desktop

> 2026 年 4 月完成的个人项目展示：面向本地研发工作流的 AI 桌面工作台。

SchemaPlexAI Desktop 聚焦个人开发者和小团队的本地优先体验：在桌面端集中处理项目、对话、Agent 执行、风险审批与执行记录。它可以独立运行，不依赖服务端提供运行时能力。

## 项目关系

- [服务端](https://github.com/chisss/schemaplexai-server-portfolio)：企业协作与治理能力的后端实现
- [运营端 Web](https://github.com/chisss/schemaplexai-web-portfolio)：浏览器中的平台控制台
- [产品官网](https://github.com/chisss/schemapplexai-official-web-portfolio)：产品介绍与界面展示

## 技术亮点

- Flutter 构建跨 macOS / Windows 的桌面交互界面。
- Rust 负责本地原生能力，并通过 `flutter_rust_bridge` 与 Dart 通信。
- 本地项目工作区保存项目上下文、会话、执行账本与待处理操作。
- Agent 执行过程可追踪；高风险操作在执行前进入用户审批。
- 内置 Spec、数据库结构和测试辅助入口，贴合研发日常操作。

## 使用场景

- 在本地项目中发起 AI 对话，并保留与项目绑定的上下文和历史记录。
- 查看 Agent 的计划、调用过程、输出和失败原因，形成可复盘的执行账本。
- 在执行文件修改、命令或其他敏感动作前进行人工确认。
- 以桌面端入口管理需求说明、数据结构和测试准备工作。

## 目录

```text
schemaplexai-desktop/
├── app/       # Flutter 桌面应用
├── native/    # Rust 原生核心
├── docs/      # 可公开的项目说明
└── scripts/   # 初始化、检查与桥接生成脚本
```

## 本地运行

需要安装 Flutter 与 Rust 工具链：

```bash
cd schemaplexai-desktop
./scripts/bootstrap.sh
./scripts/generate_bridge.sh
./scripts/check.sh
```

## 权利声明

本仓库不授予任何开源许可证。版权所有，保留所有权利（All Rights Reserved）。
