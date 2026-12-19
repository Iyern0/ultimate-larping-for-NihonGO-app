import 'package:flutter/material.dart';

/// Spacing scale. Nothing outside this file may invent a gap.
abstract final class KoeSpace {
  const KoeSpace._();

  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s24 = 24.0;
  static const s32 = 32.0;
}

/// Corner radii. Cards are the primary surface, fields live inside them,
/// and chips remain full pills.
abstract final class KoeRadius {
  const KoeRadius._();

  static const card = 16.0;
  static const field = 12.0;
  static const chip = 999.0;
}

/// Type scale blending editorial serif titles (`Fraunces`), geometric sans UI
/// (`PlusJakartaSans`), and crisp system CJK glyph rendering for Japanese study.
abstract final class KoeType {
  const KoeType._();

  static const fontDisplay = 'Fraunces';
  static const fontSans = 'PlusJakartaSans';

  /// System font fallback kept intentionally on display Japanese characters so
  /// kanji and kana render at native stroke weight without Latin serif clash.
  static const display = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w400,
    height: 1.15,
    letterSpacing: -1,
  );

  static const pageTitle = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 26,
    fontWeight: FontWeight.w600,
    height: 1.15,
    letterSpacing: -0.5,
  );

  static const hero = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.7,
  );

  static const title = TextStyle(
    fontFamily: fontSans,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.2,
  );

  static const body = TextStyle(
    fontFamily: fontSans,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// 11 px uppercase, widely tracked — always used through [label].
  static const _label = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: 1.0,
  );

  static const number = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Uppercase label without the caller remembering to upper-case the string.
  static TextStyle label(Color color) =>
      _label.copyWith(color: color, wordSpacing: 0.6);
}

/// Surface decoration shared by cards and blocks: a 1 px border, no shadow.
BoxDecoration koeSurface(
  Color background,
  Color line, {
  double radius = KoeRadius.card,
}) {
  return BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: line, width: 1),
  );
}

/// Crisp tonal card with soft directional paper shadow in Light mode and a
/// restrained ink border in Dark mode.
BoxDecoration koeElevatedSurface(
  Brightness brightness,
  Color background,
  Color line, {
  double radius = KoeRadius.card,
}) {
  final isDark = brightness == Brightness.dark;
  return BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: isDark ? line : line.withValues(alpha: 0.85),
      width: 1,
    ),
    boxShadow: isDark
        ? null
        : const [
            BoxShadow(
              offset: Offset(0, 4),
              blurRadius: 14,
              color: Color(0x0E0E2326),
            ),
          ],
  );
}

/// Directional atmospheric teal-ink surface reserved for focal hero panels.
BoxDecoration koeHeroSurface(
  Brightness brightness,
  ColorScheme scheme, {
  double radius = KoeRadius.card,
}) {
  final isDark = brightness == Brightness.dark;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [
              const Color(0xFF132D33),
              scheme.surfaceContainerLow,
            ]
          : [
              const Color(0xFFFFFFFF),
              const Color(0xFFE7F4F2),
            ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: scheme.primary.withValues(alpha: isDark ? 0.5 : 0.38),
      width: 1.2,
    ),
    boxShadow: [
      BoxShadow(
        offset: const Offset(0, 6),
        blurRadius: 18,
        color: isDark
            ? Colors.black.withValues(alpha: 0.28)
            : scheme.primary.withValues(alpha: 0.12),
      ),
    ],
  );
}
