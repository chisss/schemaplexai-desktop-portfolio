class ExecutionStatus {
  const ExecutionStatus(this.value);
  final String value;

  String get _normalized => value.toLowerCase();
  bool get terminal => const {
        'completed',
        'completed_with_fallback',
        'failed',
        'failed_final',
        'blocked',
        'blocked_by_security',
        'blocked_by_budget',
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
        'waiting_for_approval',
        'pending_approval',
        'approval_required',
        'paused',
        'security_review',
        'interrupted',
        'waiting_device'
      }.contains(_normalized);
  bool get failed => const {
        'failed',
        'failed_final',
        'rejected',
        'timeout',
        'blocked',
        'blocked_by_security',
        'blocked_by_budget'
      }.contains(_normalized);
  bool get securityBlocked => _normalized == 'blocked_by_security';
  bool get securityPaused =>
      _normalized == 'paused' || _normalized == 'security_review';
  String get label => switch (_normalized) {
        'queued' || 'pending' => '等待开始',
        'running' || 'executing' => '执行中',
        'completed' => '已完成',
        'completed_with_fallback' => '降级完成',
        'failed' => '执行失败',
        'failed_final' => '最终失败',
        'blocked' => '已阻断',
        'blocked_by_security' => '安全策略阻断',
        'blocked_by_budget' => '预算阻断',
        'rejected' => '已拒绝',
        'timeout' => '已超时',
        'cancelled' || 'canceled' || 'terminated' || 'stopped' => '已停止',
        'waiting_approval' || 'interrupted' => '等待确认',
        'waiting_for_approval' ||
        'pending_approval' ||
        'approval_required' =>
          '等待审批',
        'paused' || 'security_review' => '安全复核中',
        'waiting_device' => '等待设备',
        'degraded' => '部分完成',
        _ => value,
      };
}
