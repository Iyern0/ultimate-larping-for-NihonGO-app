import 'package:flutter/material.dart';

/// Renders readings above kanji — Anki's ruby, in plain Flutter.
///
/// Notation: `{base|reading}`, wrapping only the kanji run:
/// `{面白|おもしろ}い` draws おもしろ above 面白, then い at normal size.
///
/// A string with no braces renders as ordinary [Text], so a missing reading
/// degrades to plain text rather than inventing one.
///
/// Flutter has no native ruby, so each annotation is a [WidgetSpan] holding a
/// two-line column aligned to the baseline/bottom of surrounding text.
class FuriganaText extends StatelessWidget {
  const FuriganaText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  static final RegExp _annotation = RegExp(r'\{([^{}|]+)\|([^{}|]+)\}');

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;

    if (!text.contains('{') || !_annotation.hasMatch(text)) {
      return Text(text, style: base, textAlign: textAlign);
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _annotation.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: _Ruby(
            base: match.group(1)!,
            reading: match.group(2)!,
            style: base,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(children: spans),
      style: base,
      textAlign: textAlign,
    );
  }
}

class _Ruby extends StatelessWidget {
  const _Ruby({required this.base, required this.reading, required this.style});

  final String base;
  final String reading;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final size = (style.fontSize ?? 16).clamp(10.0, 96.0);
    final readingSize = (size * 0.44).clamp(9.0, 26.0);
    final color = style.color ?? DefaultTextStyle.of(context).style.color;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reading,
            maxLines: 1,
            softWrap: false,
            style: style.copyWith(
              fontSize: readingSize,
              height: 1.05,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: color?.withValues(alpha: 0.72),
            ),
          ),
          Text(
            base,
            maxLines: 1,
            softWrap: false,
            style: style.copyWith(height: 1.15),
          ),
        ],
      ),
    );
  }
}
