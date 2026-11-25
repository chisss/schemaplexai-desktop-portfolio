# SchemaPlex Desktop 应用

面向企业全员的 Flutter 工作客户端，依赖 SchemaPlex Server 提供 Agent、企业知识、模型、治理和任务记录。

## 当前入口

- 启动后连接企业 Server，以企业账号登录。
- 选择 Server 返回的已启用 Agent，提交或继续任务，查看执行进展和文本产出。
- 授权本机工作目录后，逐次查看并批准工具请求；执行结果经 Server 回到 Agent。
- 本机会话只保存在内存；退出后清空身份、目录授权和当前设备工作状态。

## 开发

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

默认 Server 地址为 `http://localhost:8080/api`，生产部署使用企业 HTTPS 地址。Desktop 不保存密码或模型供应商密钥。

## 代码边界

- `lib/features/enterprise`：真实 Server API、任务控制器、企业工作台与受控本地执行。
- `lib/app`：应用主题和企业入口。
- `lib/features/home` 与 `lib/native`：原独立桌面原型，保留兼容测试；生产入口不再进入这些模块，不回退示例数据。

媒体预览、任务跨设备恢复和企业 SSO 等扩展能力以根目录 `DESIGN.md` 和产品文档为准，不将当前文本工作台等同于全部能力交付。
