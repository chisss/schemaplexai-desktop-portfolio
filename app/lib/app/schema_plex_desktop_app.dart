import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:schemaplexai_desktop/app/desktop_preferences.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_screen.dart';

class SchemaPlexDesktopApp extends StatefulWidget {
  const SchemaPlexDesktopApp({
    super.key,
    this.controller,
    this.employeeWorkspace,
  });

  final EnterpriseController? controller;
  final bool? employeeWorkspace;

  @override
  State<SchemaPlexDesktopApp> createState() => _SchemaPlexDesktopAppState();
}

class _SchemaPlexDesktopAppState extends State<SchemaPlexDesktopApp> {
  final _preferences = DesktopPreferences();
  late final _light = DesktopTheme.create(Brightness.light);
  late final _dark = DesktopTheme.create(Brightness.dark);

  @override
  void initState() {
    super.initState();
    unawaited(_preferences.ready);
  }

  @override
  void dispose() {
    _preferences.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DesktopPreferenceScope(
        preferences: _preferences,
        child: Builder(builder: (context) {
          final preferences = DesktopPreferences.of(context);
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'SchemaPlex Desktop',
            theme: _light,
            darkTheme: _dark,
            themeMode: preferences.themeMode,
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final factor = preferences.textScale;
              return MediaQuery(
                data: factor == 1
                    ? media
                    : media.copyWith(
                        textScaler:
                            _DesktopTextScaler(media.textScaler, factor)),
                child: child!,
              );
            },
            home: EnterpriseScreen(
                controller: widget.controller,
                newWorkspace:
                    widget.employeeWorkspace ?? widget.controller == null),
          );
        }),
      );
}

/// 将用户字号叠加到系统无障碍缩放，保留操作系统按字号调整的比例。
class _DesktopTextScaler extends TextScaler {
  const _DesktopTextScaler(this.system, this.factor);
  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _DesktopTextScaler &&
      other.system == system &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(system, factor);
}
