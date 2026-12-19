import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/anki/apkg.dart';
import '../data/anki/importer.dart';
import '../data/database.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'anki_study.dart';
import 'deck_browser.dart';

/// The deck library: everything imported from an `.apkg`, plus the one way in.
class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key, this.topBanner, this.headerActions});

  final Widget? topBanner;
  final List<Widget>? headerActions;

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

typedef _DeckSummary = ({
  int id,
  String name,
  String? sourceFile,
  int importedAt,
  int total,
  int studied,
  int fresh,
  int due,
});

class _DecksScreenState extends State<DecksScreen> {
  var _decks = <_DeckSummary>[];
  bool _loading = true;
  bool _busy = false;
  bool _smartOrder = true;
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
      final smartOrder = await AppDatabase.instance.getBoolSetting(
        'anki_smart_order',
        defaultValue: true,
      );
      if (!mounted) return;
      setState(() {
        _decks = decks;
        _smartOrder = smartOrder;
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
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['apkg'],
      );
      picked = result;
    } catch (e) {
      _toast('Could not open the file picker: $e');
      return;
    }
    if (picked.isEmpty) return;
    final file = picked.first;
    if (file.path == null) {
      setState(() => _error = 'Could not read that file path on this device.');
      return;
    }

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
    final scheme = Theme.of(context).colorScheme;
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
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AnkiImporter.deleteDeck(deckId);
    if (mounted) await _load();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return KoePage(
      eyebrow: 'DECKS',
      jpMark: '札',
      topBanner: widget.topBanner,
      actions: widget.headerActions,
      purpose: 'Bring a deck you already own. Koe reads it and keeps it local.',
      scroll: true,
      primary: _busy ? null : 'Import deck',
      onPrimary: _busy ? null : _import,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_busy) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeSurface(
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _phase ?? 'Importing',
                    style: KoeType.body.copyWith(
                      color: scheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(KoeRadius.chip),
                    child: const LinearProgressIndicator(minHeight: 4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KoeSpace.s16),
          ],
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: KoeSpace.s16),
              padding: const EdgeInsets.all(KoeSpace.s12),
              decoration: koeSurface(
                scheme.error.withValues(alpha: 0.12),
                scheme.error.withValues(alpha: 0.45),
                radius: KoeRadius.field,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 18, color: scheme.error),
                  const SizedBox(width: KoeSpace.s8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: KoeType.body.copyWith(
                        color: scheme.onSurface,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: KoeSpace.s24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_decks.isEmpty)
            _empty(scheme)
          else ...[
            Container(
              margin: const EdgeInsets.only(bottom: KoeSpace.s12),
              padding: const EdgeInsets.symmetric(
                horizontal: KoeSpace.s16,
                vertical: KoeSpace.s8,
              ),
              decoration: koeElevatedSurface(
                Theme.of(context).brightness,
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: KoeSpace.s8),
                  Expanded(
                    child: Text(
                      'Smart i+1 card order',
                      style: KoeType.body.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _smartOrder,
                    onChanged: (v) async {
                      setState(() => _smartOrder = v);
                      await AppDatabase.instance
                          .setBoolSetting('anki_smart_order', v);
                    },
                  ),
                ],
              ),
            ),
            for (final deck in _decks) _deckRow(deck, scheme),
          ],
        ],
      ),
    );
  }

  Widget _empty(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.style_outlined, size: 22, color: scheme.onSurfaceVariant),
          const SizedBox(height: KoeSpace.s12),
          Text('No decks yet', style: KoeType.title.copyWith(fontSize: 17)),
          const SizedBox(height: KoeSpace.s4),
          Text(
            'Download an .apkg deck (for example from ankiweb.net) and tap '
            'Import deck below. Cards, furigana, images and audio stay on '
            'this phone.',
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

  Widget _deckRow(_DeckSummary deck, ColorScheme scheme) {
    final brightness = Theme.of(context).brightness;
    final hasWork = deck.due > 0 || deck.fresh > 0;
    final progress = deck.total == 0
        ? 0.0
        : (deck.studied / deck.total).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s12),
      child: KoePressable(
        onTap: () => _study(deck.id, deck.name),
        borderRadius: BorderRadius.circular(KoeRadius.card),
        child: Container(
          decoration: koeElevatedSurface(
            brightness,
            scheme.surfaceContainerLow,
            hasWork ? scheme.primary.withValues(alpha: 0.42) : scheme.outline,
            radius: KoeRadius.card,
          ),
          padding: const EdgeInsets.fromLTRB(
            KoeSpace.s16,
            KoeSpace.s12,
            KoeSpace.s8,
            KoeSpace.s12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deck.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: KoeType.title.copyWith(fontSize: 17),
                        ),
                        const SizedBox(height: KoeSpace.s4),
                        Wrap(
                          spacing: KoeSpace.s8,
                          runSpacing: KoeSpace.s4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (deck.due > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: koeSurface(
                                  scheme.primary.withValues(alpha: 0.14),
                                  scheme.primary.withValues(alpha: 0.4),
                                  radius: KoeRadius.chip,
                                ),
                                child: Text(
                                  '${deck.due} due',
                                  style: KoeType.number.copyWith(
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                            if (deck.fresh > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: koeSurface(
                                  KoeColor.success(brightness)
                                      .withValues(alpha: 0.14),
                                  KoeColor.success(brightness)
                                      .withValues(alpha: 0.4),
                                  radius: KoeRadius.chip,
                                ),
                                child: Text(
                                  '${deck.fresh} new',
                                  style: KoeType.number.copyWith(
                                    color: KoeColor.success(brightness),
                                  ),
                                ),
                              ),
                            if (!hasWork)
                              Text(
                                'resting',
                                style: KoeType.number.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            Text(
                              '· ${deck.total} cards',
                              style: KoeType.number.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Deck actions',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (value) async {
                      if (value == 'study') {
                        _study(deck.id, deck.name);
                      } else if (value == 'browse') {
                        await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (_) => DeckBrowserScreen(
                              deckId: deck.id,
                              deckName: deck.name,
                            ),
                          ),
                        );
                        if (mounted) _load();
                      } else if (value == 'remove') {
                        _remove(deck.id, deck.name);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'study',
                        child: Text('Study now'),
                      ),
                      const PopupMenuItem(
                        value: 'browse',
                        child: Text('Browse cards'),
                      ),
                      PopupMenuItem(
                        value: 'remove',
                        child: Text(
                          'Remove deck',
                          style: TextStyle(color: scheme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: KoeSpace.s8),
              Padding(
                padding: const EdgeInsets.only(right: KoeSpace.s8),
                child: KoeProgressBar(
                  value: progress,
                  height: 4,
                  color: KoeColor.success(brightness),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
