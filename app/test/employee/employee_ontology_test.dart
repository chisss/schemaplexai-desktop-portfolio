import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/employee_data.dart';
import 'package:schemaplexai_desktop/features/employee/employee_ontology.dart';
import 'package:schemaplexai_desktop/features/employee/employee_ontology_binding.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

void main() {
  testWidgets('新建业务范围后筛选并将新模型关联到该范围', (tester) async {
    final stub = await _openCatalog(tester);
    await _tap(tester, '新建业务范围');
    await tester.enterText(_field('系统名称'), '客服系统');
    await tester.enterText(_field('业务域'), '售后运营');
    await _tap(tester, '创建业务范围');
    expect(stub.scopeRequest, {'systemName': '客服系统', 'domainName': '售后运营'});
    expect(stub.modelFilter, 'scope-1');
    await _tap(tester, '新建模型');
    await tester.enterText(_field('模型名称'), '响应时限');
    await _tap(tester, '创建模型');
    expect(stub.modelRequest, {
      'name': '响应时限',
      'scopeId': 'scope-1',
      'domain': '售后运营',
    });
    expect(find.text('响应时限'), findsOneWidget);
  });

  testWidgets('专家绑定可固定发布版本并携带修订号保存', (tester) async {
    final stub = _OntologyApi()
      ..version = {'id': 'version-1', 'versionNo': 2}
      ..activated = true
      ..legacyPublishedVersion = true;
    await tester.pumpWidget(MaterialApp(
      home: EmployeeOntologyBindingPage(
        api: EmployeeApi(stub),
        expert: const {'id': 'expert-1', 'name': '售后专家'},
      ),
    ));
    await tester.pumpAndSettle();
    await _tap(tester, '添加业务本体');
    await tester
        .tap(find.widgetWithText(DropdownButtonFormField<String>, '跟随当前发布版'));
    await tester.pumpAndSettle();
    expect(find.text('固定 v1'), findsNothing);
    await _tap(tester, '固定 v2');
    await _tap(tester, '确认绑定');
    expect(stub.bindingRequest, isNull);
    await _tap(tester, '保存绑定');
    expect(stub.bindingRequest, {
      'expectedRevision': 0,
      'bindings': [
        {'modelId': 'model-1', 'versionId': 'version-1'},
      ],
    });
    expect(find.text('本体绑定已保存。'), findsOneWidget);
  });

  testWidgets('空白草稿可保存、重新打开、检查、导出预览并确认发布', (tester) async {
    final stub = await _openModel(tester);
    await _tap(tester, '新建草稿');
    await _tap(tester, '创建草稿');
    expect(stub.version['sourceSnapshotId'], isNull);
    expect(stub.versionRequest, {'structured': true});

    await _tap(tester, '新增概念');
    await tester.enterText(_field('业务名称'), '服务工单');
    await tester.enterText(_field('技术名称'), 'SupportTicket');
    await _tap(tester, '确认编辑');
    await _tap(tester, '保存草稿');
    expect(stub.revision, 2);
    expect(stub.saved['classes'], [
      containsPair('label', '服务工单'),
    ]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, '版本 v1');
    expect(find.text('服务工单（SupportTicket）'), findsOneWidget);
    await _tap(tester, '运行检查');
    expect(find.text('检查通过，可以发布。'), findsOneWidget);
    await _tap(tester, '查看配置产物');
    expect(find.text('本体 Turtle'), findsOneWidget);
    expect(find.text('SHACL Shapes Turtle'), findsOneWidget);
    await _tap(tester, '发布版本');
    expect(stub.activated, isFalse);
    await _tap(tester, '确认发布');
    expect(stub.activated, isTrue);
    expect(find.text('只读'), findsOneWidget);
    expect(find.text('版本已发布并激活。'), findsOneWidget);
    expect(find.text('Agent 上下文可用'), findsOneWidget);
    expect(find.text('数据查询待配置'), findsOneWidget);
  });

  testWidgets('从连接固定快照，审阅 Agent 建议后显式保存', (tester) async {
    final stub = await _openModel(tester);
    await _tap(tester, '新建草稿');
    await _tap(tester, '从数据连接开始');
    await _tap(tester, '数据连接');
    await _tap(tester, '售后数据库');
    await _tap(tester, '扫描结构');
    expect(stub.scanRequest, {'catalog': 'support', 'schema': 'public'});
    await _tap(tester, 'public.ticket');
    expect(find.text('主键：id'), findsOneWidget);
    expect(find.text('外键：customer_id → public.customer（id）'), findsOneWidget);
    await _tap(tester, '创建草稿');
    expect(stub.version['sourceSnapshotId'], 'snapshot-1');

    await _tap(tester, '数据来源');
    final checkbox = find.byType(Checkbox);
    expect(checkbox, findsOneWidget);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await _tap(tester, 'Agent 建议');
    await tester.enterText(_field('业务目标'), '建模工单及编号');
    await _tap(tester, '生成配置候选');
    expect(stub.suggestionRequest, {
      'expectedRevision': 1,
      'goal': '建模工单及编号',
      'selectedObjects': ['public.ticket'],
    });
    expect(find.text('新增概念 工单（Ticket）'), findsOneWidget);
    expect(find.text('• 工单编号作为技术标识'), findsOneWidget);
    expect(stub.revision, 1);

    await _tap(tester, '审阅并采用');
    await _tap(tester, '填入编辑器');
    expect(find.text('工单（Ticket）'), findsOneWidget);
    expect(stub.revision, 1);
    await _tap(tester, '保存草稿');
    expect(stub.revision, 2);
    expect(
        stub.saved['classes'], [containsPair('sourceObject', 'public.ticket')]);
  });

  testWidgets('修订冲突保留手动编辑并要求确认后重载', (tester) async {
    final stub = await _openModel(tester);
    await _tap(tester, '新建草稿');
    await _tap(tester, '创建草稿');
    await _tap(tester, '新增概念');
    await tester.enterText(_field('业务名称'), '客户');
    await tester.enterText(_field('技术名称'), 'Customer');
    await _tap(tester, '确认编辑');

    stub.revision++;
    await _tap(tester, '保存草稿');
    expect(find.text('语义对象已被其他操作更新，请刷新后重试'), findsOneWidget);
    expect(find.text('客户（Customer）'), findsOneWidget);
    expect(find.text('未保存的编辑'), findsOneWidget);
    await _tap(tester, '重新载入草稿', tooltip: true);
    await _tap(tester, '取消');
    expect(find.text('客户（Customer）'), findsOneWidget);
    await _tap(tester, '重新载入草稿', tooltip: true);
    await _tap(tester, '重新载入');
    expect(find.text('客户（Customer）'), findsNothing);
    expect(find.text('修订 2'), findsOneWidget);
  });

  testWidgets('保存重载查询口径，按用途发布，员工从获授权数据集查看结果', (tester) async {
    final stub = _OntologyApi()
      ..version = _sourcedVersion
      ..saved = _mappedTicket;
    await _openCatalog(tester, api: stub);
    await _tap(tester, '售后服务');
    await _tap(tester, '版本 v1');
    await _tap(tester, '查询口径');
    await _tap(tester, '配置口径');
    await _select(tester, '查询主体', '工单 · public.ticket');
    await _tap(tester, '添加指标');
    await _select(tester, '映射属性', '工单编号 · id · 整数');
    await _select(tester, '聚合方式', '计数');
    await _tap(tester, '确认口径项');
    await _tap(tester, '添加维度');
    await _select(tester, '映射属性', '工单状态 · status · 文本');
    await _tap(tester, '确认口径项');
    await _tap(tester, '添加预定义筛选');
    await _select(tester, '映射属性', '工单状态 · status · 文本');
    await _tap(tester, '添加筛选值');
    await tester.enterText(_field('显示名称'), '已关闭');
    await tester.enterText(_field('精确匹配值'), 'closed');
    await _tap(tester, '确认筛选值');
    await _tap(tester, '确认口径项');
    await _tap(tester, '添加时间');
    await _select(tester, '映射属性', '创建时间 · created_at · 日期时间');
    await _tap(tester, '日');
    await _tap(tester, '月');
    await _tap(tester, '确认口径项');
    await tester.ensureVisible(_field('IANA 时区'));
    await tester.enterText(_field('IANA 时区'), 'Asia/Shanghai');
    await _tap(tester, '应用口径');
    expect(stub.saved['queryProfile'], isNull);
    await _tap(tester, '保存草稿');
    expect(stub.saved['queryProfile'], _ticketQueryProfile);

    await _tap(tester, '重新载入草稿', tooltip: true);
    expect(find.text('指标 · 工单编号'), findsOneWidget);
    expect(find.text('预定义筛选 · 工单状态'), findsOneWidget);
    expect(find.text('public.ticket · Asia/Shanghai'), findsOneWidget);
    await _tap(tester, '运行检查');
    expect(stub.validateRequest, {'expectedRevision': 2, 'purpose': 'CONTEXT'});
    await _tap(tester, 'Agent 上下文');
    await _tap(tester, '可查询版本');
    final publish = find.widgetWithText(FilledButton, '发布版本');
    expect(tester.widget<FilledButton>(publish).onPressed, isNull);
    await _tap(tester, '运行检查');
    expect(stub.validateRequest, {'expectedRevision': 2, 'purpose': 'QUERY'});
    await _tap(tester, '发布版本');
    await _tap(tester, '确认发布');
    expect(stub.publishRequest, {'expectedRevision': 2, 'purpose': 'QUERY'});
    expect(find.text('数据查询可用'), findsOneWidget);
    expect(find.text('只读'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      home: Scaffold(body: EmployeeDataPage(api: EmployeeApi(stub))),
    ));
    await tester.pumpAndSettle();
    const question = '查询工单编号';
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: question,
      selection: TextSelection.collapsed(offset: 6),
      composing: TextRange(start: 0, end: 6),
    ));
    await _tap(tester, '生成查询计划');
    expect(stub.askRequest, isNull);
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: question,
      selection: TextSelection.collapsed(offset: 6),
      composing: TextRange.collapsed(6),
    ));
    await _tap(tester, '生成查询计划');
    expect(stub.askRequest, {
      'question': '查询工单编号',
      'clientRequestId': isNotEmpty,
    });
    expect(find.text('行数上限 · 200'), findsOneWidget);
    expect(find.text('查询字段 · metric_1'), findsOneWidget);
    expect(find.text('查询路径 · 已发布业务口径'), findsOneWidget);
    expect(stub.executeRequest, isNull);
    await _tap(tester, '确认查询');
    expect(stub.executeRequest, {'planHash': 'ticket-query-hash'});
    await _tap(tester, '表格');
    expect(find.text('metric_1'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('查询路径 · 已发布业务口径'), findsOneWidget);
    expect(find.text('校验信息不可用'), findsOneWidget);
    expect(find.text('查看本次校验'), findsNothing);
  });

  testWidgets('历史查询仅按服务端记录显示路径', (tester) async {
    final stub = _OntologyApi()
      ..history = [
        _historicalQuery('已标记的查询', queryPath: 'LEGACY_SEMANTIC'),
        _historicalQuery('旧记录'),
      ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EmployeeDataPage(
          api: EmployeeApi(stub),
          conversation: const {'id': 'data-1'},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('查询路径 · 旧版语义模型'), findsOneWidget);
    expect(find.text('旧记录'), findsOneWidget);
    expect(find.text('行数上限 · 200'), findsNWidgets(2));
    expect(find.textContaining('查询路径'), findsOneWidget);
  });

  testWidgets('复合问题流式显示进度，独立确认各项并保留同一对话', (tester) async {
    const question = '按月查询放款金额和还款金额';
    final events = StreamController<Json>();
    final stub = _OntologyApi()
      ..queryEvents = events.stream
      ..explorationPlan = const {'status': 'READY'};
    final loan = {
      ..._historicalQuery('按月查询放款金额', queryPath: 'PUBLISHED_ONTOLOGY'),
      'id': 'query-1',
      'planHash': 'loan-hash',
      'datasetName': '放款明细',
    };
    final repayment = {
      ..._historicalQuery('按月查询还款金额', queryPath: 'NL2SQL'),
      'id': 'query-2',
      'planHash': 'repayment-hash',
      'datasetName': '还款明细',
    };
    await _openEmployeeData(tester, stub);
    await tester.enterText(find.byType(TextField), question);
    await tester.tap(find.text('生成查询计划'));
    await tester.pump();
    events.add({'type': 'progress', 'message': '已拆分为放款和还款两项'});
    await tester.pump();
    expect(find.text(question), findsOneWidget);
    expect(find.text('已拆分为放款和还款两项'), findsOneWidget);
    expect(find.text('确认查询'), findsNothing);

    events.add({'type': 'query', 'query': loan});
    events.add({'type': 'query', 'query': repayment});
    events.add({'type': 'complete'});
    await events.close();
    await tester.pumpAndSettle();
    expect(find.text('确认查询'), findsNWidgets(2));
    expect(stub.executeRequests, isEmpty);
    await _tap(tester, '确认查询');
    expect(stub.executeRequests, {
      'query-2': {'planHash': 'repayment-hash'}
    });
    await _tap(tester, '确认查询');
    expect(stub.executeRequests, {
      'query-1': {'planHash': 'loan-hash'},
      'query-2': {'planHash': 'repayment-hash'},
    });
    expect(find.text('查询路径 · 已发布业务口径'), findsOneWidget);
    expect(find.text('查询路径 · 探索查询 · NL2SQL'), findsOneWidget);

    stub.queryEvents = null;
    await tester.enterText(find.byType(TextField), '再查还款笔数');
    await _tap(tester, '生成查询计划');
    expect(find.text('再查还款笔数'), findsOneWidget);
    expect(stub.createdConversations, 1);
    expect(stub.askRequest?['question'], '再查还款笔数');

    await tester.pumpWidget(const SizedBox.shrink());
    stub.history = [
      {
        'question': question,
        'queries': [loan, repayment],
        'progress': [
          {'message': '已拆分为放款和还款两项'},
        ]
      },
    ];
    await _openEmployeeData(tester, stub, reopen: true);
    expect(find.text(question), findsOneWidget);
    expect(find.text('按月查询放款金额'), findsOneWidget);
    expect(find.text('按月查询还款金额'), findsOneWidget);
    final progress = find.widgetWithText(ExpansionTile, '查询过程');
    await tester.ensureVisible(progress);
    await tester.pumpAndSettle();
    await tester.tap(progress);
    await tester.pumpAndSettle();
    expect(find.text('已拆分为放款和还款两项'), findsOneWidget);
  });

  testWidgets('MySQL 快照可配置并发布无时间角色的查询口径', (tester) async {
    final stub = _OntologyApi()
      ..version = _sourcedVersion
      ..saved = _mappedTicket
      ..databaseType = 'mysql';
    await _openCatalog(tester, api: stub);
    await _tap(tester, '售后服务');
    await _tap(tester, '版本 v1');
    await _tap(tester, '查询口径');
    await _tap(tester, '配置口径');
    await _select(tester, '查询主体', '工单 · public.ticket');
    expect(find.text('添加时间'), findsNothing);
    await _tap(tester, '添加指标');
    await _select(tester, '映射属性', '工单编号 · id · 整数');
    await _select(tester, '聚合方式', '计数');
    await _tap(tester, '确认口径项');
    await _tap(tester, '添加维度');
    await tester
        .tap(find.widgetWithText(DropdownButtonFormField<String>, '映射属性'));
    await tester.pumpAndSettle();
    expect(find.text('创建时间 · created_at · 日期时间'), findsNothing);
    await _tap(tester, '工单状态 · status · 文本');
    await _tap(tester, '确认口径项');
    await _tap(tester, '应用口径');
    await _tap(tester, '保存草稿');
    final profile = object(stub.saved['queryProfile']);
    expect(profile['measures'], _ticketQueryProfile['measures']);
    expect(profile['dimensions'], _ticketQueryProfile['dimensions']);
    expect(profile.containsKey('time'), isFalse);
    await _tap(tester, 'Agent 上下文');
    await _tap(tester, '可查询版本');
    await _tap(tester, '运行检查');
    await _tap(tester, '发布版本');
    await _tap(tester, '确认发布');
    expect(stub.publishRequest?['purpose'], 'QUERY');
    expect(find.text('数据查询可用'), findsOneWidget);
  });

  testWidgets('历史结果显示已对账证据，导出对话框注明快照状态', (tester) async {
    final stub = _OntologyApi()
      ..canExportData = true
      ..history = [_historicalQuery('工单月度对账', resultId: 'result-1')]
      ..historyResult = {
        ..._historicalResult,
        'queryPath': 'PUBLISHED_ONTOLOGY',
        'validation': {
          'technicalStatus': 'PASSED',
          'resultStatus': 'COMPLETE',
          'businessStatus': 'MATCHED',
          'checkedAt': '2026-11-25T08:30:00Z',
          'baselineLabel': '月度工单参考结果',
          'comparedRows': 1,
          'missingReferenceGroups': 2,
          'extraReferenceGroups': 3,
          'differingGroups': 4,
          'comparedWindow': {
            'from': '2026-11-01',
            'to': '2026-11-30',
            'timeZone': 'Asia/Shanghai',
          },
          'businessReason': '对账结果一致。',
        },
      };
    await _openEmployeeData(tester, stub, reopen: true);
    expect(find.text('查询路径 · 已发布业务口径'), findsOneWidget);
    const validationSummary = '结构校验通过 · 完整结果 · 已对账';
    expect(find.text(validationSummary), findsOneWidget);
    await _tap(tester, '查看本次校验');
    expect(find.text('对账基准 · 月度工单参考结果'), findsOneWidget);
    expect(find.text('比较行数 · 1'), findsOneWidget);
    expect(find.text('缺少参考分组 · 2'), findsOneWidget);
    expect(find.text('额外参考分组 · 3'), findsOneWidget);
    expect(find.text('数值差异分组 · 4'), findsOneWidget);
    expect(find.text('比较区间 · 2026-11-01 至 2026-11-30 · Asia/Shanghai'),
        findsOneWidget);
    expect(find.textContaining('校验时间 ·'), findsOneWidget);
    expect(find.text('对账结果一致。'), findsOneWidget);
    await _tap(tester, '关闭');
    await _tap(tester, '导出当前结果', tooltip: true);
    await _tap(tester, 'CSV (.csv)');
    expect(find.widgetWithText(AlertDialog, validationSummary), findsOneWidget);
    expect(find.widgetWithText(AlertDialog, '查询路径 · 已发布业务口径'), findsOneWidget);
    await _tap(tester, '取消');
  });

  testWidgets('对账不一致的结果可以复核，无法导出', (tester) async {
    final stub = _OntologyApi()
      ..canExportData = true
      ..history = [_historicalQuery('待复核工单', resultId: 'result-1')]
      ..historyResult = {
        ..._historicalResult,
        'validation': {
          'technicalStatus': 'PASSED',
          'resultStatus': 'COMPLETE',
          'businessStatus': 'MISMATCH',
          'businessReason': '参考结果存在差异。',
        },
      };
    await _openEmployeeData(tester, stub, reopen: true);
    expect(find.textContaining('对账不一致，待人工复核'), findsOneWidget);
    final exportMenu = find.byWidgetPredicate((widget) =>
        widget is PopupMenuButton<String> && widget.tooltip == '对账不一致，暂不可导出');
    expect(tester.widget<PopupMenuButton<String>>(exportMenu).enabled, isFalse);
    await _tap(tester, '表格');
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('无本体的数据集由服务端路由到探索查询，确认后默认显示表格', (tester) async {
    final stub = _OntologyApi()
      ..resultValidation = {
        'technicalStatus': 'PASSED',
        'resultStatus': 'COMPLETE',
        'businessStatus': 'NOT_CHECKED',
        'businessReason': '探索查询没有适用的对账基准。',
      }
      ..explorationPlan = {
        'status': 'READY',
        'queryPath': 'NL2SQL',
        'routeReason': '该数据集未绑定业务本体，按数据集授权生成探索计划',
        'columns': const [
          {'key': 'metric_1', 'role': 'metric', 'label': 'ticket_id（计数）'},
        ],
        'filters': const [
          ['渠道', 'eq', 'WEB'],
        ],
        'rowLimit': 200,
      };
    await _openEmployeeData(tester, stub);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await _tap(tester, '已授权数据集');
    expect(find.text('授权工单明细'), findsOneWidget);
    expect(find.text('查询 · NL2SQL'), findsOneWidget);
    expect(find.text('旧版报表'), findsOneWidget);
    await _tap(tester, '关闭');
    await tester.enterText(find.byType(TextField), '统计渠道为 WEB 的工单编号数量');
    await _tap(tester, '生成查询计划');
    expect(stub.askRequest, {
      'question': '统计渠道为 WEB 的工单编号数量',
      'clientRequestId': isNotEmpty,
    });
    expect(find.text('查询路径 · 探索查询 · NL2SQL'), findsOneWidget);
    expect(find.text('该数据集未绑定业务本体，按数据集授权生成探索计划'), findsOneWidget);
    expect(find.text('查询字段 · ticket_id（计数）'), findsOneWidget);
    expect(find.text('筛选条件 · 渠道 eq WEB'), findsOneWidget);
    expect(stub.executeRequest, isNull);
    expect(find.text('数据集 · 授权工单明细'), findsOneWidget);
    await _tap(tester, '确认查询');
    expect(stub.executeRequest, {'planHash': 'exploration-hash'});
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('ticket_id（计数）'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('查询路径 · 探索查询 · NL2SQL'), findsOneWidget);
    await _tap(tester, '图表');
    expect(find.text('ticket_id（计数）  12'), findsOneWidget);
    expect(find.text('结构校验通过 · 完整结果 · 未对账'), findsOneWidget);
    await _tap(tester, '查看本次校验');
    expect(find.text('探索查询没有适用的对账基准。'), findsOneWidget);
  });

  testWidgets('自动路由需要澄清时提示原因并等待补充问题', (tester) async {
    final stub = _OntologyApi()
      ..explorationPlan = {
        'status': 'CLARIFICATION',
        'reasons': ['请指定要汇总的指标。'],
      };
    await _openEmployeeData(tester, stub);
    await tester.enterText(find.byType(TextField), '看一下工单');
    await _tap(tester, '生成查询计划');
    expect(find.text('请指定要汇总的指标。'), findsOneWidget);
    expect(find.text('确认查询'), findsNothing);
    expect(find.textContaining('查询路径'), findsNothing);
    expect(stub.executeRequest, isNull);
  });

  testWidgets('仅发布角色可检查和发布已有查询口径', (tester) async {
    final stub = _OntologyApi()
      ..version = _sourcedVersion
      ..saved = {..._mappedTicket, 'queryProfile': _ticketQueryProfile};
    await _openCatalog(tester, api: stub, canManage: false, canPublish: true);
    await _tap(tester, '售后服务');
    await _tap(tester, '版本 v1');
    await _tap(tester, '查询口径');
    expect(find.text('编辑口径'), findsNothing);
    expect(find.text('清除口径'), findsNothing);
    await _tap(tester, 'Agent 上下文');
    await _tap(tester, '可查询版本');
    await _tap(tester, '运行检查');
    await _tap(tester, '发布版本');
    await _tap(tester, '确认发布');
    expect(stub.publishRequest?['purpose'], 'QUERY');
  });

  testWidgets('Agent 候选修改概念时保留已保存的人工查询口径', (tester) async {
    final stub = _OntologyApi()
      ..version = _sourcedVersion
      ..saved = {..._mappedTicket, 'queryProfile': _ticketQueryProfile}
      ..suggestionOverride = {
        ..._mappedTicket,
        'classes': [
          {...items(_mappedTicket['classes']).single, 'label': '客服工单'},
        ],
      };
    await _openCatalog(tester, api: stub);
    await _tap(tester, '售后服务');
    await _tap(tester, '版本 v1');
    await _tap(tester, '数据来源');
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await _tap(tester, 'Agent 建议');
    await tester.enterText(_field('业务目标'), '更新工单概念展示名称');
    await _tap(tester, '生成配置候选');
    await _tap(tester, '审阅并采用');
    await _tap(tester, '填入编辑器');
    await _tap(tester, '保存草稿');
    expect(stub.saved['queryProfile'], _ticketQueryProfile);
    expect(items(stub.saved['classes']).single['label'], '客服工单');
  });

  testWidgets('仅发布角色能检查已保存草稿，无法打开编辑动作', (tester) async {
    final stub = _OntologyApi()..version = {'id': 'version-1', 'versionNo': 1};
    await _openCatalog(tester, api: stub, canManage: false, canPublish: true);
    expect(find.text('新建模型'), findsNothing);
    await _tap(tester, '售后服务');
    expect(find.text('新建草稿'), findsNothing);
    await _tap(tester, '版本 v1');
    expect(find.text('保存草稿'), findsNothing);
    expect(find.text('新增概念'), findsNothing);
    await _tap(tester, '运行检查');
    expect(find.text('检查通过，可以发布。'), findsOneWidget);
    expect(stub.activated, isFalse);
    await _tap(tester, '发布版本');
    await _tap(tester, '确认发布');
    expect(stub.activated, isTrue);
  });
}

Future<_OntologyApi> _openModel(WidgetTester tester) async {
  final stub = await _openCatalog(tester);
  await _tap(tester, '售后服务');
  return stub;
}

Future<_OntologyApi> _openCatalog(
  WidgetTester tester, {
  _OntologyApi? api,
  bool canManage = true,
  bool? canPublish,
}) async {
  await tester.binding.setSurfaceSize(const Size(1200, 965));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final stub = api ?? _OntologyApi();
  await tester.pumpWidget(MaterialApp(
    home: EmployeeOntologyPage(
      api: EmployeeApi(stub),
      canManage: canManage,
      canPublish: canPublish,
    ),
  ));
  await tester.pumpAndSettle();
  return stub;
}

Finder _field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );

Future<void> _openEmployeeData(WidgetTester tester, _OntologyApi stub,
    {bool reopen = false}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: EmployeeDataPage(
        api: EmployeeApi(stub),
        conversation: reopen ? const {'id': 'data-1'} : null,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String label, String option) async {
  final field = find.widgetWithText(DropdownButtonFormField<String>, label);
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pumpAndSettle();
  await _tap(tester, option);
}

Future<void> _tap(WidgetTester tester, String text,
    {bool tooltip = false}) async {
  await tester.pump();
  final widget = tooltip ? find.byTooltip(text) : find.text(text).last;
  await tester.ensureVisible(widget);
  await tester.tap(widget);
  await tester.pumpAndSettle();
}

class _OntologyApi extends ServerApi {
  _OntologyApi() : super(Uri.parse('http://localhost/api'));

  @override
  Stream<Json> workspacePostEvents(String path, Json body) async* {
    expect(path, '/desktop/data/conversations/data-1/queries/stream');
    if (queryEvents case final events?) {
      yield* events;
      return;
    }
    final query = _askData(body);
    yield {'type': 'query', 'query': query};
    yield {'type': 'complete'};
  }

  int revision = 1;
  bool activated = false;
  bool legacyPublishedVersion = false;
  bool canExportData = false;
  String databaseType = 'postgresql';
  Json version = {};
  Json? scanRequest, suggestionRequest, suggestionOverride;
  Json? validateRequest, publishRequest;
  Json? askRequest, executeRequest, explorationPlan;
  Stream<Json>? queryEvents;
  int createdConversations = 0;
  final executeRequests = <String, Json>{};
  List<Json> history = [];
  Json? historyResult, resultValidation;
  Json? scopeRequest, modelRequest, versionRequest, bindingRequest;
  String? modelFilter;
  Json saved = {
    'classes': <Json>[],
    'properties': <Json>[],
    'relationships': <Json>[],
  };

  String get _status => activated ? 'published' : 'draft';
  Json get _readiness => {
        'contextReady': activated,
        'validationReady': false,
        'queryReady': activated && publishRequest?['purpose'] == 'QUERY',
      };

  Json get _document => {
        'revision': revision,
        'editable': !activated,
        if (version['sourceSnapshotId'] != null) ...{
          'sourceId': 'source-1',
          'sourceSnapshotId': version['sourceSnapshotId'],
        },
        'configuration': saved,
        'readiness': _readiness,
      };

  static const _source = {
    'id': 'source-1',
    'name': '售后数据库',
    'database': 'support',
    'schema': 'public',
  };

  static const _snapshot = {
    'id': 'snapshot-1',
    'sourceId': 'source-1',
    'status': 'completed',
    'objectCount': 1,
  };

  void _expectRevision(Json? body) {
    if (body?['expectedRevision'] != revision) {
      throw const ServerApiException('语义对象已被其他操作更新，请刷新后重试', code: 93005);
    }
  }

  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
  }) async {
    return switch ('$method $path') {
      'GET /semantic/scopes' => [
          if (scopeRequest != null) {'id': 'scope-1', ...scopeRequest!},
        ],
      'POST /semantic/scopes' => _createScope(body!),
      'GET /semantic/models' => _models(query),
      'POST /semantic/models' => _createModel(body!),
      'GET /semantic/models/model-1/versions' => [
          if (version.isNotEmpty)
            {...version, 'status': _status, 'readiness': _readiness},
          if (legacyPublishedVersion)
            {'id': 'legacy-version', 'versionNo': 1, 'status': 'published'},
        ],
      'POST /semantic/models/model-1/versions' => _createVersion(body!),
      'GET /agents/expert-1/ontology-bindings' => {
          'revision': 0,
          'bindings': []
        },
      'PUT /agents/expert-1/ontology-bindings' => _bind(body!),
      'GET /semantic/schema-sources' => {
          'records': [_source],
          'total': 1,
        },
      'GET /database-sources/source-1/schema/snapshots' => [],
      'POST /database-sources/source-1/schema/scan' => _scan(body),
      'GET /database-sources/source-1/schema/snapshots/snapshot-1' => {
          ..._snapshot,
          'schema': {
            'databaseType': databaseType,
            'catalog': 'support',
            'schema': 'public',
            'objects': [
              {
                'key': 'public.ticket',
                'namespace': 'public',
                'name': 'ticket',
                'type': 'TABLE',
                'fields': [
                  {'name': 'id', 'dataType': 'BIGINT', 'nullable': false},
                  {'name': 'status', 'dataType': 'TEXT', 'nullable': false},
                  {
                    'name': 'created_at',
                    'dataType': 'TIMESTAMP',
                    'nullable': false
                  },
                ],
                'primaryKey': ['id'],
                'foreignKeys': [
                  {
                    'columns': ['customer_id'],
                    'referencedSchema': 'public',
                    'referencedObject': 'customer',
                    'referencedColumns': ['id'],
                  },
                ],
              },
            ],
          },
        },
      'GET /semantic/versions/version-1/configuration' => _document,
      'GET /semantic/versions/version-1' => {
          ...version,
          'status': _status,
          'readiness': _readiness,
        },
      'PUT /semantic/versions/version-1/configuration' => _save(body),
      'POST /semantic/versions/version-1/configuration/suggestions' =>
        _suggest(body),
      'POST /semantic/versions/version-1/validate' => _validate(body),
      'POST /semantic/versions/version-1/publish' => _publish(body),
      'GET /desktop/data/catalog' => [
          {
            'id': 'other',
            'name': '旧版报表',
            'canQuery': true,
            'canExport': canExportData
          },
          if (explorationPlan != null)
            const {
              'id': 'exploration-dataset',
              'name': '授权工单明细',
              'sourceId': 'source-1',
              'publishedVersionId': null,
              'policyRevision': 2,
              'canQuery': true,
              'canExport': false,
              'canExplore': true,
            },
          if (_readiness['queryReady'] == true)
            {
              'id': 'ticket-dataset',
              'name': '售后工单集',
              'sourceId': 'source-1',
              'publishedVersionId': version['id'],
              'policyRevision': 2,
              'canQuery': true,
              'canExport': false,
            },
        ],
      'POST /desktop/data/conversations' => {
          'id': 'data-${++createdConversations}',
          'type': 'data',
        },
      'GET /desktop/data/conversations/data-1/queries/turns' => history,
      'GET /desktop/data/results/result-1' => historyResult,
      'POST /desktop/data/conversations/data-1/queries' => _askData(body!),
      'POST /desktop/data/conversations/data-1/queries/query-1/execute' =>
        _executeData('query-1', body!),
      'POST /desktop/data/conversations/data-1/queries/query-2/execute' =>
        _executeData('query-2', body!),
      'GET /semantic/versions/version-1/configuration/artifacts' => {
          'ontologyTurtle': '@prefix ex: <urn:example:> .',
          'shapesTurtle': '@prefix sh: <http://www.w3.org/ns/shacl#> .',
        },
      _ => throw StateError('未预期的请求 $method $path'),
    };
  }

  Json _scan(Json? body) {
    scanRequest = body;
    return _snapshot;
  }

  Json _createScope(Json body) {
    scopeRequest = body;
    return {'id': 'scope-1', ...body};
  }

  Json _models(Map<String, String>? query) {
    modelFilter = query?['scopeId'];
    final model = {
      'id': 'model-1',
      'name': '售后服务',
      'domain': '客户运营',
      if (activated) 'activeVersionId': version['id'],
    };
    return {
      'records': modelFilter == null ? [model] : [],
      'total': modelFilter == null ? 1 : 0
    };
  }

  Json _createModel(Json body) {
    modelRequest = body;
    return {'id': 'model-1', ...body};
  }

  Json _createVersion(Json body) {
    versionRequest = body;
    return version = {
      'id': 'version-1',
      'versionNo': 1,
      'status': _status,
      if (body['sourceSnapshotId'] != null)
        'sourceSnapshotId': body['sourceSnapshotId'],
    };
  }

  Json _bind(Json body) {
    bindingRequest = body;
    return {'revision': 1, 'bindings': body['bindings']};
  }

  Json _save(Json? body) {
    _expectRevision(body);
    saved = object(body!['configuration']);
    revision++;
    return _document;
  }

  Json _suggest(Json? body) {
    _expectRevision(body);
    suggestionRequest = body;
    return {
      'summary': '从工单表生成概念和编号属性',
      'assumptions': ['工单编号作为技术标识'],
      'configuration': suggestionOverride ??
          {
            'classes': [
              {
                'id': 'ticket',
                'name': 'Ticket',
                'label': '工单',
                'sourceObject': 'public.ticket',
              },
            ],
            'properties': [
              {
                'id': 'ticket-id',
                'classId': 'ticket',
                'name': 'id',
                'label': '工单编号',
                'dataType': 'integer',
                'required': true,
                'sourceField': 'id',
              },
            ],
            'relationships': [],
          },
    };
  }

  Json _validate(Json? body) {
    _expectRevision(body);
    validateRequest = body;
    return {'valid': true, 'revision': revision, 'issues': []};
  }

  Json _publish(Json? body) {
    _expectRevision(body);
    publishRequest = body;
    activated = true;
    revision += 2;
    return {
      'version': {...version, 'status': _status, 'revision': revision},
      'activated': true,
      'readiness': _readiness,
    };
  }

  Json _askData(Json body) {
    askRequest = body;
    expect(body.containsKey('datasetId'), isFalse);
    if (explorationPlan case final plan?) {
      return {
        'id': 'query-1',
        'datasetId': plan['status'] == 'READY' ? 'exploration-dataset' : null,
        'question': body['question'],
        'planHash': plan['status'] == 'READY' ? 'exploration-hash' : null,
        'policyRevision': 2,
        'plan': plan,
      };
    }
    expect(_readiness['queryReady'], isTrue);
    return {
      'id': 'query-1',
      'datasetId': 'ticket-dataset',
      'question': body['question'],
      'planHash': 'ticket-query-hash',
      'policyRevision': 2,
      'plan': {
        'status': 'READY',
        'columns': _ticketColumns,
        'rowLimit': 200,
        'queryPath': 'PUBLISHED_ONTOLOGY',
      },
    };
  }

  Json _executeData(String id, Json body) {
    executeRequest = body;
    executeRequests[id] = body;
    return {
      'id': 'result-1',
      'datasetId':
          explorationPlan == null ? 'ticket-dataset' : 'exploration-dataset',
      'snapshotRevision': 1,
      'columns': explorationPlan?['columns'] ?? _ticketColumns,
      'rows': [
        {'metric_1': 12},
      ],
      'rowCount': 1,
      'truncated': false,
      if (resultValidation != null) 'validation': resultValidation,
    };
  }
}

