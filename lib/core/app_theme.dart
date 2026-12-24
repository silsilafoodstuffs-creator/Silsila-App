import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const purple = Color(0xFF3E007D);
const orange = Color(0xFFFFA015);
const pink = Color(0xFFFF27C3);

const silsilaCanvas = Color(0xFFF5EFFB);
const silsilaInk = Color(0xFF282333);
const silsilaMuted = Color(0xFF777180);
const silsilaBorder = Color(0xFFE8E1EF);

class SilsilaTheme {
  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: purple,
      brightness: Brightness.light,
      primary: purple,
      secondary: orange,
      tertiary: pink,
      surface: Colors.white,
      surfaceTint: Colors.transparent,
      error: const Color(0xFFB3261E),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Tajawal',
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: silsilaCanvas,
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: const BorderSide(color: purple, width: 1.6),
        checkColor: WidgetStateProperty.all(Colors.white),
        fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return purple;
          if (states.contains(WidgetState.disabled)) return const Color(0xFFE8E1EF);
          return Colors.white;
        }),
        splashRadius: 20,
        visualDensity: VisualDensity.standard,
      ),
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
      hoverColor: purple.withValues(alpha: .05),
      splashColor: orange.withValues(alpha: .14),
      highlightColor: purple.withValues(alpha: .06),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          animationDuration: const Duration(milliseconds: 180),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) return purple.withValues(alpha: .08);
            if (states.contains(WidgetState.pressed)) return orange.withValues(alpha: .18);
            return null;
          }),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),

      // AppBar
      appBarTheme: const AppBarTheme(
        backgroundColor: purple,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 4,
        shadowColor: Color(0x66FF27C3),
        scrolledUnderElevation: 3,
        iconTheme: IconThemeData(
          color: Colors.white,
          size: 24,
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Kufam',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),

      // Typography
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: 'Kufam',
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        displayMedium: TextStyle(
          fontFamily: 'Kufam',
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        displaySmall: TextStyle(
          fontFamily: 'Kufam',
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        headlineLarge: TextStyle(
          fontFamily: 'Kufam',
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'Kufam',
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        headlineSmall: TextStyle(
          fontFamily: 'Kufam',
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        titleLarge: TextStyle(
          fontFamily: 'Kufam',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        titleMedium: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: silsilaInk,
        ),
        titleSmall: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: silsilaInk,
        ),
        bodyLarge: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 16,
          color: silsilaInk,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 14,
          color: silsilaInk,
        ),
        bodySmall: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 12,
          color: silsilaMuted,
        ),
        labelLarge: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
        labelMedium: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 11,
        ),
      ),

      // Text fields
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(purple),
        headingTextStyle: const TextStyle(
          fontFamily: 'Tajawal', color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900,
        ),
        dataTextStyle: const TextStyle(
          fontFamily: 'Tajawal', color: silsilaInk, fontSize: 12, fontWeight: FontWeight.w600,
        ),
        dataRowMinHeight: 36,
        dataRowMaxHeight: 36,
        headingRowHeight: 38,
        columnSpacing: 2,
        horizontalMargin: 2,
        dividerThickness: .8,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFDCD2E7)),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        constraints: const BoxConstraints(minHeight: 32, maxHeight: 32),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 3,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'Tajawal',
          color: silsilaMuted,
          fontSize: 14,
        ),
        labelStyle: const TextStyle(
          fontFamily: 'Tajawal',
          color: silsilaMuted,
        ),
        prefixIconColor: purple,
        suffixIconColor: silsilaMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: silsilaBorder,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: silsilaBorder,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: pink,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: Color(0xFFB3261E),
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: Color(0xFFB3261E),
            width: 1.8,
          ),
        ),
      ),

      // Cards
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 5,
        shadowColor: Color(0x44FF27C3),
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(
          horizontal: 0,
          vertical: 4,
        ),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(
            color: Color(0xFFF0EBF4),
          ),
        ),
      ),

      // Primary buttons
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          animationDuration: Duration(milliseconds: 180),
          overlayColor: Color(0x22FFA015),
          disabledBackgroundColor: const Color(0xFFE3DCEB),
          disabledForegroundColor: silsilaMuted,
          elevation: 5,
          shadowColor: Color(0x66FF27C3),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 13,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          elevation: 2,
          shadowColor: Color(0x55FF27C3),
          animationDuration: Duration(milliseconds: 180),
          overlayColor: Color(0x22FFA015),
          disabledBackgroundColor: const Color(0xFFE3DCEB),
          disabledForegroundColor: silsilaMuted,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 13,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: purple,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),
          side: const BorderSide(
            color: purple,
            width: 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: purple,
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          textStyle: const TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      // Dialogs
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Color(0x33FF27C3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'Kufam',
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: silsilaInk,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 15,
          color: silsilaInk,
        ),
      ),

      // Bottom sheets
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        modalBackgroundColor: Colors.white,
      ),

      // Navigation
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: pink.withValues(alpha: 0.18),
        elevation: 5,
        shadowColor: pink.withValues(alpha: .18),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) {
            final selected = states.contains(
              WidgetState.selected,
            );

            return TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 12,
              fontWeight:
                  selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? purple : silsilaMuted,
            );
          },
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) {
            final selected = states.contains(
              WidgetState.selected,
            );

            return IconThemeData(
              color: selected ? purple : silsilaMuted,
              size: 23,
            );
          },
        ),
      ),

      // Chips
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: purple.withValues(alpha: 0.12),
        disabledColor: const Color(0xFFF0EDF3),
        secondarySelectedColor: orange.withValues(alpha: 0.18),
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 5,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(
            color: silsilaBorder,
          ),
        ),
        labelStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 13,
          color: silsilaInk,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 13,
          color: purple,
        ),
      ),

      // Selection controls use the circular checkbox theme defined above.

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? purple
              : silsilaMuted,
        ),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : silsilaMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? purple
              : const Color(0xFFE6E0EA),
        ),
      ),

      // Dividers and icons
      dividerTheme: const DividerThemeData(
        color: silsilaBorder,
        thickness: 1,
        space: 1,
      ),

      iconTheme: const IconThemeData(
        color: purple,
        size: 22,
      ),

      // Feedback
      snackBarTheme: SnackBarThemeData(
        backgroundColor: silsilaInk,
        contentTextStyle: const TextStyle(
          fontFamily: 'Tajawal',
          color: Colors.white,
          fontSize: 14,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: purple,
        linearTrackColor: Color(0xFFE9E1F0),
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: silsilaInk,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          color: Colors.white,
          fontSize: 12,
        ),
      ),

      listTileTheme: const ListTileThemeData(
        iconColor: purple,
        textColor: silsilaInk,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 3,
        ),
      ),
    );
  }
}

