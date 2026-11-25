# 员工工作空间

员工工作空间是 SchemaPlex Desktop 的业务入口，承载通用聊天、专属工作台、个人项目、最近会话、定时任务、企业工作流、企业数据、能力目录和审批通知。

## 职责

- 通过 Server 登录会话读取企业资源，并提交已获授权的操作。
- 在客户端保留导航、未提交聊天草稿、本机逐次批准与设备目录关联。
- 复用桌面 EnterpriseController 管理身份、设备连接、本机请求批准和既有产物视图。
- 将筛选、权限、状态版本和资源归属校验交给 Server。

企业控制台使用 `EnterpriseScreen` 作为入口。正式桌面启动时 `SchemaPlexDesktopApp` 自动启用员工工作空间。测试或显式传入控制器的调用可继续使用既有管理界面。

## 依赖

`EmployeeApi` 复用 `ServerApi` 认证会话、受控 JSON 请求、SSE、附件上传和导出下载。页面定义位于 `employee_workspace.dart`、`employee_chat.dart`、`employee_workbench.dart`、`employee_workflow.dart`、`employee_schedule.dart`、`employee_data.dart` 与 `employee_inbox.dart`。

当前页面与服务端接口边界见 [员工工作空间设计](DESIGN.md)。

## 项目和代码审阅

在左栏「项目」旁选择新建或导入。本机目录选择使用系统目录选择器。导入会用目录名预填项目名称，项目资料通过项目详情单独添加。编辑项目可以更换或清除本机目录。

项目详情和工作任务顶部提供 Git 和 Diff。Git 显示当前分支及文件状态。Diff 支持按文件检查暂存区、工作区及未跟踪文件的差异。按钮读取当前本机目录，刷新后显示最新改动。需要让 Agent 操作项目目录时，在任务输入区启用本机目录并完成设备授权与逐次工具确认。

## 验证

从侧栏齿轮或 macOS 应用菜单打开设置。使用 ⌘,（Windows 使用 Ctrl+,）也可进入。设置支持按分类和选项文字搜索，外观、文字大小、发送方式、推荐提示与 Git 工具栏开关保存在当前设备。返回工作空间后可继续编辑当前草稿。

在 `app/` 执行 `flutter analyze`、`flutter test` 和 `flutter build macos --debug`。Server 接口校验需同时编译 `schemaplexai-web` 及其依赖模块，并使用隔离 PostgreSQL 数据库。
