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
/// two-line column. That is why the reading is sized as a fraction of the base
/// style and why the surrounding paragraph's height grows by one small line.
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

    if (!text.contains('{')) {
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
          alignment: PlaceholderAlignment.middle,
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
    final size = style.fontSize ?? 16;
    final color = style.color ?? DefaultTextStyle.of(context).style.color;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          reading,
          maxLines: 1,
          softWrap: false,
          style: style.copyWith(
            fontSize: size * 0.44,
            height: 1.05,
            fontWeight: FontWeight.w500,
            color: color?.withValues(alpha: 0.7),
          ),
        ),
        Text(base, maxLines: 1, softWrap: false, style: style),
      ],
    );
  }
}
