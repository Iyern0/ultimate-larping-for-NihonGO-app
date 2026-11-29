/// Anki note-template rendering, without Anki.
///
/// Anki's template language has no specification; it is whatever
/// `apply_filter()` does in Anki's own source. This file implements the subset
/// that published Japanese decks actually use, and reports when a card used
/// something outside it instead of silently rendering half a card.
library;

/// One note type, as read from the collection.
class AnkiNoteType {
  const AnkiNoteType({
    required this.name,
    required this.fieldNames,
    required this.templates,
    this.css = '',
  });

  final String name;
  final List<String> fieldNames;
  final List<AnkiTemplate> templates;
  final String css;
}

class AnkiTemplate {
  const AnkiTemplate({
    required this.name,
    required this.questionFormat,
    required this.answerFormat,
  });

  final String name;

  /// Anki's `qfmt`.
  final String questionFormat;

  /// Anki's `afmt`.
  final String answerFormat;
}

class RenderedCard {
  const RenderedCard({
    required this.front,
    required this.back,
    required this.simplified,
  });

  final String front;
  final String back;

  /// True when the template or the field content used something this renderer
  /// does not support (CSS, `{{type:}}`, LaTeX, cloze deletion, …).
  final bool simplified;
}

/// Render one card: the front template against the note, then the back template
/// with `{{FrontSide}}` already substituted.
RenderedCard renderCard({
  required AnkiNoteType noteType,
  required AnkiTemplate template,
  required List<String> fields,
}) {
  final values = <String, String>{};
  var simplified = noteType.css.trim().isNotEmpty;
  for (var i = 0; i < noteType.fieldNames.length; i++) {
    final cleaned = i < fields.length ? _clean(fields[i]) : (text: '', unsupported: false);
    values[noteType.fieldNames[i]] = cleaned.text;
    if (cleaned.unsupported) simplified = true;
  }

  if (_usesCloze(fields)) simplified = true;

  final frontPass = _renderTemplate(template.questionFormat, values, null);
  final backPass = _renderTemplate(template.answerFormat, values, frontPass.text);

  return RenderedCard(
    front: frontPass.text.trim(),
    back: backPass.text.trim(),
    simplified: simplified || frontPass.unsupported || backPass.unsupported,
  );
}

class _Rendered {
  _Rendered(this.text, this.unsupported);
  final String text;
  final bool unsupported;
}

const _knownFilters = {'text', 'furigana', 'kanji', 'kana', 'cloze'};

_Rendered _renderTemplate(
  String source,
  Map<String, String> values,
  String? frontSide,
) {
  var unsupported = false;
  final out = StringBuffer();
  var i = 0;

  while (i < source.length) {
    if (!source.startsWith('{{', i)) {
      final next = source.indexOf('{{', i);
      final end = next == -1 ? source.length : next;
      out.write(source.substring(i, end));
      i = end;
      continue;
    }

    final close = source.indexOf('}}', i);
    if (close == -1) {
      out.write(source.substring(i));
      break;
    }
    final token = source.substring(i + 2, close).trim();
    i = close + 2;

    if (token == 'FrontSide') {
      out.write(frontSide ?? '');
      continue;
    }

    if (token.startsWith('#') || token.startsWith('^')) {
      final name = token.substring(1);
      final block = _readBlock(source, i, name);
      if (block == null) {
        // Unterminated conditional: drop the rest rather than loop forever.
        unsupported = true;
        break;
      }
      i = block.next;
      final filled = values[name]?.trim().isNotEmpty ?? false;
      final show = token.startsWith('#') ? filled : !filled;
      if (show) {
        final inner = _renderTemplate(block.body, values, frontSide);
        unsupported = unsupported || inner.unsupported;
        out.write(inner.text);
      }
      continue;
    }

    // {{Field}} or {{filter:Field}} — a colon inside means a filter, unless the
    // field name itself contains one (Anki field names can, but publishers
    // avoid it).
    var filter = 'text';
    var field = token;
    final colon = token.indexOf(':');
    if (colon > 0) {
      final candidate = token.substring(0, colon);
      filter = candidate;
      field = token.substring(colon + 1);
      if (!_knownFilters.contains(candidate)) unsupported = true;
    }

    final raw = values[field];
    if (raw == null) {
      unsupported = true;
      continue;
    }
    out.write(_applyFilter(filter, raw));
  }

  return _Rendered(out.toString(), unsupported);
}

