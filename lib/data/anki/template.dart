/// Anki note-template rendering, without Anki.
///
/// Anki's template language has no specification; it is whatever
/// `apply_filter()` does in Anki's own source. This file implements the subset
/// that published Japanese decks actually use, sanitizes template and field
/// HTML into Koe text markup, and reports when a card used something outside
/// the supported subset instead of silently rendering half a card.
library;

/// One note type, as read from the collection.
class AnkiNoteType {
  const AnkiNoteType({
    required this.name,
    required this.fieldNames,
    required this.templates,
    this.css = '',
    this.isCloze = false,
  });

  final String name;
  final List<String> fieldNames;
  final List<AnkiTemplate> templates;
  final String css;
  final bool isCloze;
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

/// Turn raw Anki HTML (from a field, a rendered template, or a legacy stored
/// card) into Koe text: `{base|reading}` ruby, `[sound:file]`, `[img:file]`,
/// `\n---\n` for `<hr>`, and `\n`.
///
/// Set [decodeEntities] false during intermediate passes so literal `&lt;` /
/// `&gt;` inside a field are not stripped as HTML tags on the post-template
/// cleanup pass.
({String text, bool unsupported}) cleanAnkiHtml(
  String raw, {
  bool decodeEntities = true,
}) {
  var unsupported = false;
  var s = raw;

  if (_styleTagRe.hasMatch(s) ||
      _scriptTagRe.hasMatch(s) ||
      _latexRe.hasMatch(s) ||
      _ankiTtsRe.hasMatch(s)) {
    unsupported = true;
  }

  s = s.replaceAll(_commentRe, '');
  s = s.replaceAll(_styleBlockRe, '');
  s = s.replaceAll(_scriptBlockRe, '');
  s = s.replaceAll(_ankiTtsRe, '');

  // Ruby markup → Koe ruby (supports <rp>, <rb>, and multiple <rt> pairs).
  s = s.replaceAllMapped(_rubyBlockRe, (m) {
    var inner = m.group(1)!.replaceAll(_rpBlockRe, '');
    final buf = StringBuffer();
    var cursor = 0;
    for (final pair in _rubyPairRe.allMatches(inner)) {
      final base = _stripTags(pair.group(1)!).trim();
      final reading = _stripTags(pair.group(2)!).trim();
      if (base.isNotEmpty && reading.isNotEmpty) {
        buf.write('{$base|$reading}');
      } else {
        buf.write(base.isNotEmpty ? base : reading);
      }
      cursor = pair.end;
    }
    if (cursor < inner.length) {
      buf.write(_stripTags(inner.substring(cursor)));
    }
    return buf.toString();
  });

  // Images (double-quoted, single-quoted, or unquoted src).
  s = s.replaceAllMapped(_imgDoubleRe, (m) => '[img:${m.group(1)}]');
  s = s.replaceAllMapped(_imgSingleRe, (m) => '[img:${m.group(1)}]');
  s = s.replaceAllMapped(_imgUnquotedRe, (m) => '[img:${m.group(1)}]');

  // Horizontal rule separates question/answer sections.
  s = s.replaceAll(_hrRe, '\n---\n');

  // Table cell separators and block boundaries become readable separators.
  s = s.replaceAll(_tableCellJoinRe, ' · ');
  s = s.replaceAll(_brRe, '\n');
  s = s.replaceAll(_blockTagRe, '\n');

  s = _stripTags(s);
  s = s.replaceAll('&nbsp;', ' ');
  if (decodeEntities) {
    s = _decodeEntities(s);
  }

  final lines = s
      .split('\n')
      .map((line) => line.replaceAll(_horizSpaceRe, ' ').trim())
      .toList();

  // Collapse duplicate consecutive `---` dividers, blank lines, and blank
  // lines immediately adjacent to `---`.
  final normalized = <String>[];
  for (final line in lines) {
    if (line == '---') {
      while (normalized.isNotEmpty && normalized.last.isEmpty) {
        normalized.removeLast();
      }
      if (normalized.isNotEmpty && normalized.last == '---') {
        continue;
      }
      normalized.add(line);
      continue;
    }
    if (line.isEmpty &&
        normalized.isNotEmpty &&
        (normalized.last.isEmpty || normalized.last == '---')) {
      continue;
    }
    normalized.add(line);
  }

  // Drop leading/trailing empty lines and orphan `---` lines at edges.
  while (normalized.isNotEmpty &&
      (normalized.first.isEmpty || normalized.first == '---')) {
    normalized.removeAt(0);
  }
  while (normalized.isNotEmpty &&
      (normalized.last.isEmpty || normalized.last == '---')) {
    normalized.removeLast();
  }

  // Collapse blank lines immediately adjacent to `---`? Keep single newlines,
  // cleanAnkiHtml emits `\n---\n` cleanly.
  final joined = normalized.join('\n').replaceAll(_multiNewlineRe, '\n\n').trim();
  return (text: joined, unsupported: unsupported);
}

/// Render one card: the front template against the note, then the back template
/// with `{{FrontSide}}` already substituted.
RenderedCard renderCard({
  required AnkiNoteType noteType,
  required AnkiTemplate template,
  required List<String> fields,
  int clozeOrdinal = 1,
  String? deckName,
  String? tags,
}) {
  final values = <String, String>{};
  var simplified = noteType.css.trim().isNotEmpty;
  for (var i = 0; i < noteType.fieldNames.length; i++) {
    final cleaned = i < fields.length
        ? cleanAnkiHtml(fields[i], decodeEntities: false)
        : (text: '', unsupported: false);
    values[noteType.fieldNames[i]] = cleaned.text;
    if (cleaned.unsupported) simplified = true;
  }

  if (noteType.isCloze || _usesCloze(fields)) simplified = true;

  // Built-in Anki special fields (never overwrite user-defined field names).
  values.putIfAbsent('Tags', () => tags?.trim() ?? '');
  values.putIfAbsent('Deck', () => deckName ?? '');
  values.putIfAbsent('Subdeck', () => deckName ?? '');
  values.putIfAbsent('Card', () => template.name);
  values.putIfAbsent('Type', () => noteType.name);

  final frontPass = _renderTemplate(
    template.questionFormat,
    values,
    null,
    isFront: true,
    clozeOrdinal: clozeOrdinal,
  );
  final frontRawClean = cleanAnkiHtml(frontPass.text, decodeEntities: false);

  final backPass = _renderTemplate(
    template.answerFormat,
    values,
    frontRawClean.text,
    isFront: false,
    clozeOrdinal: clozeOrdinal,
  );
  final backClean = cleanAnkiHtml(backPass.text, decodeEntities: true);
  final frontFinal = _decodeEntities(frontRawClean.text).trim();

  return RenderedCard(
    front: frontFinal,
    back: backClean.text,
    simplified: simplified ||
        frontPass.unsupported ||
        frontRawClean.unsupported ||
        backPass.unsupported ||
        backClean.unsupported,
  );
}

class _Rendered {
  _Rendered(this.text, this.unsupported);
  final String text;
  final bool unsupported;
}

const _knownFilters = {
  'text',
  'furigana',
  'kanji',
  'kana',
  'cloze',
  'cloze-only',
  'hint',
};

_Rendered _renderTemplate(
  String source,
  Map<String, String> values,
  String? frontSide, {
  required bool isFront,
  required int clozeOrdinal,
}) {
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
      final name = token.substring(1).trim();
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
        final inner = _renderTemplate(
          block.body,
          values,
          frontSide,
          isFront: isFront,
          clozeOrdinal: clozeOrdinal,
        );
        unsupported = unsupported || inner.unsupported;
        out.write(inner.text);
      }
      continue;
    }

    if (values.containsKey(token)) {
      out.write(values[token]!);
      continue;
    }

    // {{Field}} or {{filter1:filter2:Field}}
    final colon = token.indexOf(':');
    late final List<String> filters;
    late final String field;
    if (colon > 0) {
      final parts = token.split(':');
      field = parts.last.trim();
      filters = parts.sublist(0, parts.length - 1).map((f) => f.trim()).toList();
    } else {
      field = token;
      filters = const ['text'];
    }

    final raw = values[field];
    if (raw == null) {
      unsupported = true;
      continue;
    }

    var current = raw;
    for (final filter in filters.reversed) {
      final applied = _applyFilter(
        filter,
        current,
        isFront: isFront,
        clozeOrdinal: clozeOrdinal,
      );
      if (applied.unsupported) unsupported = true;
      current = applied.text;
    }
    out.write(current);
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

