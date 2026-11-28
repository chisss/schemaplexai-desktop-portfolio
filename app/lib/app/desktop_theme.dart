import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

abstract final class DesktopTheme {
  static ThemeData create(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final primary = Color(dark ? 0xFFB1BAFF : 0xFF3E49BC);
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF3E49BC),
      brightness: brightness,
      primary: primary,
      onPrimary: Color(dark ? 0xFF1B2261 : 0xFFFFFFFF),
      primaryContainer: Color(dark ? 0xFF32384F : 0xFFE7EBFF),
      onPrimaryContainer: Color(dark ? 0xFFE2E6FF : 0xFF2D388E),
      surface: Color(dark ? 0xFF24262C : 0xFFFFFFFF),
      onSurface: Color(dark ? 0xFFF1F2F8 : 0xFF202536),
      onSurfaceVariant: Color(dark ? 0xFFB9BECA : 0xFF5C657B),
      // 必要控件边界需达到 WCAG 非文本对比度 3:1。
      outline: Color(dark ? 0xFF8792A6 : 0xFF738099),
      outlineVariant: Color(dark ? 0xFF393C46 : 0xFFE6E9F4),
      surfaceContainerLowest: Color(dark ? 0xFF17191E : 0xFFFFFFFF),
      surfaceContainerLow: Color(dark ? 0xFF1E2025 : 0xFFF3F5FA),
      surfaceContainer: Color(dark ? 0xFF2A2D35 : 0xFFEEF0F8),
      surfaceContainerHigh: Color(dark ? 0xFF30343D : 0xFFE8ECF6),
      surfaceContainerHighest: Color(dark ? 0xFF393E49 : 0xFFE2E7F4),
    );
    final typography = Typography.material2021(
      platform: defaultTargetPlatform,
      colorScheme: scheme,
    );
    final platformText = dark ? typography.white : typography.black;
    final typeface = switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => '.AppleSystemUIFont',
      TargetPlatform.windows => 'Segoe UI',
      _ => platformText.bodyMedium?.fontFamily,
    };
    const fallbacks = [
      'PingFang SC',
      'Microsoft YaHei UI',
      'Noto Sans CJK SC',
      'sans-serif'
    ];
    final text = platformText.merge(_textTheme(scheme)).apply(
          fontFamily: typeface,
          fontFamilyFallback: fallbacks,
        );
    final buttonRadius = BorderRadius.circular(9);
    final buttonShape = RoundedRectangleBorder(borderRadius: buttonRadius);
    final outlinedSide = BorderSide(color: scheme.outline);
    final panelSide = BorderSide(color: scheme.outlineVariant);
    final input = OutlineInputBorder(
      borderRadius: buttonRadius,
      borderSide: outlinedSide,
    );
    final overlay = WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.pressed)) {
        return primary.withValues(alpha: .17);
      }
      if (states.contains(WidgetState.focused)) {
        return primary.withValues(alpha: .14);
      }
      if (states.contains(WidgetState.hovered)) {
        return primary.withValues(alpha: .08);
      }
      return null;
    });
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Color(dark ? 0xFF17191E : 0xFFF9FAFD),
      visualDensity: VisualDensity.standard,
      typography: typography,
      fontFamily: typeface,
      fontFamilyFallback: fallbacks,
      textTheme: text,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: panelSide,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x40121A3A),
        elevation: 12,
        shape: RoundedRectangleBorder(
          side: panelSide,
          borderRadius: BorderRadius.circular(18),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: input,
        enabledBorder: input,
        disabledBorder: input.copyWith(borderSide: panelSide),
        focusedBorder: input.copyWith(
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: input.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: input.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: scheme.onPrimary, width: 1.5)
                : null,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ).copyWith(
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return panelSide;
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: primary, width: 1.5);
            }
            return outlinedSide;
          }),
          overlayColor: overlay,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: buttonShape,
          foregroundColor: scheme.onSurface,
          textStyle: text.labelLarge,
        ).copyWith(overlayColor: overlay),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: buttonShape,
        ).copyWith(overlayColor: overlay),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 7,
        shape: RoundedRectangleBorder(
          side: panelSide,
          borderRadius: BorderRadius.circular(11),
        ),
        textStyle: text.bodyMedium,
      ),
      listTileTheme: ListTileThemeData(
        minLeadingWidth: 22,
        horizontalTitleGap: 10,
        titleTextStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: text.bodySmall,
        selectedTileColor: scheme.surfaceContainerHigh,
        selectedColor: scheme.primary,
        shape: RoundedRectangleBorder(borderRadius: buttonRadius),
      ),
      chipTheme: ChipThemeData(
        side: panelSide,
        shape: RoundedRectangleBorder(borderRadius: buttonRadius),
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.primaryContainer,
        labelStyle: text.labelMedium,
      ),
    );
  }

  static TextTheme _textTheme(ColorScheme scheme) {
    final heading = TextStyle(
      height: 1.30,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      color: scheme.onSurface,
    );
    final body = TextStyle(
      height: scheme.brightness == Brightness.dark ? 1.60 : 1.55,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: scheme.onSurface,
    );
    final label = TextStyle(
      height: 1.35,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      color: scheme.onSurface,
    );
    return TextTheme(
      headlineLarge: heading.copyWith(fontSize: 36),
      headlineMedium: heading.copyWith(fontSize: 30),
      headlineSmall: heading.copyWith(fontSize: 24),
      titleLarge: heading.copyWith(fontSize: 20),
      titleMedium: heading.copyWith(fontSize: 16),
      titleSmall: heading.copyWith(fontSize: 14),
      bodyLarge: body.copyWith(fontSize: 16),
      bodyMedium: body.copyWith(fontSize: 16),
      bodySmall: body.copyWith(fontSize: 13, color: scheme.onSurfaceVariant),
      labelLarge: label.copyWith(fontSize: 14),
      labelMedium: label.copyWith(fontSize: 13),
      labelSmall: label.copyWith(fontSize: 12, color: scheme.onSurfaceVariant),
    );
  }
}
