import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../enterprise/server_api.dart';
import 'employee_api.dart';

class EmployeeProjectPaths {
  EmployeeProjectPaths(this._api);

  final ServerApi _api;

  String? _key(String projectId) {
    final session = _api.session;
    if (session == null || projectId.isEmpty) return null;
    final scope = jsonEncode([
      _api.baseUrl.toString(),
      session.tenantId,
      session.userId,
      projectId,
    ]);
    return 'employee-project-directory.${base64Url.encode(utf8.encode(scope))}';
  }

  Future<String?> read(String projectId) async {
    final key = _key(projectId);
    if (key == null) return null;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(key);
  }

  Future<void> write(String projectId, String? directory) async {
    final key = _key(projectId);
    if (key == null) throw StateError('请重新连接后保存本机项目目录。');
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getString(key) == directory) return;
    final saved = directory == null
        ? await preferences.remove(key)
        : await preferences.setString(key, directory);
    if (!saved) {
      await preferences.reload();
      throw StateError('无法保存本机项目目录，请重试。');
    }
  }
}

Future<String> resolveEmployeeProjectDirectory(String path) async {
  final directory = Directory(path);
  if (!directory.isAbsolute || !await directory.exists()) {
    throw const FileSystemException('目录已不可用，请重新选择。');
  }
  return directory.resolveSymbolicLinks();
}

class EmployeeProjectFormResult {
  const EmployeeProjectFormResult({
    required this.metadata,
    required this.directory,
  });

  final Json metadata;
  final String? directory;
}

typedef EmployeeDirectoryPicker = Future<String?> Function({
  String? initialDirectory,
  String? confirmButtonText,
});

Future<EmployeeProjectFormResult?> showEmployeeProjectForm(
  BuildContext context, {
  Json? project,
  String? directory,
  bool importing = false,
  EmployeeDirectoryPicker pickDirectory = getDirectoryPath,
}) =>
    showDialog<EmployeeProjectFormResult>(
      context: context,
      builder: (context) => _EmployeeProjectForm(
        project: project,
        directory: directory,
        importing: importing,
        pickDirectory: pickDirectory,
      ),
    );

class _EmployeeProjectForm extends StatefulWidget {
  const _EmployeeProjectForm({
    required this.project,
    required this.directory,
    required this.importing,
    required this.pickDirectory,
  });

  final Json? project;
  final String? directory;
  final bool importing;
  final EmployeeDirectoryPicker pickDirectory;

  @override
  State<_EmployeeProjectForm> createState() => _EmployeeProjectFormState();
}

class _EmployeeProjectFormState extends State<_EmployeeProjectForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: '${widget.project?['name'] ?? ''}',
  );
  late final _description = TextEditingController(
    text: '${widget.project?['description'] ?? ''}',
  );
  late String? _directory = widget.directory;
  String? _suggestedName, _directoryError;
  bool _picking = false, _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _picking = true);
    try {
      final path = await widget.pickDirectory(
        initialDirectory: _directory,
        confirmButtonText: '选择此目录',
      );
      if (path == null || !mounted) return;
      final directory = await resolveEmployeeProjectDirectory(path);
      if (!mounted) return;
      final segments = Directory(path).uri.pathSegments;
      final name = segments.where((segment) => segment.isNotEmpty).lastOrNull;
      if (widget.project == null &&
          (_name.text.trim().isEmpty || _name.text == _suggestedName)) {
        _suggestedName = name;
        if (name != null) _name.text = name;
      }
      setState(() {
        _directory = directory;
        _directoryError = null;
      });
    } on FileSystemException catch (error) {
      if (mounted) setState(() => _directoryError = error.message);
    } catch (_) {
      if (mounted) setState(() => _directoryError = '无法打开目录选择器，请重试。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (widget.importing && _directory == null) {
      setState(() => _directoryError = '请选择要导入的本机目录。');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final directory = _directory;
      final resolved = directory == null
          ? null
          : await resolveEmployeeProjectDirectory(directory);
      if (!mounted) return;
      Navigator.pop(
        context,
        EmployeeProjectFormResult(
          metadata: {
            'name': _name.text.trim(),
            'description': _description.text.trim(),
          },
          directory: resolved,
        ),
      );
    } on FileSystemException catch (error) {
      if (mounted) setState(() => _directoryError = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _directoryFields(ThemeData theme, bool busy) {
    final directory = _directory;
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: widget.importing ? '本机目录' : '本机目录（选填）',
            prefixIcon: const Icon(Icons.folder_outlined, size: 19),
            errorText: _directoryError,
          ),
          child: Tooltip(
            message: directory ?? '',
            child: Text(
              directory ?? '尚未选择目录',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: directory == null ? colors.onSurfaceVariant : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: busy ? null : _pick,
              icon: const Icon(Icons.folder_open_outlined, size: 17),
              label: Text(directory == null ? '选择目录…' : '更换目录…'),
            ),
            if (directory != null && !widget.importing)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                          _directory = null;
                          _directoryError = null;
                        }),
                child: const Text('清除目录'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text('目录仅保存在此设备。任务使用本机工具时仍需授权。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final editing = widget.project != null;
    final busy = _picking || _saving;
    final directoryFields = _directoryFields(theme, busy);
    return AlertDialog(
      scrollable: true,
      title: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                widget.importing ? Icons.folder_open : Icons.folder_outlined,
                color: colors.onPrimaryContainer,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(editing
                ? '编辑项目'
                : widget.importing
                    ? '导入本地项目'
                    : '新建项目'),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.importing) ...[
                Text('选择已有目录，创建与此目录关联的企业项目。', style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                directoryFields,
                const SizedBox(height: 20),
              ],
              TextFormField(
                controller: _name,
                autofocus: !widget.importing,
                enabled: !busy,
                decoration:
                    const InputDecoration(labelText: '名称', counterText: ''),
                maxLength: 160,
                validator: (value) {
                  final name = value?.trim() ?? '';
                  if (name.isEmpty) return '请输入名称';
                  if (name.length > 160) return '项目名称最多 160 个字符';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _description,
                enabled: !busy,
                decoration:
                    const InputDecoration(labelText: '说明（选填）', counterText: ''),
                maxLength: 4000,
                maxLines: 2,
              ),
              if (!widget.importing) ...[
                const SizedBox(height: 14),
                directoryFields,
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(editing ? '保存' : (widget.importing ? '导入项目' : '创建项目')),
        ),
      ],
    );
  }
}