({String text, bool unsupported}) _applyFilter(
  String filter,
  String value, {
  required bool isFront,
  required int clozeOrdinal,
}) {
  if (filter == 'tts' || filter.startsWith('tts ')) {
    return (text: '', unsupported: true);
  }
  if (filter == 'type') {
    return (text: isFront ? '' : value, unsupported: true);
  }
  if (!_knownFilters.contains(filter)) {
    return (text: value, unsupported: true);
  }

  switch (filter) {
    case 'furigana':
      return (text: _bracketFilter(value, _BracketMode.furigana), unsupported: false);
    case 'kanji':
      return (text: _bracketFilter(value, _BracketMode.kanji), unsupported: false);
    case 'kana':
      return (text: _bracketFilter(value, _BracketMode.kana), unsupported: false);
    case 'cloze':
    case 'cloze-only':
      return (
        text: _applyCloze(value, isFront: isFront, clozeOrdinal: clozeOrdinal),
        unsupported: false,
      );
    case 'hint':
    case 'text':
    default:
      return (text: value, unsupported: false);
  }
}

enum _BracketMode { furigana, kanji, kana }

enum _ScriptKind { kanji, katakana, hiragana, other }

/// Apply Anki's bracket furigana syntax (`漢字[かんじ]`), skipping media
/// markers (`[sound:...]`, `[img:...]`) and cloze masks (`[...]`) verbatim.
String _bracketFilter(String value, _BracketMode mode) {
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

    final bracketed = value.substring(open + 1, close);

    // Never touch media markers or cloze ellipsis placeholders.
    if (bracketed.startsWith('sound:') ||
        bracketed.startsWith('img:') ||
        bracketed == '...') {
      out.write(value.substring(i, close + 1));
      i = close + 1;
      continue;
    }

    // Find the run immediately preceding `[` using script-aware boundaries.
    var baseEnd = open;
    if (baseEnd > i) {
      final lastScript = _scriptOf(value.codeUnitAt(baseEnd - 1));
      if (lastScript != _ScriptKind.other) {
        while (baseEnd > i &&
            _scriptOf(value.codeUnitAt(baseEnd - 1)) == lastScript) {
          baseEnd--;
        }
      }
    }

    final reading = bracketed.trim();
    if (baseEnd == open) {
      // No Japanese base before `[` (e.g. a cloze hint `[hint]`): keep as-is
      // unless it's an empty `[]`.
      if (reading.isEmpty) {
        out.write(value.substring(i, open));
      } else {
        out.write(value.substring(i, close + 1));
      }
      i = close + 1;
      continue;
    }

    // Anki authors often place a synthetic ASCII space before kanji runs so
    // `お 酒[さけ]` parses cleanly; drop that separator if preceded by Japanese.
    var prefixEnd = baseEnd;
    if (prefixEnd > i + 1 &&
        value.codeUnitAt(prefixEnd - 1) == 0x20 &&
        _isJapaneseOrPunct(value.codeUnitAt(prefixEnd - 2))) {
      prefixEnd--;
    }

    out.write(value.substring(i, prefixEnd));
    final base = value.substring(baseEnd, open);

    if (reading.isEmpty) {
      // `[]` means "no furigana here": keep the base, drop the empty bracket.
      out.write(base);
    } else {
      switch (mode) {
        case _BracketMode.furigana:
          out.write('{$base|$reading}');
        case _BracketMode.kanji:
          out.write(base);
        case _BracketMode.kana:
          out.write(reading);
      }
    }
    i = close + 1;
  }

  return out.toString();
}