/// Find the matching `{{/name}}` for a conditional opened just before [start].
({String body, int next})? _readBlock(String source, int start, String name) {
  var depth = 1;
  var i = start;
  while (i < source.length) {
    final open = source.indexOf('{{', i);
    if (open == -1) return null;
    final close = source.indexOf('}}', open);
    if (close == -1) return null;
    final token = source.substring(open + 2, close).trim();
    if (token == '/$name') {
      depth--;
      if (depth == 0) {
        return (body: source.substring(start, open), next: close + 2);
      }
    } else if (token == '#$name' || token == '^$name') {
      depth++;
    }
    i = close + 2;
  }
  return null;
}

String _applyFilter(String filter, String value) {
  switch (filter) {
    case 'furigana':
      return _furigana(value);
    case 'cloze':
      return _stripCloze(value);
    case 'kanji':
    case 'kana':
    case 'text':
    default:
      return value;
  }
}

/// `漢字[かんじ]` (Anki's bracket furigana) becomes Koe's `{漢字|かんじ}`.
String _furigana(String value) {
  final out = StringBuffer();
  var i = 0;
  while (i < value.length) {
    final open = value.indexOf('[', i);
    if (open == -1) {
      out.write(value.substring(i));
      break;
    }
    final close = value.indexOf(']', open);
    if (close == -1) {
      out.write(value.substring(i));
      break;
    }
    final reading = value.substring(open + 1, close);
    var baseEnd = open;
    // The base is the run of CJK characters immediately before the bracket.
    while (baseEnd > i && _isCjk(value.codeUnitAt(baseEnd - 1))) {
      baseEnd--;
    }
    if (reading.trim().isEmpty || baseEnd == open) {
      // `[]` means "no furigana here": drop the empty annotation only.
      out.write(value.substring(i, open));
    } else {
      out.write(value.substring(i, baseEnd));
      out.write('{${value.substring(baseEnd, open)}|${reading.trim()}}');
    }
    i = close + 1;
  }
  return out.toString();
}

String _stripCloze(String value) => value
    .replaceAll(RegExp(r'\{\{c\d+::'), '')
    .replaceAll(RegExp(r'::[^}]*\}\}'), '')
    .replaceAll('}}', '');

bool _usesCloze(List<String> fields) =>
    fields.any((f) => RegExp(r'\{\{c\d+::').hasMatch(f));

bool _isCjk(int unit) =>
    (unit >= 0x4E00 && unit <= 0x9FFF) ||
    (unit >= 0x3400 && unit <= 0x4DBF) ||
    (unit >= 0x3040 && unit <= 0x30FF);

/// Turn one raw Anki field (HTML) into Koe text: `{base|reading}` ruby,
/// `[sound:file]`, `[img:file]` and `\n`.
({String text, bool unsupported}) _clean(String raw) {
  var unsupported = false;
  var s = raw;

  if (RegExp(r'<style', caseSensitive: false).hasMatch(s)) unsupported = true;
  if (RegExp(r'\$\$|\\\[|\\\(').hasMatch(s)) unsupported = true;

  s = s.replaceAllMapped(
    RegExp(r'<style[^>]*>.*?</style>', dotAll: true, caseSensitive: false),
    (_) => '',
  );
  s = s.replaceAllMapped(
    RegExp(r'<script[^>]*>.*?</script>', dotAll: true, caseSensitive: false),
    (_) => '',
  );

  // Ruby markup → Koe ruby.
  s = s.replaceAllMapped(
    RegExp(r'<ruby[^>]*>(.*?)<rt[^>]*>(.*?)</rt>.*?</ruby>',
        dotAll: true, caseSensitive: false),
    (m) => '{${_stripTags(m.group(1)!).trim()}|${_stripTags(m.group(2)!).trim()}}',
  );

  // Images and audio.
  s = s.replaceAllMapped(
    RegExp(r'<img[^>]*src\s*=\s*"([^"]+)"[^>]*>', caseSensitive: false),
    (m) => '[img:${m.group(1)}]',
  );
  s = s.replaceAllMapped(
    RegExp(r"<img[^>]*src\s*=\s*'([^']+)'[^>]*>", caseSensitive: false),
    (m) => '[img:${m.group(1)}]',
  );

  // Block boundaries become newlines.
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'</(div|p|li|tr|h[1-6])>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<(div|p|li|tr|h[1-6])[^>]*>', caseSensitive: false), '\n');

  s = _stripTags(s);
  s = _decodeEntities(s);

  // Collapse runs of blank lines and stray spaces, keep intentional line breaks.
  s = s
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  return (text: s, unsupported: unsupported);
}

String _stripTags(String s) =>
    s.replaceAll(RegExp(r'<[^>]+>'), '');

String _decodeEntities(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      return code == null ? m.group(0)! : String.fromCharCode(code);
    });