Json _historicalQuery(String question, {String? queryPath, String? resultId}) =>
    {
      'id': question,
      'datasetId': 'other',
      'question': question,
      'planHash': 'historical-hash',
      if (resultId != null) 'resultId': resultId,
      'plan': {
        'status': 'READY',
        'columns': _ticketColumns,
        'rowLimit': 200,
        if (queryPath != null) 'queryPath': queryPath,
      },
    };

const _historicalResult = {
  'id': 'result-1',
  'datasetId': 'other',
  'snapshotRevision': 1,
  'columns': _ticketColumns,
  'rows': [
    {'metric_1': 12},
  ],
  'rowCount': 1,
  'truncated': false,
};

const _ticketColumns = [
  {'key': 'metric_1', 'role': 'metric'},
];

const _sourcedVersion = {
  'id': 'version-1',
  'versionNo': 1,
  'sourceSnapshotId': 'snapshot-1',
};

const _mappedTicket = {
  'classes': [
    {
      'id': 'ticket',
      'name': 'Ticket',
      'label': '工单',
      'sourceObject': 'public.ticket'
    },
  ],
  'properties': [
    {
      'id': 'ticket-id',
      'classId': 'ticket',
      'name': 'ticketId',
      'label': '工单编号',
      'dataType': 'integer',
      'sourceField': 'id'
    },
    {
      'id': 'status',
      'classId': 'ticket',
      'name': 'status',
      'label': '工单状态',
      'dataType': 'string',
      'sourceField': 'status'
    },
    {
      'id': 'created',
      'classId': 'ticket',
      'name': 'createdAt',
      'label': '创建时间',
      'dataType': 'dateTime',
      'sourceField': 'created_at'
    },
  ],
  'relationships': <Json>[],
};

const _ticketQueryProfile = {
  'classId': 'ticket',
  'timeZone': 'Asia/Shanghai',
  'measures': [
    {'propertyId': 'ticket-id', 'aggregation': 'count'},
  ],
  'dimensions': [
    {'propertyId': 'status'},
  ],
  'filters': [
    {
      'propertyId': 'status',
      'values': [
        {'label': '已关闭', 'value': 'closed'},
      ],
    },
  ],
  'time': {
    'propertyId': 'created',
    'grains': ['day', 'month'],
  },
};
