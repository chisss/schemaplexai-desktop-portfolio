import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_approval_mode.dart';

void main() {
  test('三种批准模式的范围文案与实际能力一致', () {
    final ask = localApprovalSummary(LocalApprovalMode.ask);
    final risk = localApprovalSummary(LocalApprovalMode.risk);
    final full = localApprovalSummary(
      LocalApprovalMode.full,
      commandIsolationAvailable: true,
    );
    final fullWithoutShell = localApprovalSummary(
      LocalApprovalMode.full,
      commandIsolationAvailable: false,
    );

    expect(ask, contains('每次读取、写入或执行命令前都需要你确认'));
    expect(risk, contains('仅列目录、查询元数据和搜索文件名会自动处理'));
    expect(risk, contains('运行命令仍需逐次确认'));
    expect(full, contains('本机命令一律逐次确认'));
    expect(fullWithoutShell, contains('本机命令一律逐次确认'));
    expect(LocalApprovalMode.full.allows('sys.bash'), isFalse);
    expect(LocalApprovalMode.full.allows('find'), isFalse);
    for (final text in [ask, risk, full, fullWithoutShell]) {
      expect(text, contains('企业风险审批与 Server 鉴权仍然生效'));
    }
  });
}
