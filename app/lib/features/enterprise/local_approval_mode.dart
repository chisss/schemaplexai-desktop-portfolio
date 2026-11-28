enum LocalApprovalMode {
  ask('请求批准', '逐次检查本机文件和命令'),
  risk('帮我批准', '仅自动处理列目录、查询元数据和搜索文件名'),
  full('完全访问权限', '自动执行授权目录内的文件操作和受限命令');

  const LocalApprovalMode(this.label, this.description);

  final String label;
  final String description;

  bool allows(String toolCode) => switch (this) {
        LocalApprovalMode.ask => false,
        LocalApprovalMode.risk =>
          const {'sys.ls', 'sys.stat', 'sys.glob'}.contains(toolCode),
        LocalApprovalMode.full => const {
            'sys.read',
            'sys.ls',
            'sys.stat',
            'sys.mkdir',
            'sys.glob',
            'sys.grep',
            'sys.write',
            'sys.edit',
            'sys.bash',
          }.contains(toolCode),
      };
}

/// 三种批准模式对外使用同一份范围说明，避免设置页、输入区与确认页漂移。
String localApprovalSummary(
  LocalApprovalMode mode, {
  String? directory,
  bool commandIsolationAvailable = true,
}) {
  final location = directory == null ? '当前授权的本机目录' : '目录 $directory';
  final scope = switch (mode) {
    LocalApprovalMode.ask => '每次读取、写入或执行命令前都需要你确认。',
    LocalApprovalMode.risk =>
      '仅列目录、查询元数据和搜索文件名会自动处理；读取内容、写入文件、搜索内容及运行命令仍需逐次确认。',
    LocalApprovalMode.full when commandIsolationAvailable =>
      '授权目录内的读取、搜索和文件修改自动处理；命令仅在系统隔离可用时自动执行。可联网能力仍受系统沙箱与企业策略约束。',
    LocalApprovalMode.full => '授权目录内的读取、搜索和文件修改自动处理；本机命令仍需逐次确认。',
  };
  return '$scope\n作用范围：$location。授权仅对当前会话有效，可随时撤销；企业风险审批与 Server 鉴权仍然生效。';
}
