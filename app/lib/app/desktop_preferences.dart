import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 桌面界面偏好只保存在本机，由应用根节点持有。
class DesktopPreferences extends ChangeNotifier {
  static const textScales = [0.9, 1.0, 1.15, 1.3];
  static const _prefix = 'schemaplex.desktop.ui.';
  static const _defaults = <String, Object>{
    'themeMode': 'system',
    'textScale': 1.0,
    'sendWithEnter': true,
    'showSuggestions': true,
    'showGitActions': true,
    'sidebarWidth': 258.0,
    'sidebarCollapsed': false,
    'projectsExpanded': true,
    'recentExpanded': true,
  };

  final _values = Map<String, Object>.of(_defaults);
  late final Future<void> ready = _restore();
  Future<void> _pending = Future.value();
  bool _disposed = false;

  static DesktopPreferences of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DesktopPreferenceScope>()
          ?.notifier ??
      DesktopPreferences();

  ThemeMode get themeMode =>
      ThemeMode.values.firstWhere((value) => value.name == _values['themeMode'],
          orElse: () => ThemeMode.system);
  double get textScale => _values['textScale'] as double;
  bool get sendWithEnter => _values['sendWithEnter'] as bool;
  bool get showSuggestions => _values['showSuggestions'] as bool;
  bool get showGitActions => _values['showGitActions'] as bool;
  double get sidebarWidth => _values['sidebarWidth'] as double;
  bool get sidebarCollapsed => _values['sidebarCollapsed'] as bool;
  bool get projectsExpanded => _values['projectsExpanded'] as bool;
  bool get recentExpanded => _values['recentExpanded'] as bool;

  Future<void> _restore() async {
    try {
      final store = await SharedPreferences.getInstance();
      for (final entry in _defaults.entries) {
        final saved = store.get('$_prefix${entry.key}');
        if (saved is bool && entry.value is bool ||
            saved is String && entry.key == 'themeMode' ||
            saved is double &&
                entry.key == 'textScale' &&
                textScales.contains(saved) ||
            saved is double &&
                entry.key == 'sidebarWidth' &&
                saved >= 240 &&
                saved <= 320) {
          _values[entry.key] = saved!;
        }
      }
      if (!_disposed) notifyListeners();
    } on MissingPluginException {
      // 无平台存储的预览使用应用默认设置。
    } on PlatformException {
      // 存储暂时不可读时仍允许打开工作区，下次修改会再次访问存储。
    }
  }

  Future<void> setThemeMode(ThemeMode value) => _set('themeMode', value.name);
  Future<void> setTextScale(double value) {
    if (!textScales.contains(value)) {
      throw ArgumentError.value(value, 'value', '请选择可用的显示字号。');
    }
    return _set('textScale', value);
  }

  Future<void> setSendWithEnter(bool value) => _set('sendWithEnter', value);
  Future<void> setShowSuggestions(bool value) => _set('showSuggestions', value);
  Future<void> setShowGitActions(bool value) => _set('showGitActions', value);
  Future<void> setSidebarWidth(double value) {
    if (!value.isFinite || value < 240 || value > 320) {
      throw ArgumentError.value(value, 'value', '侧栏宽度必须在 240 到 320 之间。');
    }
    return _set('sidebarWidth', value);
  }

  Future<void> setSidebarCollapsed(bool value) =>
      _set('sidebarCollapsed', value);
  Future<void> setProjectsExpanded(bool value) =>
      _set('projectsExpanded', value);
  Future<void> setRecentExpanded(bool value) => _set('recentExpanded', value);

  Future<void> _set(String key, Object value) {
    // 等待恢复并按交互顺序写入，最后一次选择在重新启动后仍然生效。
    final operation = _pending.then((_) async {
      await ready;
      if (_values[key] == value) return;
      final store = await SharedPreferences.getInstance();
      final fullKey = '$_prefix$key';
      final saved = switch (value) {
        bool() => await store.setBool(fullKey, value),
        double() => await store.setDouble(fullKey, value),
        String() => await store.setString(fullKey, value),
        _ => throw StateError('未知设置类型'),
      };
      if (!saved) {
        await store.reload();
        throw StateError('无法保存桌面设置，请重试。');
      }
      _values[key] = value;
      if (!_disposed) notifyListeners();
    });
    _pending = operation.catchError((Object _) {});
    return operation;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class DesktopPreferenceScope extends InheritedNotifier<DesktopPreferences> {
  const DesktopPreferenceScope({
    super.key,
    required DesktopPreferences preferences,
    required super.child,
  }) : super(notifier: preferences);
}
