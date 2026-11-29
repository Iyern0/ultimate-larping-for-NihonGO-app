import 'package:flutter/material.dart';

import 'ui/tokens.dart';

/// Koe palette — sumi ink, washi paper, one vermilion accent.
/// Colour carries meaning here: vermilion = act now, matcha = good,
/// amber = needs work, indigo = information only.
abstract final class KoeColor {
  const KoeColor._();

  // Dark (default)
  static const ink = Color(0xFF0E0E10);
  static const inkRaised = Color(0xFF17171B);
  static const inkHigh = Color(0xFF212127);
  static const line = Color(0xFF2E2E36);
  static const paper = Color(0xFFF3F0EA);
  static const paperMuted = Color(0xFFA8A29A);

  // Light
  static const washi = Color(0xFFFAF8F4);
  static const washiRaised = Color(0xFFFFFFFF);
  static const washiLine = Color(0xFFE4DFD6);
  static const sumi = Color(0xFF14140F);
  static const sumiMuted = Color(0xFF6B665E);

  // Accents (same in both themes, slightly deepened for light)
  static const vermilion = Color(0xFFE0563E);
  static const matcha = Color(0xFF7FB069);
  static const indigo = Color(0xFF6C8AC7);
  static const amber = Color(0xFFD9A441);
}

ThemeData buildKoeTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;

  final bg = isDark ? KoeColor.ink : KoeColor.washi;
  final raised = isDark ? KoeColor.inkRaised : KoeColor.washiRaised;
  final high = isDark ? KoeColor.inkHigh : const Color(0xFFF1EDE5);
  final line = isDark ? KoeColor.line : KoeColor.washiLine;
  final text = isDark ? KoeColor.paper : KoeColor.sumi;
  final muted = isDark ? KoeColor.paperMuted : KoeColor.sumiMuted;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: KoeColor.vermilion,
    onPrimary: const Color(0xFFFFFFFF),
    secondary: KoeColor.matcha,
    onSecondary: const Color(0xFF10140E),
    error: const Color(0xFFD9534F),
    onError: const Color(0xFFFFFFFF),
    surface: bg,
    onSurface: text,
    surfaceContainerLow: raised,
    surfaceContainerHigh: high,
    surfaceContainerHighest: high,
    onSurfaceVariant: muted,
    outline: line,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
  );

  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.5,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
    cardTheme: CardThemeData(
      color: raised,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.card),
        side: BorderSide(color: line),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.card),
        side: BorderSide(color: line),
      ),
      titleTextStyle: KoeType.title.copyWith(color: text),
      contentTextStyle: KoeType.body.copyWith(color: muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: raised,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(KoeRadius.card)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: high.withValues(alpha: 0.55),
      labelStyle: TextStyle(color: muted, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        borderSide: const BorderSide(color: KoeColor.vermilion, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: raised,
      indicatorColor: KoeColor.vermilion.withValues(alpha: 0.16),
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? KoeColor.vermilion
              : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: states.contains(WidgetState.selected)
              ? KoeColor.vermilion
              : muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KoeColor.vermilion,
        foregroundColor: const Color(0xFFFFFFFF),
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoeRadius.field),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        minimumSize: const Size(48, 48),
        side: BorderSide(color: line),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoeRadius.field),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: muted,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KoeRadius.field),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: high,
      side: BorderSide(color: line),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.chip),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: high,
      contentTextStyle: TextStyle(color: text, fontSize: 13),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: line),
      ),
    ),
  );
}
