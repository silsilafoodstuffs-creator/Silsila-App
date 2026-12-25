import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silsila_app/core/app_theme.dart';

void main() {
  test('Silsila resolves to the original bright glossy palette', () {
    final theme = SilsilaThemeController.resolve(
      ThemeData(useMaterial3: true),
    );

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF5EFFB));
    expect(theme.colorScheme.primary, const Color(0xFF3E007D));
    expect(theme.cardTheme.color, Colors.white);
    expect(theme.textTheme.displayLarge?.fontFamily, 'Tajawal');
    expect(theme.appBarTheme.titleTextStyle?.fontFamily, 'Tajawal');
  });

  test('dark-mode requests cannot switch the Silsila theme to dark', () async {
    await SilsilaThemeController.selectDark(true);

    expect(SilsilaThemeController.mode.value, ThemeMode.light);
    expect(SilsilaThemeController.preset.value, 'glossy');
  });

  test('dark preset requests resolve back to glossy', () async {
    await SilsilaThemeController.selectPreset('dark');

    expect(SilsilaThemeController.preset.value, 'glossy');
    expect(
      SilsilaThemeController.resolve(ThemeData(useMaterial3: true)).brightness,
      Brightness.light,
    );
  });

  test('stale classic preset values cannot restore the old appearance', () {
    SilsilaThemeController.preset.value = 'classic';

    final theme = SilsilaThemeController.resolve(
      ThemeData(useMaterial3: true),
    );

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF5EFFB));
    expect(theme.colorScheme.primary, const Color(0xFF3E007D));
  });
}
