import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';

double ratio(Color foreground, Color background) {
  final lighter = foreground.computeLuminance() > background.computeLuminance()
      ? foreground
      : background;
  final darker = identical(lighter, foreground) ? background : foreground;
  return (lighter.computeLuminance() + 0.05) /
      (darker.computeLuminance() + 0.05);
}

void main() {
  test('浅色与深色关键边界达到 3:1，元信息文字达到 4.5:1', () {
    final light = DesktopTheme.create(Brightness.light).colorScheme;
    final dark = DesktopTheme.create(Brightness.dark).colorScheme;
    expect(ratio(light.outline, light.surface), greaterThanOrEqualTo(3));
    expect(ratio(dark.outline, dark.surface), greaterThanOrEqualTo(3));
    expect(
      ratio(dark.onSurfaceVariant, dark.surface),
      greaterThanOrEqualTo(4.5),
    );
  });
}
