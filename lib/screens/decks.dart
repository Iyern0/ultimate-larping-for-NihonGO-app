import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/anki/apkg.dart';
import '../data/anki/importer.dart';
import '../data/database.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'anki_study.dart';

/// The deck library: everything imported from an `.apkg`, plus the one way in.
class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key});

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> {
  var _decks = <({int id, String name, String? sourceFile, int total, int fresh, int due})>[];
  bool _loading = true;
  bool _busy = false;
  String? _phase;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final decks = await AppDatabase.instance.deckSummaries();
      if (!mounted) return;
      setState(() {
        _decks = decks;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read your decks: $e';
      });
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['apkg'],
      );
    } catch (e) {
      _toast('Could not open the file picker: $e');
      return;
    }
    if (picked.isEmpty) return;
    final file = picked.first;
    if (file.path == null) return;

    setState(() {
      _busy = true;
      _phase = 'Reading file';
      _error = null;
    });
    try {
      final imported = await AnkiImporter.importApkg(
        path: file.path!,
        fileName: file.name,
        onProgress: (phase, done, total) {
          if (!mounted) return;
          setState(() => _phase = total > 1 ? '$phase $done/$total' : phase);
        },
      );
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      final total = imported.fold(0, (sum, d) => sum + d.cards);
      final simplified = imported.fold(0, (sum, d) => sum + d.simplified);
      _toast(
        imported.length == 1
            ? 'Imported ${imported.first.name} · $total cards'
                '${simplified > 0 ? ' · $simplified simplified' : ''}'
            : 'Imported ${imported.length} decks · $total cards',
      );
    } on ApkgException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'That deck could not be imported: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _phase = null;
        });
      }
    }
  }

  Future<void> _study(int deckId, String name) async {
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => AnkiStudyScreen(deckId: deckId, deckName: name),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _remove(int deckId, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $name?'),
        content: const Text(
          'Its cards and media leave this phone. The original .apkg file on '
          'your storage is not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AppDatabase.instance.deleteDeck(deckId);
    if (mounted) await _load();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return KoePage(
      eyebrow: 'DECKS',
      purpose: 'Bring a deck you already own. Koe reads it and keeps it local.',
      scroll: true,
      primary: _busy ? null : 'Import deck',
      onPrimary: _busy ? null : _import,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_busy) ...[
            Text(
              _phase ?? 'Importing',
              style: KoeType.body.copyWith(
                color: scheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: KoeSpace.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(KoeRadius.chip),
              child: const LinearProgressIndicator(minHeight: 4),
            ),
            const SizedBox(height: KoeSpace.s16),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s16),
              child: Text(
                _error!,
                style: KoeType.body.copyWith(color: scheme.error, fontSize: 13),
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: KoeSpace.s24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_decks.isEmpty)
            _empty(scheme)
          else
            for (final deck in _decks) _deckRow(deck, scheme),
        ],
      ),
    );
  }

  Widget _empty(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No decks yet', style: KoeType.body.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: KoeSpace.s4),
          Text(
            'An .apkg file is what Anki exports. Download one from a deck '
            'site, then import it here — the cards, the sentences and the '
            'audio all come along.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _deckRow(
    ({int id, String name, String? sourceFile, int total, int fresh, int due}) deck,
    ColorScheme scheme,
  ) {
    final counts = [
      if (deck.due > 0) '${deck.due} due',
      if (deck.fresh > 0) '${deck.fresh} new',
      if (deck.due == 0 && deck.fresh == 0) 'resting',
      '${deck.total} cards',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s8),
      child: InkWell(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        onTap: () => _study(deck.id, deck.name),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: KoeSpace.s16,
            vertical: KoeSpace.s12,
          ),
          decoration: koeSurface(
            scheme.surfaceContainerHighest.withValues(alpha: 0.35),
            scheme.outline,
            radius: KoeRadius.field,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deck.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: KoeSpace.s4),
                    Text(
                      counts.join(' · '),
                      style: KoeType.number.copyWith(
                        color: deck.due > 0 ? KoeColor.vermilion : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove deck',
                onPressed: () => _remove(deck.id, deck.name),
                icon: Icon(Icons.more_horiz, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
