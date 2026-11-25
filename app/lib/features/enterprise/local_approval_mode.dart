enum LocalApprovalMode {
  ask('请求批准', '逐次检查本机文件和命令'),
  risk('帮我批准', '自动列目录、搜索文件名和查询元数据'),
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