String _applyCloze(
  String value, {
  required bool isFront,
  required int clozeOrdinal,
}) {
  return value.replaceAllMapped(_clozeMatchRe, (m) {
    final ord = int.tryParse(m.group(1) ?? '') ?? 0;
    final answer = m.group(2) ?? '';
    final hint = m.group(3);
    if (!isFront) return answer;
    if (ord == clozeOrdinal) {
      if (hint != null && hint.trim().isNotEmpty) {
        return '[${hint.trim()}]';
      }
      return '[...]';
    }
    return answer;
  });
}

bool _usesCloze(List<String> fields) => fields.any((f) => _clozeMatchRe.hasMatch(f));

_ScriptKind _scriptOf(int unit) {
  if ((unit >= 0x4E00 && unit <= 0x9FFF) ||
      (unit >= 0x3400 && unit <= 0x4DBF) ||
      (unit >= 0xF900 && unit <= 0xFAFF) ||
      unit == 0x3005 || // 々
      unit == 0x3006 || // 〆
      unit == 0x3007 || // 〇
      unit == 0x30F5 || // ヵ
      unit == 0x30F6) {
    // ヶ
    return _ScriptKind.kanji;
  }
  if (unit >= 0x30A0 && unit <= 0x30FF) return _ScriptKind.katakana;
  if (unit >= 0x3040 && unit <= 0x309F) return _ScriptKind.hiragana;
  return _ScriptKind.other;
}

