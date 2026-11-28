import 'package:flutter/material.dart';

import 'artifact_client.dart';
import 'enterprise_controller.dart';

class ArtifactSection extends StatelessWidget {
  const ArtifactSection(
      {super.key,
      required this.controller,
      required this.output,
      this.sourceExecutionId,
      this.onOpen});
  final EnterpriseController controller;
  final String output;
  final String? sourceExecutionId;
  final ValueChanged<ArtifactReference>? onOpen;

  @override
  Widget build(BuildContext context) {
    final base = controller.serverBaseUrl;
    if (base == null) return const SizedBox.shrink();
    final references = ArtifactClient.extractLinks(base, output);
    if (references.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      Text('工作产物', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final reference in references)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text('企业产物 · ${reference.id}'),
            subtitle: Text([
              '同源受控产物',
              if (sourceExecutionId != null) '来源任务 $sourceExecutionId',
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final open = onOpen;
              if (open != null) {
                open(reference);
              } else {
                _openArtifact(context, controller, reference);
              }
            },
          ),
        ),
    ]);
  }
}

Future<void> showArtifactLinkDialog(
    BuildContext context, EnterpriseController controller) async {
  final reference = await showDialog<ArtifactReference>(
      context: context,
      builder: (context) => _ArtifactLinkDialog(controller: controller));
  if (reference != null && context.mounted) {
    await _openArtifact(context, controller, reference);
  }
}

Future<void> _openArtifact(BuildContext context,
        EnterpriseController controller, ArtifactReference reference) =>
    showDialog<void>(
        context: context,
        builder: (context) =>
            ArtifactView(controller: controller, reference: reference));

class _ArtifactLinkDialog extends StatefulWidget {
  const _ArtifactLinkDialog({required this.controller});
  final EnterpriseController controller;
  @override
  State<_ArtifactLinkDialog> createState() => _ArtifactLinkDialogState();
}

class _ArtifactLinkDialogState extends State<_ArtifactLinkDialog> {
  final _link = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _submit() {
    final base = widget.controller.serverBaseUrl;
    try {
      if (base == null) throw const FormatException('请先连接企业 Server');
      Navigator.pop(context, ArtifactClient.parseLink(base, _link.text));
    } catch (failure) {
      setState(() => _error = failure.toString());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('打开产物链接'),
        content: SizedBox(
            width: 520,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('粘贴当前企业 Server 中的产物链接。'),
                  const SizedBox(height: 16),
                  TextField(
                      controller: _link,
                      autofocus: true,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                          labelText: '产物链接', errorText: _error)),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(onPressed: _submit, child: const Text('打开产物')),
        ],
      );
}

class ArtifactView extends StatefulWidget {
  const ArtifactView(
      {super.key,
      required this.controller,
      required this.reference,
      this.embedded = false});
  final EnterpriseController controller;
  final ArtifactReference reference;
  final bool embedded;
  @override
  State<ArtifactView> createState() => _ArtifactViewState();
}

class _ArtifactViewState extends State<ArtifactView> {
  ArtifactClient? _client;
  ServerArtifact? _artifact;
  ArtifactDownload? _download;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _savedPath;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sessionChanged);
    _load();
  }

  void _sessionChanged() {
    if (!mounted) return;
    if (_client?.isActive == false) {
      setState(() {
        _artifact = null;
        _download = null;
        _savedPath = null;
        _error = '产物会话已结束，请重新登录后打开产物。';
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _load() async {
    try {
      final client = widget.controller.createArtifactClient();
      _client = client;
      final artifact = await client.load(widget.reference);
      ArtifactDownload? download;
      if (artifact.mimeType.startsWith('image/')) {
        download = await client.download(artifact);
      }
      client.ensureActive();
      if (!mounted) return;
      setState(() {
        _artifact = artifact;
        _download = download;
      });
    } catch (failure) {
      if (mounted) setState(() => _error = failure.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final client = _client;
    final artifact = _artifact;
    if (client == null || artifact == null || !client.isActive) return;
    final filename = await showDialog<String>(
        context: context,
        builder: (context) => _ArtifactSaveDialog(
            directory: widget.controller.workspacePath,
            filename: _download?.filename ?? artifact.filename));
    if (filename == null || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      client.ensureActive();
      final download = _download ?? await client.download(artifact);
      client.ensureActive();
      final path = await widget.controller
          .saveArtifactBytes(filename, download.bytes, source: client);
      client.ensureActive();
      if (mounted) {
        setState(() {
          _download = download;
          _savedPath = path;
        });
      }
    } catch (failure) {
      if (mounted) setState(() => _error = failure.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sessionChanged);
    _client?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _client?.isActive ?? false;
    final artifact = active ? _artifact : null;
    final content = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
                child: Text(artifact?.title ?? '企业产物',
                    style: Theme.of(context).textTheme.titleLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis)),
            if (!widget.embedded)
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '关闭产物',
                  icon: const Icon(Icons.close)),
          ]),
          if (artifact != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                    '${artifact.format.toUpperCase()} · ${artifact.mimeType}'
                    '${artifact.versions > 0 ? ' · ${artifact.versions} 个版本' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant))),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : artifact == null
                      ? const Center(child: Text('当前会话无法查看此产物。'))
                      : _preview(artifact)),
          if (_savedPath != null && active)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SelectableText('已保存：$_savedPath')),
          const SizedBox(height: 16),
          Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed:
                    artifact == null || _loading || _saving ? null : _save,
                icon: const Icon(Icons.download_outlined),
                label: Text(_saving ? '正在保存…' : '保存到工作目录'),
              )),
        ],
      ),
    );
    return widget.embedded
        ? content
        : Dialog(
            child: SizedBox(width: 820, height: 660, child: content),
          );
  }

  Widget _preview(ServerArtifact artifact) {
    final bytes = _download?.bytes;
    if (artifact.mimeType.startsWith('image/') && bytes != null) {
      return InteractiveViewer(
          child: Center(
              child: Image.memory(bytes,
                  cacheWidth: 1200,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) =>
                      const Text('此图片格式暂不支持预览，可保存原始文件。'))));
    }
    if (artifact.contentText.isNotEmpty) {
      final text = artifact.contentText;
      return SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(text.length > 120000 ? text.substring(0, 120000) : text,
            style: const TextStyle(height: 1.6)),
        if (text.length > 120000)
          const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('预览已截取前 120,000 字符，可保存完整文件。')),
      ]));
    }
    return const Center(child: Text('此格式可保存到本机后使用相应应用查看。'));
  }
}

class _ArtifactSaveDialog extends StatefulWidget {
  const _ArtifactSaveDialog({required this.directory, required this.filename});
  final String? directory;
  final String filename;
  @override
  State<_ArtifactSaveDialog> createState() => _ArtifactSaveDialogState();
}

class _ArtifactSaveDialogState extends State<_ArtifactSaveDialog> {
  late final _filename = TextEditingController(text: widget.filename);
  @override
  void dispose() {
    _filename.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('保存企业产物'),
        content: SizedBox(
            width: 500,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('保存到：${widget.directory ?? '请先在设置中授权工作目录'}'),
                  const SizedBox(height: 16),
                  TextField(
                      controller: _filename,
                      decoration:
                          const InputDecoration(labelText: '目录内的文件名（不覆盖已有文件）')),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: widget.directory == null
                  ? null
                  : () => Navigator.pop(context, _filename.text),
              child: const Text('确认保存')),
        ],
      );
}
