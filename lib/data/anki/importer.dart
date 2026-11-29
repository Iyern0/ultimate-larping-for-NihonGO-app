/// Turns a picked `.apkg` into rows in `koe.db` plus a media folder.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database.dart';
import 'apkg.dart';

class ImportedDeck {
  const ImportedDeck({
    required this.id,
    required this.name,
    required this.cards,
    required this.simplified,
  });

  final int id;
  final String name;
  final int cards;

  /// Cards that lost something the renderer does not support.
  final int simplified;
}

class AnkiImporter {
  const AnkiImporter._();

  /// Parse [path] and write every deck it contains. Re-importing a deck with
  /// the same name replaces it instead of duplicating it, and cleans up the
  /// replaced deck's media folder once the new rows land.
  static Future<List<ImportedDeck>> importApkg({
    required String path,
    required String fileName,
    ApkgProgress? onProgress,
  }) async {
    final parsed = await readApkg(
      path: path,
      fallbackName: _stripExtension(fileName),
      onProgress: onProgress,
    );

    final docs = await getApplicationDocumentsDirectory();
    final imported = <ImportedDeck>[];

    try {
      for (final deck in parsed.decks) {
        final previousIds = await AppDatabase.instance.deckIdsByName(deck.name);
        final id = await AppDatabase.instance.replaceDeck(deck);
        final simplified = deck.notes
            .expand((n) => n.cards)
            .where((c) => c.simplified)
            .length;

        // Always copy rather than rename across filesystems, and so multi-deck
        // packages copy cleanly to every deck without losing the source folder.
        final target = Directory(p.join(docs.path, 'decks', '$id', 'media'));
        if (parsed.mediaNames.isNotEmpty && await parsed.mediaDir.exists()) {
          if (await target.exists()) await target.delete(recursive: true);
          await _copyDir(parsed.mediaDir, target);
        }

        // Remove stale media directories left behind by replaced decks.
        for (final oldId in previousIds) {
          if (oldId == id) continue;
          final oldDir = Directory(p.join(docs.path, 'decks', '$oldId'));
          if (await oldDir.exists()) {
            await oldDir.delete(recursive: true).catchError((_) => oldDir);
          }
        }

        imported.add(
          ImportedDeck(
            id: id,
            name: deck.name,
            cards: deck.cardCount,
            simplified: simplified,
          ),
        );
      }
    } finally {
      final tempRoot = parsed.mediaDir.parent;
      if (await tempRoot.exists() && p.basename(tempRoot.path).startsWith('koe_anki_')) {
        await tempRoot.delete(recursive: true).catchError((_) => tempRoot);
      } else if (await parsed.mediaDir.exists()) {
        await parsed.mediaDir.delete(recursive: true).catchError((_) => parsed.mediaDir);
      }
    }
    return imported;
  }

  /// Delete a deck and its local media folder.
  static Future<void> deleteDeck(int deckId) async {
    await AppDatabase.instance.deleteDeck(deckId);
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'decks', '$deckId'));
    if (await dir.exists()) {
      await dir.delete(recursive: true).catchError((_) => dir);
    }
  }

  static String _stripExtension(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  static Future<void> _copyDir(Directory from, Directory to) async {
    await to.create(recursive: true);
    await for (final entity in from.list()) {
      if (entity is File) {
        await entity.copy(p.join(to.path, p.basename(entity.path)));
      }
    }
  }
}

/// Where a deck's media lives, so the study screen can play it.
class AnkiMedia {
  const AnkiMedia._();

  static Future<String?> resolve(int deckId, String name) async {
    final docs = await getApplicationDocumentsDirectory();
    final file = File(
      p.join(docs.path, 'decks', '$deckId', 'media', p.basename(name)),
    );
    return await file.exists() ? file.path : null;
  }
}