bool _isJapaneseOrPunct(int unit) =>
    _scriptOf(unit) != _ScriptKind.other || (unit >= 0x3000 && unit <= 0x303F);

String _stripTags(String s) => s.replaceAll(_anyTagRe, '');

String _decodeEntities(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&apos;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&mdash;', '—')
    .replaceAll('&ndash;', '–')
    .replaceAll('&hellip;', '…')
    .replaceAll('&lsquo;', '‘')
    .replaceAll('&rsquo;', '’')
    .replaceAll('&ldquo;', '“')
    .replaceAll('&rdquo;', '”')
    .replaceAll('&middot;', '·')
    .replaceAll('&times;', '×')
    .replaceAllMapped(_decEntityRe, (m) {
      final code = int.tryParse(m.group(1) ?? '');
      return code == null ? m.group(0)! : String.fromCharCode(code);
    })
    .replaceAllMapped(_hexEntityRe, (m) {
      final code = int.tryParse(m.group(1) ?? '', radix: 16);
      return code == null ? m.group(0)! : String.fromCharCode(code);
    })
    // Decode &amp; last so &amp;lt; becomes &lt; instead of <.
    .replaceAll('&amp;', '&');

final _styleTagRe = RegExp(r'<style\b', caseSensitive: false);
final _scriptTagRe = RegExp(r'<script\b', caseSensitive: false);
final _latexRe = RegExp(r'\$\$|\\\[|\\\(|\[(?:latex|\$)\]', caseSensitive: false);
final _ankiTtsRe = RegExp(r'\[anki:tts[^\]]*\]', caseSensitive: false);
final _commentRe = RegExp(r'<!--[\s\S]*?-->');
final _styleBlockRe = RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false);
final _scriptBlockRe = RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false);
final _rubyBlockRe = RegExp(r'<ruby[^>]*>([\s\S]*?)</ruby>', caseSensitive: false);
final _rpBlockRe = RegExp(r'<rp[^>]*>[\s\S]*?</rp>', caseSensitive: false);
final _rubyPairRe = RegExp(r'([\s\S]*?)<rt[^>]*>([\s\S]*?)</rt>', caseSensitive: false);
final _imgDoubleRe = RegExp(r'<img\b[^>]*\bsrc\s*=\s*"([^"]+)"[^>]*>', caseSensitive: false);
final _imgSingleRe = RegExp(r"<img\b[^>]*\bsrc\s*=\s*'([^']+)'[^>]*>", caseSensitive: false);
final _imgUnquotedRe = RegExp(r'<img\b[^>]*\bsrc\s*=\s*([^\s">]+)[^>]*>', caseSensitive: false);
final _hrRe = RegExp(r'<hr\b[^>]*>', caseSensitive: false);
final _brRe = RegExp(r'<br\s*/?>', caseSensitive: false);
final _tableCellJoinRe = RegExp(r'</t[dh]>\s*<t[dh][^>]*>', caseSensitive: false);
final _blockTagRe = RegExp(
  r'</?(?:div|p|li|tr|ul|ol|table|thead|tbody|h[1-6]|dt|dd|section|article|header|footer|blockquote|pre)\b[^>]*>',
  caseSensitive: false,
);
final _anyTagRe = RegExp(r'<[a-zA-Z/!][^>]*>');
final _horizSpaceRe = RegExp(r'[ \t]+');
final _multiNewlineRe = RegExp(r'\n{3,}');
final _clozeMatchRe = RegExp(r'\{\{c(\d+)::([\s\S]*?)(?:::([\s\S]*?))?\}\}');
final _decEntityRe = RegExp(r'&#(\d+);');
final _hexEntityRe = RegExp(r'&#x([0-9a-fA-F]+);', caseSensitive: false);
