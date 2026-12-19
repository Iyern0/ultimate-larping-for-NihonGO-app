import 'package:flutter/material.dart';

import 'data/database.dart';
import 'services/fsrs.dart';
import 'ui/tokens.dart';

/// Persisted dark/light mode state for the entire app (`Deep Ocean Dark` vs
/// `Washi Mist Light`).
final ValueNotifier<ThemeMode> koeThemeMode = ValueNotifier(ThemeMode.dark);

Future<void> loadSavedThemeMode() async {
  try {
    final saved = await AppDatabase.instance.getSetting('theme_mode');
    if (saved == 'light') {
      koeThemeMode.value = ThemeMode.light;
    } else if (saved == 'dark') {
      koeThemeMode.value = ThemeMode.dark;
    }
  } catch (_) {
    // Keep default dark theme if database is unavailable.
  }
}

Future<void> toggleThemeMode() async {
  final next = koeThemeMode.value == ThemeMode.dark
      ? ThemeMode.light
      : ThemeMode.dark;
  koeThemeMode.value = next;
  try {
    await AppDatabase.instance.setSetting(
      'theme_mode',
      next == ThemeMode.light ? 'light' : 'dark',
    );
  } catch (_) {}
}

/// Koe Studio Palette — Deep Ocean Ink & Washi Mist with Vermilion Seal accent.
abstract final class KoeColor {
  const KoeColor._();

  // Deep Ocean Dark (default)
  static const oceanBg = Color(0xFF071214);
  static const oceanCard = Color(0xFF0F1E23);
  static const oceanHigh = Color(0xFF162B31);
  static const oceanLine = Color(0xFF1F3942);
  static const oceanTeal = Color(0xFF19C4B0);
  static const oceanOnTeal = Color(0xFF042624);
  static const oceanSoft = Color(0xFF67F0DF);
  static const oceanText = Color(0xFFEDF7F6);
  static const oceanMuted = Color(0xFF8AA4AA);

  // Washi Mist Light
  static const mistBg = Color(0xFFF4F7F5);
  static const mistCard = Color(0xFFFFFFFF);
  static const mistHigh = Color(0xFFE4EFEF);
  static const mistLine = Color(0xFFCBDCD9);
  static const mistTeal = Color(0xFF0B8A7E);
  static const mistOnTeal = Color(0xFFFFFFFF);
  static const mistSoft = Color(0xFF0A6E65);
  static const mistText = Color(0xFF0E2326);
  static const mistMuted = Color(0xFF526D70);

  static Color softHighlight(Brightness b) =>
      b == Brightness.dark ? oceanSoft : mistSoft;

  /// Japanese vermilion seal (`Shu-iro`) for streaks, live recording, and stamps.
  static Color vermilion(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF06449) : const Color(0xFFD1432C);

  /// Warm amber-gold counterpoint for grammar builders & highlights.
  static Color gold(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF2B84B) : const Color(0xFFC4841D);

  static Color success(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF34D399) : const Color(0xFF059669);

  static Color warning(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);

  static Color danger(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF43F5E) : const Color(0xFFE11D48);

  static Color info(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

  static Color forGrade(Brightness b, FsrsGrade grade) => switch (grade) {
        FsrsGrade.again => danger(b),
        FsrsGrade.hard => warning(b),
        FsrsGrade.good => b == Brightness.dark ? oceanTeal : mistTeal,
        FsrsGrade.easy => info(b),
      };
}

ThemeData buildKoeTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;

  final bg = isDark ? KoeColor.oceanBg : KoeColor.mistBg;
  final raised = isDark ? KoeColor.oceanCard : KoeColor.mistCard;
  final high = isDark ? KoeColor.oceanHigh : KoeColor.mistHigh;
  final line = isDark ? KoeColor.oceanLine : KoeColor.mistLine;
  final primary = isDark ? KoeColor.oceanTeal : KoeColor.mistTeal;
  final onPrimary = isDark ? KoeColor.oceanOnTeal : KoeColor.mistOnTeal;
  final soft = KoeColor.softHighlight(brightness);
  final text = isDark ? KoeColor.oceanText : KoeColor.mistText;
  final muted = isDark ? KoeColor.oceanMuted : KoeColor.mistMuted;
  final danger = KoeColor.danger(brightness);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    secondary: soft,
    onSecondary: onPrimary,
    error: danger,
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
    fontFamily: KoeType.fontSans,
  );

  return base.copyWith(
    textTheme: base.textTheme
        .apply(
          bodyColor: text,
          displayColor: text,
          fontFamily: KoeType.fontSans,
        )
        .copyWith(
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontFamily: KoeType.fontDisplay,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.5,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontFamily: KoeType.fontDisplay,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.48),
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
        side: BorderSide(color: isDark ? line : line.withValues(alpha: 0.85)),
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
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(KoeRadius.card)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: high.withValues(alpha: 0.65),
      labelStyle: TextStyle(color: muted, fontSize: 14),
      hintStyle: TextStyle(color: muted, fontSize: 14),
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
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary.withValues(alpha: isDark ? 0.22 : 0.14);
          }
          return raised;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return soft;
          }
          return muted;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return BorderSide(color: primary.withValues(alpha: 0.6));
          }
          return BorderSide(color: line);
        }),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KoeRadius.field),
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          KoeType.number.copyWith(fontSize: 12),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: raised,
      indicatorColor: primary.withValues(alpha: isDark ? 0.18 : 0.14),
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? primary : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: KoeType.fontSans,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: states.contains(WidgetState.selected) ? primary : muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(
          fontFamily: KoeType.fontSans,
          fontSize: 15,
          fontWeight: FontWeight.w700,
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
          fontFamily: KoeType.fontSans,
          fontSize: 14,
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
          fontFamily: KoeType.fontSans,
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
      selectedColor: primary.withValues(alpha: isDark ? 0.22 : 0.16),
      side: BorderSide(color: line),
      labelStyle: TextStyle(
        fontFamily: KoeType.fontSans,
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
      contentTextStyle: TextStyle(
        fontFamily: KoeType.fontSans,
        color: text,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: line),
      ),
    ),
  );
}
