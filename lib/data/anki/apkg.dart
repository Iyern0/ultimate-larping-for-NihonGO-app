/// Reads an Anki `.apkg` without Anki.
///
/// The container is a ZIP holding a SQLite collection, a `media` index and the
/// media blobs themselves. Modern exports (Anki 2.1.50+, April 2022) ship
/// `collection.anki21b` — a zstd-compressed SQLite file — next to a *dummy*
/// `collection.anki2` that must never be read instead, and zstd-compress the
/// `media` protobuf index and individual media blobs. Older exports ship a
/// plain `collection.anki21` or `collection.anki2` with JSON `media`.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';
import 'template.dart';

class ApkgException implements Exception {
  ApkgException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A parsed package: one Koe deck per Anki deck inside it, plus the media that
/// was extracted next to the collection.
class ApkgResult {
  ApkgResult({
    required this.decks,
    required this.mediaDir,
    required this.mediaNames,
  });

  final List<AnkiImportDeck> decks;

  /// Directory holding the extracted media files. The caller owns it and copies
  /// it into place once the deck id is known.
  final Directory mediaDir;
  final Set<String> mediaNames;
}

typedef ApkgProgress = void Function(String phase, int done, int total);

Future<ApkgResult> readApkg({
  required String path,
  required String fallbackName,
  ApkgProgress? onProgress,
}) async {
  final bytes = await File(path).readAsBytes();
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: false);
  } catch (e) {
    throw ApkgException('That file is not a .apkg — it is not a ZIP archive.');
  }

  ArchiveFile? collection;
  String? collectionName;
  for (final candidate in const [
    'collection.anki21b',
    'collection.anki21',
    'collection.anki2',
  ]) {
    final entry = archive.findFile(candidate);
    if (entry != null) {
      collection = entry;
      collectionName = candidate;
      break;
    }
  }
  if (collection == null) {
    throw ApkgException('This package has no Anki collection inside it.');
  }

  final temp = await Directory.systemTemp.createTemp('koe_anki_');
  final sqliteFile = File(p.join(temp.path, 'collection.sqlite'));

  try {
    onProgress?.call('Unpacking collection', 0, 1);
    final rawContent = collection.content as List<int>;
    Uint8List raw;
    if (collectionName == 'collection.anki21b') {
      raw = Uint8List.fromList(ZstdDecoder().decodeBytes(rawContent));
    } else {
      raw = Uint8List.fromList(_maybeDecompressZstd(rawContent));
    }
    await sqliteFile.writeAsBytes(raw, flush: true);
    raw = Uint8List(0);

    final db = await openDatabase(sqliteFile.path, readOnly: true);
    try {
      onProgress?.call('Reading note types', 0, 1);
      final noteTypes = await _readNoteTypes(db);
      final deckNames = await _readDeckNames(db, fallbackName);

      onProgress?.call('Reading notes', 0, 1);
      final notes = await _readNotes(db);
      final cards = await _readCards(db);

      onProgress?.call('Extracting media', 0, 1);
      final mediaDir = Directory(p.join(temp.path, 'media'));
      final mediaNames = await _extractMedia(archive, mediaDir);

      onProgress?.call('Building cards', 0, cards.length);

      // did → list of cards, note id → note row.
      final noteById = {for (final n in notes) n['id'] as int: n};
      final byDeck = <int, List<Map<String, Object?>>>{};
      for (final card in cards) {
        final did = card['did'] as int? ?? 0;
        byDeck.putIfAbsent(did, () => []).add(card);
      }

      final decks = <AnkiImportDeck>[];
      var processed = 0;
      for (final entry in byDeck.entries) {
        final deckName = deckNames[entry.key] ?? fallbackName;
        final importNotes = <AnkiImportNote>[];
        final openNotes = <int, AnkiImportNote>{};
        for (final card in entry.value) {
          processed++;
          if (processed % 100 == 0) {
            onProgress?.call('Building cards', processed, cards.length);
          }

          final noteId = card['nid'] as int?;
          if (noteId == null) continue;
          final note = noteById[noteId];
          if (note == null) continue;
          final mid = note['mid'] as int? ?? 0;
          final nt = noteTypes[mid];
          if (nt == null || nt.templates.isEmpty) continue;
          final ord = card['ord'] as int? ?? 0;
          final template = nt.isCloze
              ? nt.templates.first
              : (ord >= 0 && ord < nt.templates.length
                  ? nt.templates[ord]
                  : null);
          if (template == null) continue;

          final fields = (note['flds'] as String? ?? '').split('\x1f');
          final tags = note['tags'] as String?;
          final rendered = renderCard(
            noteType: nt,
            template: template,
            fields: fields,
            clozeOrdinal: ord + 1,
            deckName: deckName,
            tags: tags,
          );
          if (rendered.front.isEmpty) continue;

          final importCard = AnkiImportCard(
            ordinal: ord,
            front: rendered.front,
            back: rendered.back,
            simplified: rendered.simplified,
          );
          final existing = openNotes[noteId];
          if (existing == null) {
            final imported = AnkiImportNote(
              guid: note['guid'] as String?,
              fields: fields,
              tags: tags,
              cards: [importCard],
            );
            openNotes[noteId] = imported;
            importNotes.add(imported);
          } else {
            existing.cards.add(importCard);
          }
        }
        if (importNotes.isEmpty) continue;
        decks.add(
          AnkiImportDeck(
            name: deckName,
            sourceFile: p.basename(path),
            notes: importNotes,
          ),
        );
      }

      if (decks.isEmpty) {
        throw ApkgException('This deck has no cards this app can read.');
      }
      return ApkgResult(
        decks: decks,
        mediaDir: mediaDir,
        mediaNames: mediaNames,
      );
    } finally {
      await db.close();
    }
  } catch (e) {
    await temp.delete(recursive: true).catchError((_) => temp);
    if (e is ApkgException) rethrow;
    throw ApkgException('Could not read this deck: $e');
  } finally {
    if (await sqliteFile.exists()) {
      await sqliteFile.delete().catchError((_) => sqliteFile);
    }
  }
}

