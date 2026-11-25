import 'package:flutter/material.dart';

import 'workspace_components.dart';

class EnterpriseLogin extends StatefulWidget {
  const EnterpriseLogin({
    super.key,
    required this.server,
    required this.username,
    required this.password,
    required this.connecting,
    required this.error,
    required this.onConnect,
  });

  final TextEditingController server;
  final TextEditingController username;
  final TextEditingController password;
  final bool connecting;
  final String? error;
  final VoidCallback onConnect;

  @override
  State<EnterpriseLogin> createState() => _EnterpriseLoginState();
}

class _EnterpriseLoginState extends State<EnterpriseLogin> {
  bool _showPassword = false;

  void _connect() {
    if (widget.connecting) return;
    if (_showPassword) setState(() => _showPassword = false);
    widget.onConnect();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 880;
            final margin = wide ? 32.0 : 20.0;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(margin),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 940 : 480),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: wide
                        ? IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Expanded(
                                  flex: 5,
                                  child: _LoginBrandPanel(),
                                ),
                                Expanded(
                                  flex: 6,
                                  child: _form(context, wide: true),
                                ),
                              ],
                            ),
                          )
                        : _form(context, wide: false),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _form(BuildContext context, {required bool wide}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final message = widget.error;
    return Padding(
      padding: EdgeInsets.all(wide ? 42 : 26),
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!wide) ...[
              _ProductMark(foreground: scheme.onSurface),
              const SizedBox(height: 24),
            ],
            Text('连接企业工作空间', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              '输入 Server 地址，使用企业账号登录。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            TextField(
              key: const Key('serverAddress'),
              controller: widget.server,
              enabled: !widget.connecting,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Server 地址',
                prefixIcon: Icon(Icons.dns_outlined, size: 19),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('username'),
              controller: widget.username,
              enabled: !widget.connecting,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '企业账号',
                prefixIcon: Icon(Icons.person_outline, size: 19),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('password'),
              controller: widget.password,
              enabled: !widget.connecting,
              obscureText: !_showPassword,
              enableSuggestions: false,
              autocorrect: false,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _connect(),
              decoration: InputDecoration(
                labelText: '密码',
                prefixIcon: const Icon(Icons.lock_outline, size: 19),
                suffixIcon: IconButton(
                  tooltip: _showPassword ? '隐藏密码' : '显示密码',
                  onPressed: widget.connecting
                      ? null
                      : () => setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 19,
                  ),
                ),
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: WorkspaceNotice(message: message),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('connect'),
              onPressed: widget.connecting ? null : _connect,
              icon: widget.connecting
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.arrow_forward, size: 18),
              label: Text(widget.connecting ? '正在连接…' : '连接并开始工作'),
            ),
            const SizedBox(height: 16),
            Text(
              '登录状态仅保留在本次会话中。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductMark extends StatelessWidget {
  const _ProductMark({required this.foreground});

  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.hub_outlined, color: foreground, size: 23),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            'SchemaPlex Desktop',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: foreground,
                  letterSpacing: -.15,
                ),
          ),
        ),
      ],
    );
  }
}

class _LoginBrandPanel extends StatelessWidget {
  const _LoginBrandPanel();

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    return ColoredBox(
      color: const Color(0xFF242C64),
      child: Padding(
        padding: const EdgeInsets.all(35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _ProductMark(foreground: Color(0xFFF2F4FF)),
            const SizedBox(height: 24),
            Align(
              child: CustomPaint(
                size: const Size(262, 188),
                painter: _WorkspaceMark(),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '一个工作台，协同完成任务',
              style: typography.headlineSmall?.copyWith(
                color: const Color(0xFFF2F4FF),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '与团队的 AI 助手协作，查看任务进展和交付结果。',
              style: typography.bodyMedium?.copyWith(
                color: const Color(0xFFCCD3F2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceMark extends CustomPainter {
  static const _frames = [
    (Offset(.12, .25), Offset(.53, .62)),
    (Offset(.28, .12), Offset(.69, .49)),
    (Offset(.47, .38), Offset(.89, .75)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(Offset relative) => Offset(
          relative.dx * size.width,
          relative.dy * size.height,
        );
    final fill = Paint()..color = const Color(0xFF303A76);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF7182C9)
      ..strokeWidth = 1.2;
    for (final (topLeft, bottomRight) in _frames) {
      final rect = Rect.fromPoints(point(topLeft), point(bottomRight));
      final frame = RRect.fromRectAndRadius(rect, const Radius.circular(10));
      canvas.drawRRect(frame, fill);
      canvas.drawRRect(frame, stroke);
      canvas.drawLine(
        Offset(rect.left, rect.top + 20),
        Offset(rect.right, rect.top + 20),
        stroke,
      );
    }
    final highlight = Paint()..color = const Color(0xFFD2DBFF);
    final line = Paint()
      ..color = const Color(0xFF9CAEEF)
      ..strokeWidth = 1.4;
    final points = [
      point(const Offset(.22, .75)),
      point(const Offset(.35, .72)),
      point(const Offset(.52, .58)),
      point(const Offset(.70, .59)),
      point(const Offset(.82, .52)),
    ];
    for (var i = 1; i < points.length; i++) {
      canvas.drawLine(points[i - 1], points[i], line);
    }
    for (final node in points) {
      canvas.drawCircle(node, 3.5, highlight);
    }
  }

  @override
  bool shouldRepaint(covariant _WorkspaceMark oldDelegate) => false;
}
