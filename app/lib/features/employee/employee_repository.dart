import 'employee_api.dart';
import 'employee_models.dart';

/// 员工高频对象的类型化入口。页面不再自行拆包分页和审批路径。
class EmployeeRepository {
  const EmployeeRepository(this._api);

  final EmployeeApi _api;

  Future<PageSlice<Json>> approvals({
    required bool pending,
    int page = 1,
    int size = 20,
  }) async =>
      jsonPage(await _api.get('/desktop/approvals', {
        'page': '$page',
        'size': '$size',
        'pending': '$pending',
      }));

  Future<Json> approval(String type, String id) async => object(
        await _api.get(
          '/desktop/approvals/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}',
        ),
      );

  Future<void> decideApproval({
    required String type,
    required String id,
    required String action,
    required Object? expectedRevision,
    required String clientRequestId,
    String comment = '',
  }) async {
    await _api.post(
      '/desktop/approvals/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}/decisions',
      {
        'action': action,
        'comment': comment,
        'expectedRevision': expectedRevision,
        'clientRequestId': clientRequestId,
      },
    );
  }

  Future<PageSlice<Json>> notifications({
    int page = 1,
    int size = 20,
    String keyword = '',
    String status = '',
    String businessType = '',
  }) async =>
      jsonPage(await _api.get('/in-app-messages/inbox', {
        'page': '$page',
        'size': '$size',
        'keyword': keyword,
        if (status.isNotEmpty) 'status': status,
        if (businessType.isNotEmpty) 'businessType': businessType,
      }));

  Future<PageSlice<Json>> schedules({int page = 1, int size = 20}) async =>
      jsonPage(await _api.get('/desktop/schedules', {
        'page': '$page',
        'size': '$size',
      }));

  Future<PageSlice<Json>> workflows({
    int page = 1,
    int size = 20,
    String query = '',
    String status = '',
  }) async =>
      jsonPage(await _api.get('/desktop/workflows', {
        'page': '$page',
        'size': '$size',
        'keyword': query,
        if (status.isNotEmpty) 'status': status,
      }));

  Future<Json> execution(String agentId, String executionId) async => object(
        await _api.get(
          '/agents/${Uri.encodeComponent(agentId)}/executions/${Uri.encodeComponent(executionId)}',
        ),
      );
}