/// Note types, from schema 18 (`notetypes`/`templates`/`fields`) or, for older
/// exports, from the JSON blob in `col.models`.
Future<Map<int, AnkiNoteType>> _readNoteTypes(Database db) async {
  final hasModern = await _hasTable(db, 'notetypes');
  if (hasModern) {
    final fields = <int, List<String>>{};
    for (final row in await _tryQuery(
      db,
      'SELECT ntid, ord, name FROM fields ORDER BY ntid, ord',
    )) {
      fields
          .putIfAbsent(row['ntid'] as int, () => [])
          .add(row['name'] as String? ?? '');
    }

    final templates = <int, List<AnkiTemplate>>{};
    for (final row in await _tryQuery(
      db,
      'SELECT ntid, ord, name, config FROM templates ORDER BY ntid, ord',
    )) {
      final parsed = _protoFields(row['config'] as List<int>?);
      String? q;
      String? a;
      final fallbackStrings = <String>[];
      for (final f in parsed) {
        if (f.wire != 2 || f.bytes == null) continue;
        final text = _asUtf8(f.bytes!);
        if (text == null) continue;
        fallbackStrings.add(text);
        if (f.field == 1) q ??= text;
        if (f.field == 2) a ??= text;
      }
      if (q == null && a == null) {
        final formats =
            fallbackStrings.where((s) => s.contains('{{')).toList();
        if (formats.isNotEmpty) q = formats[0];
        if (formats.length > 1) a = formats[1];
      }
      q ??= '';
      a ??= q;
      templates.putIfAbsent(row['ntid'] as int, () => []).add(
            AnkiTemplate(
              name: row['name'] as String? ?? '',
              questionFormat: q,
              answerFormat: a,
            ),
          );
    }

    var ntRows = await _tryQuery(db, 'SELECT id, name, config FROM notetypes');
    if (ntRows.isEmpty) {
      ntRows = await _tryQuery(db, 'SELECT id, name FROM notetypes');
    }

    final out = <int, AnkiNoteType>{};
    for (final row in ntRows) {
      final id = row['id'] as int;
      final configFields = _protoFields(row['config'] as List<int>?);
      var isCloze = false;
      var css = '';
      for (final f in configFields) {
        if (f.field == 1 && f.wire == 0 && f.varint != null) {
          isCloze = f.varint == 1;
        } else if (f.field == 3 && f.wire == 2 && f.bytes != null) {
          css = _asUtf8(f.bytes!) ?? '';
        }
      }
      out[id] = AnkiNoteType(
        name: row['name'] as String? ?? '',
        fieldNames: fields[id] ?? const [],
        templates: templates[id] ?? const [],
        css: css,
        isCloze: isCloze,
      );
    }
    if (out.isNotEmpty) return out;
  }

  // Legacy: col.models is a JSON object keyed by note-type id.
  final rows = await _tryQuery(db, 'SELECT models FROM col LIMIT 1');
  if (rows.isEmpty) return {};
  final raw = rows.first['models'];
  if (raw is! String) return {};
  final Map<String, dynamic> models;
  try {
    models = jsonDecode(raw) as Map<String, dynamic>;
  } catch (_) {
    return {};
  }
  final out = <int, AnkiNoteType>{};
  for (final entry in models.entries) {
    final m = entry.value as Map<String, dynamic>;
    final id = int.tryParse(entry.key) ?? int.tryParse('${m['id']}');
    if (id == null) continue;
    final fieldNames = ((m['flds'] as List?) ?? [])
        .map((f) => (f as Map)['name'] as String? ?? '')
        .toList();
    final templates = ((m['tmpls'] as List?) ?? [])
        .map(
          (t) => AnkiTemplate(
            name: (t as Map)['name'] as String? ?? '',
            questionFormat: t['qfmt'] as String? ?? '',
            answerFormat: t['afmt'] as String? ?? '',
          ),
        )
        .toList();
    out[id] = AnkiNoteType(
      name: m['name'] as String? ?? '',
      fieldNames: fieldNames,
      templates: templates,
      css: m['css'] as String? ?? '',
      isCloze: (m['type'] as int? ?? 0) == 1,
    );
  }
  return out;
}

