import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/dictionary_db.dart';
import '../services/tts.dart';
import '../ui/word_detail_sheet.dart';

/// Renders Japanese text (with optional `{base|reading}` furigana ruby) where
/// tapping any word or conjugated verb opens the offline dictionary sheet with
/// automatic deinflection, pitch accent, audio, and `+ Save to My Deck`.
class TappableJpText extends StatefulWidget {
  const TappableJpText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  State<TappableJpText> createState() => _TappableJpTextState();
}

class _TappableJpTextState extends State<TappableJpText> {
  static final RegExp _annotation = RegExp(r'\{([^{}|]+)\|([^{}|]+)\}');
  static final RegExp _tokenSplitter = RegExp(
    r'([\u4E00-\u9FFF]+[\u3041-\u309F]*|[\u3041-\u309F]+|[\u30A1-\u30FFー]+|[^\u4E00-\u9FFF\u3041-\u309F\u30A1-\u30FFー]+)',
  );

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  String _plainText() => widget.text.replaceAll(_annotation, r'$1');

  Future<void> _lookupToken(
    String token, {
    String? reading,
    required String plainSentence,
    required int offset,
  }) async {
    HapticFeedback.selectionClick();
    final dict = DictionaryDatabase.instance;

    final direct = await dict.lookupSurface(token);
    final resolved = direct ??
        await dict.lookupAtOffset(plainSentence, offset) ??
        (reading != null ? await dict.lookupSurface(reading) : null);

    if (!mounted) return;
    if (resolved != null) {
      await showWordDetailSheet(
        context,
        word: resolved.word,
        inflectionNote: resolved.inflectionNote,
      );
      return;
    }

    final kanji = DictionaryDatabase.extractKanji(token);
    if (kanji.isNotEmpty) {
      await showWordDetailSheet(context, kanjiChar: kanji.first);
      return;
    }

    // Offer audio for pure-kana tokens not present as standalone headwords.
    await TtsService.instance.speak(token);
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    final plainSentence = _plainText();

    final spans = <InlineSpan>[];
    var rawCursor = 0;
    var plainCursor = 0;

    void addPlainSegment(String segment) {
      for (final m in _tokenSplitter.allMatches(segment)) {
        final piece = m.group(0)!;
        final segOffset = plainCursor;
        plainCursor += piece.length;
        final isJp = RegExp(
          r'[\u4E00-\u9FFF\u3041-\u309F\u30A1-\u30FFー]',
        ).hasMatch(piece);
        if (!isJp) {
          spans.add(TextSpan(text: piece));
          continue;
        }
        final rec = TapGestureRecognizer()
          ..onTap = () => _lookupToken(
                piece,
                plainSentence: plainSentence,
                offset: segOffset,
              );
        _recognizers.add(rec);
        spans.add(TextSpan(text: piece, recognizer: rec));
      }
    }

    for (final match in _annotation.allMatches(widget.text)) {
      if (match.start > rawCursor) {
        addPlainSegment(widget.text.substring(rawCursor, match.start));
      }
      final baseWord = match.group(1)!;
      final reading = match.group(2)!;
      final rubyOffset = plainCursor;
      plainCursor += baseWord.length;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: GestureDetector(
            onTap: () => _lookupToken(
              baseWord,
              reading: reading,
              plainSentence: plainSentence,
              offset: rubyOffset,
            ),
            child: _RubyUnit(
              base: baseWord,
              reading: reading,
              style: base,
            ),
          ),
        ),
      );
      rawCursor = match.end;
    }

    if (rawCursor < widget.text.length) {
      addPlainSegment(widget.text.substring(rawCursor));
    }

    return Text.rich(
      TextSpan(children: spans),
      style: base,
      textAlign: widget.textAlign,
    );
  }
}

class _RubyUnit extends StatelessWidget {
  const _RubyUnit({
    required this.base,
    required this.reading,
    required this.style,
  });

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
