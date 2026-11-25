class ExecutionStatus {
  const ExecutionStatus(this.value);
  final String value;

  String get _normalized => value.toLowerCase();
  bool get terminal => const {
        'completed',
        'completed_with_fallback',
        'failed',
        'cancelled',
        'canceled',
        'rejected',
        'terminated',
        'timeout',
        'stopped',
        'degraded',
      }.contains(_normalized);
  bool get waiting => const {
        'waiting_approval',
        'interrupted',
        'waiting_device'
      }.contains(_normalized);
  bool get failed =>
      const {'failed', 'rejected', 'timeout'}.contains(_normalized);
  String get label => switch (_normalized) {
        'queued' || 'pending' => '等待开始',
        'running' || 'executing' => '执行中',
        'completed' => '已完成',
        'completed_with_fallback' => '降级完成',
        'failed' => '执行失败',
        'rejected' => '已拒绝',
        'timeout' => '已超时',
        'cancelled' || 'canceled' || 'terminated' || 'stopped' => '已停止',
        'waiting_approval' || 'interrupted' => '等待确认',
        'waiting_device' => '等待设备',
        'degraded' => '部分完成',
        _ => value,
      };
}