Future<Map<int, String>> _readDeckNames(Database db, String fallback) async {
  final rows = await _tryQuery(db, 'SELECT id, name FROM decks');
  if (rows.isNotEmpty) {
    final out = <int, String>{};
    for (final r in rows) {
      final id = r['id'] as int?;
      final name = r['name'];
      if (id == null || name is! String || name.isEmpty) continue;
      // Schema 11 nests with `::`; schema 18 nests with `\x1f`.
      out[id] = _leafDeckName(name);
    }
    if (out.isNotEmpty) return out;
  }

  final legacy = await _tryQuery(db, 'SELECT decks FROM col LIMIT 1');
  if (legacy.isNotEmpty) {
    final raw = legacy.first['decks'];
    if (raw is String) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final out = <int, String>{};
        for (final e in map.entries) {
          final id = int.tryParse(e.key);
          final name = (e.value as Map)['name'];
          if (id != null && name is String && name.isNotEmpty) {
            out[id] = _leafDeckName(name);
          }
        }
        if (out.isNotEmpty) return out;
      } catch (_) {
        // fall through to the filename
      }
    }
  }
  return {0: fallback};
}

String _leafDeckName(String full) {
  final parts = full.split(_deckSepRe).where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? full : parts.last;
}

final _deckSepRe = RegExp(r'::|\x1f');

Future<List<Map<String, Object?>>> _readNotes(Database db) =>
    _tryQuery(db, 'SELECT id, guid, mid, flds, tags FROM notes');

Future<List<Map<String, Object?>>> _readCards(Database db) async {
  final cards = await _tryQuery(db, 'SELECT id, nid, did, ord FROM cards');
  if (cards.isNotEmpty) return cards;
  return _tryQuery(db, 'SELECT id, nid, 0 AS did, ord FROM cards');
}

/// `media` is either a legacy JSON map (`"0": "cat.jpg"`) or a modern
/// zstd-compressed `MediaEntries` protobuf; individual blobs in modern exports
/// may also be zstd-compressed.
Future<Set<String>> _extractMedia(Archive archive, Directory mediaDir) async {
  final entry = archive.findFile('media');
  if (entry == null) return {};

  final rawMedia = _maybeDecompressZstd(entry.content as List<int>);
  final index = _parseMediaIndex(rawMedia);
  if (index.isEmpty) return {};

  await mediaDir.create(recursive: true);

  final names = <String>{};
  for (final e in index.entries) {
    final name = e.value;
    if (name.isEmpty) continue;
    final blob = archive.findFile(e.key);
    if (blob == null) continue;
    final safe = p.basename(name);
    if (safe.isEmpty) continue;
    final payload = _maybeDecompressZstd(blob.content as List<int>);
    final target = File(p.join(mediaDir.path, safe));
    await target.writeAsBytes(payload, flush: true);
    names.add(safe);
  }
  return names;
}