/// Theme presets shared by the customer app and ERP.
class SilsilaThemePresets {
  static ThemeData glossy(ThemeData base) => base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: purple, secondary: orange, tertiary: pink,
      surface: Colors.white, surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: const Color(0xFFF5EFFB),
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: purple, foregroundColor: Colors.white,
      elevation: 7, shadowColor: pink.withValues(alpha: .55),
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: (base.cardTheme as CardThemeData).copyWith(
      color: Colors.white, elevation: 7,
      shadowColor: pink.withValues(alpha: .30),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: pink.withValues(alpha: .22), width: 1),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
      backgroundColor: purple, foregroundColor: Colors.white,
      elevation: 7, shadowColor: pink.withValues(alpha: .65),
      overlayColor: orange.withValues(alpha: .22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    )),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: purple, foregroundColor: Colors.white,
      elevation: 5, shadowColor: pink.withValues(alpha: .55),
      overlayColor: orange.withValues(alpha: .22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    )),
  );

  static ThemeData dark(ThemeData base) => base.copyWith(
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: purple, brightness: Brightness.dark,
      primary: const Color(0xFFBD8BFF), secondary: orange,
      tertiary: pink, surface: const Color(0xFF21152E),
    ),
    scaffoldBackgroundColor: const Color(0xFF130D1C),
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: const Color(0xFF21152E),
      foregroundColor: Colors.white,
      shadowColor: pink.withValues(alpha: .35),
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF21152E), elevation: 5,
      shadowColor: pink.withValues(alpha: .25),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFBD8BFF).withValues(alpha: .22)),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: const Color(0xFF21152E),
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true, fillColor: const Color(0xFF2B2038),
    ),
  );
}

/// Lightweight persisted selector; policy values remain the source of truth,
/// while this notifier applies a selection immediately to every Material route.
class SilsilaThemeController {
  static final ValueNotifier<String> preset = ValueNotifier<String>('glossy');
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Silsila ERP uses the original bright identity as its fixed default.
      // Normalize any previously saved dark preset so existing installations recover too.
      preset.value = 'glossy';
      mode.value = ThemeMode.light;
      await prefs.setString('silsila_theme_preset', 'glossy');
      await prefs.setBool('silsila_dark_mode', false);
    } catch (_) {}
  }

  static Future<void> selectPreset(String value) async {
    // Do not allow an old or newly selected dark preset to dim the ERP again.
    preset.value = 'glossy';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('silsila_theme_preset', 'glossy');
      await prefs.setBool('silsila_dark_mode', false);
    } catch (_) {}
  }

  static Future<void> selectDark(bool enabled) async {
    // Keep every installation on the original clear Silsila appearance.
    mode.value = ThemeMode.light;
    preset.value = 'glossy';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('silsila_dark_mode', false);
      await prefs.setString('silsila_theme_preset', 'glossy');
    } catch (_) {}
  }

  static ThemeData resolve(ThemeData base) {
    // Always apply the bright Silsila identity, even if stale code or a
    // previously cached preference attempts to select the classic preset.
    return SilsilaThemePresets.glossy(base);
  }
}
