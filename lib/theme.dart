import 'package:flutter/material.dart';

import 'data/database.dart';
import 'services/fsrs.dart';
import 'ui/tokens.dart';

/// Persisted dark/light mode state (`Midnight Mist` vs `Soft Calm Daylight`).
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

/// Koe Calm Palette — Soft Calm Daylight & Midnight Mist with Peach/Mint warmth.
abstract final class KoeColor {
  const KoeColor._();

  // Midnight Mist (soft dark)
  static const oceanBg = Color(0xFF0E171A);
  static const oceanCard = Color(0xFF162429);
  static const oceanHigh = Color(0xFF1E3138);
  static const oceanLine = Color(0xFF253B43);
  static const oceanTeal = Color(0xFF4FD1C5);
  static const oceanOnTeal = Color(0xFF072926);
  static const oceanSoft = Color(0xFF8CEAE1);
  static const oceanText = Color(0xFFF0F7F6);
  static const oceanMuted = Color(0xFF93AEB3);

  // Soft Calm Daylight (soft light)
  static const mistBg = Color(0xFFF5F8F7);
  static const mistCard = Color(0xFFFFFFFF);
  static const mistHigh = Color(0xFFE8F3F1);
  static const mistLine = Color(0xFFDCEAE7);
  static const mistTeal = Color(0xFF239E92);
  static const mistOnTeal = Color(0xFFFFFFFF);
  static const mistSoft = Color(0xFF1A7D73);
  static const mistText = Color(0xFF183033);
  static const mistMuted = Color(0xFF637F82);

  static Color softHighlight(Brightness b) =>
      b == Brightness.dark ? oceanSoft : mistSoft;

  /// Soft pastel peach-coral for streaks, live recording, and warm stamps.
  static Color vermilion(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF29A7E) : const Color(0xFFD97254);

  /// Warm soft honey counterpoint for grammar & builder highlights.
  static Color gold(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF0C674) : const Color(0xFFC99438);

  static Color success(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF5EEAD4) : const Color(0xFF159B78);

  static Color warning(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF6C267) : const Color(0xFFD4882A);

  static Color danger(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFF47A8F) : const Color(0xFFD84560);

  static Color info(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF67C9F7) : const Color(0xFF1D89C4);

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
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontFamily: KoeType.fontDisplay,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontFamily: KoeType.fontDisplay,
            fontWeight: FontWeight.w700,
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
        side: isDark
            ? BorderSide(color: line.withValues(alpha: 0.4))
            : BorderSide.none,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: line.withValues(alpha: 0.55),
      thickness: 1,
      space: 1,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.card),
        side: isDark
            ? BorderSide(color: line.withValues(alpha: 0.45))
            : BorderSide.none,
      ),
      titleTextStyle: KoeType.title.copyWith(color: text),
      contentTextStyle: KoeType.body.copyWith(color: muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: raised,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(KoeRadius.card + 4)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? high : raised,
      labelStyle: TextStyle(color: muted, fontSize: 14),
      hintStyle: TextStyle(color: muted, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        borderSide: isDark
            ? BorderSide(color: line.withValues(alpha: 0.4))
            : BorderSide(color: line.withValues(alpha: 0.6)),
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
            return BorderSide(color: primary.withValues(alpha: 0.45));
          }
          return BorderSide(color: line.withValues(alpha: 0.45));
        }),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KoeRadius.chip),
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          KoeType.number.copyWith(fontSize: 12),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(
          fontFamily: KoeType.fontDisplay,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: high.withValues(alpha: isDark ? 0.45 : 0.65),
        foregroundColor: text,
        minimumSize: const Size(48, 48),
        side: BorderSide(color: line.withValues(alpha: 0.5)),
        textStyle: const TextStyle(
          fontFamily: KoeType.fontSans,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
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
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: isDark ? high : raised,
      selectedColor: primary.withValues(alpha: isDark ? 0.24 : 0.15),
      side: BorderSide(color: line.withValues(alpha: 0.45)),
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
      backgroundColor: isDark ? high : text,
      contentTextStyle: TextStyle(
        fontFamily: KoeType.fontSans,
        color: isDark ? text : raised,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
  );
}
