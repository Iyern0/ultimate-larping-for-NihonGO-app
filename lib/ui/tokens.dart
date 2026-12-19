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

/// Pillowy, approachable corner radii.
abstract final class KoeRadius {
  const KoeRadius._();

  static const card = 22.0;
  static const field = 16.0;
  static const chip = 999.0;
}

/// Type scale blending soft rounded headings (`Nunito`), clean geometric UI
/// (`PlusJakartaSans`), and crisp system CJK glyph rendering for Japanese study.
abstract final class KoeType {
  const KoeType._();

  static const fontDisplay = 'Nunito';
  static const fontSans = 'PlusJakartaSans';

  /// System font fallback kept intentionally on display Japanese characters so
  /// kanji and kana render at native stroke weight.
  static const display = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w400,
    height: 1.15,
    letterSpacing: -0.8,
  );

  static const pageTitle = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 25,
    fontWeight: FontWeight.w700,
    height: 1.18,
    letterSpacing: -0.3,
  );

  static const hero = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    height: 1.18,
    letterSpacing: -0.4,
  );

  static const title = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: -0.1,
  );

  static const body = TextStyle(
    fontFamily: fontSans,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// 11 px uppercase label — always created via [label].
  static const _label = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: 0.9,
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
      _label.copyWith(color: color, wordSpacing: 0.5);
}

/// Quiet tonal container with optional hairline border.
BoxDecoration koeSurface(
  Color background,
  Color line, {
  double radius = KoeRadius.card,
}) {
  return BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(radius),
    border: line == Colors.transparent
        ? null
        : Border.all(color: line.withValues(alpha: 0.45), width: 1),
  );
}

/// Soft pillowy card: borderless diffused cushion in Light mode, gentle twilight
/// surface with a whisper border in Dark mode.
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
    border: isDark
        ? Border.all(color: line.withValues(alpha: 0.4), width: 1)
        : null,
    boxShadow: isDark
        ? [
            BoxShadow(
              offset: const Offset(0, 4),
              blurRadius: 16,
              color: Colors.black.withValues(alpha: 0.22),
            ),
          ]
        : const [
            BoxShadow(
              offset: Offset(0, 6),
              blurRadius: 20,
              color: Color(0x0B183033),
            ),
          ],
  );
}

/// Soft pastel atmospheric hero card for primary focal panels.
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
              const Color(0xFF193138),
              const Color(0xFF15252B),
            ]
          : [
              const Color(0xFFEAF7F5),
              const Color(0xFFFFFFFF),
            ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.16),
      width: 1,
    ),
    boxShadow: [
      BoxShadow(
        offset: const Offset(0, 8),
        blurRadius: 24,
        color: isDark
            ? Colors.black.withValues(alpha: 0.25)
            : scheme.primary.withValues(alpha: 0.10),
      ),
    ],
  );
}
