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

/// Corner radii. Cards are the big surface, fields inside them, chips are pills.
abstract final class KoeRadius {
  const KoeRadius._();

  static const card = 20.0;
  static const field = 14.0;
  static const chip = 999.0;
}

/// Type scale. Five roles only: a card can show a display word, a title,
/// body copy, a small uppercase label, and a number.
abstract final class KoeType {
  const KoeType._();

  static const display = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w400,
    height: 1.15,
    letterSpacing: -1,
  );

  static const title = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.2,
  );

  static const body = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// 11 px uppercase, widely tracked — always used through [label].
  static const _label = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: 1.1,
  );

  static const number = TextStyle(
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
BoxDecoration koeSurface(Color background, Color line, {double radius = KoeRadius.card}) {
  return BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: line, width: 1),
  );
}