Map<String, String> _parseMediaIndex(List<int> bytes) {
  if (bytes.isEmpty) return const {};

  // Skip ASCII whitespace to inspect whether this is legacy JSON (`{...}`).
  var firstNonSpace = 0;
  while (firstNonSpace < bytes.length &&
      (bytes[firstNonSpace] == 0x20 ||
          bytes[firstNonSpace] == 0x09 ||
          bytes[firstNonSpace] == 0x0A ||
          bytes[firstNonSpace] == 0x0D)) {
    firstNonSpace++;
  }

  if (firstNonSpace < bytes.length && bytes[firstNonSpace] == 0x7B) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return {
        for (final e in decoded.entries)
          if (e.value is String && (e.value as String).isNotEmpty)
            e.key: e.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  // Modern Anki protobuf: MediaEntries { repeated MediaEntry entries = 1; }
  // MediaEntry { string name = 1; uint32 size = 2; bytes sha1 = 3; optional uint32 legacy_zip_filename = 255; }
  final out = <String, String>{};
  var idx = 0;
  for (final top in _protoFields(bytes)) {
    if (top.field != 1 || top.wire != 2 || top.bytes == null) continue;
    String? name;
    int? legacyIdx;
    for (final f in _protoFields(top.bytes)) {
      if (f.field == 1 && f.wire == 2 && f.bytes != null) {
        name = _asUtf8(f.bytes!);
      } else if (f.field == 255 && f.wire == 0 && f.varint != null) {
        legacyIdx = f.varint;
      }
    }
    if (name != null && name.isNotEmpty) {
      out['${legacyIdx ?? idx}'] = name;
    }
    idx++;
  }
  return out;
}

List<int> _maybeDecompressZstd(List<int> raw) {
  if (raw.length >= 4 &&
      raw[0] == 0x28 &&
      raw[1] == 0xB5 &&
      raw[2] == 0x2F &&
      raw[3] == 0xFD) {
    try {
      return ZstdDecoder().decodeBytes(raw);
    } catch (_) {
      return raw;
    }
  }
  return raw;
}

Future<bool> _hasTable(Database db, String name) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  );
  return rows.isNotEmpty;
}

/// Query that tolerates a table or column this collection does not have.
Future<List<Map<String, Object?>>> _tryQuery(Database db, String sql) async {
  try {
    return await db.rawQuery(sql);
  } catch (_) {
    return const [];
  }
}

typedef _ProtoField = ({int field, int wire, int? varint, List<int>? bytes});

/// Minimal protobuf wire-format walker returning field numbers and payloads.
List<_ProtoField> _protoFields(List<int>? bytes) {
  if (bytes == null || bytes.isEmpty) return const [];
  final out = <_ProtoField>[];
  var i = 0;
  while (i < bytes.length) {
    var key = 0;
    var shift = 0;
    while (i < bytes.length) {
      final b = bytes[i++];
      key |= (b & 0x7f) << shift;
      shift += 7;
      if (b & 0x80 == 0) break;
      if (shift > 63) return out;
    }
    final field = key >> 3;
    final wire = key & 7;
    switch (wire) {
      case 0: // varint
        var val = 0;
        var s = 0;
        while (i < bytes.length) {
          final b = bytes[i++];
          if (s <= 56) val |= (b & 0x7f) << s;
          s += 7;
          if (b & 0x80 == 0) break;
          if (s > 70) return out;
        }
        out.add((field: field, wire: wire, varint: val, bytes: null));
        break;
      case 1: // 64-bit
        if (i + 8 > bytes.length) return out;
        i += 8;
        break;
      case 2: // length-delimited
        var len = 0;
        var s = 0;
        while (i < bytes.length) {
          final b = bytes[i++];
          len |= (b & 0x7f) << s;
          s += 7;
          if (b & 0x80 == 0) break;
          if (s > 35) return out;
        }
        if (len < 0 || i + len > bytes.length) return out;
        final chunk = bytes.sublist(i, i + len);
        i += len;
        out.add((field: field, wire: wire, varint: null, bytes: chunk));
        break;
      case 5: // 32-bit
        if (i + 4 > bytes.length) return out;
        i += 4;
        break;
      default:
        return out;
    }
  }
  return out;
}

String? _asUtf8(List<int> bytes) {
  if (bytes.isEmpty) return null;
  try {
    final text = utf8.decode(bytes);
    for (final unit in text.codeUnits) {
      if (unit < 0x09) return null;
    }
    return text;
  } catch (_) {
    return null;
  }
}
