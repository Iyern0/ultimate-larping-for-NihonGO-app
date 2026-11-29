import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/anki/importer.dart';
import '../data/database.dart';
import '../ui/card_face.dart';
import '../ui/furigana.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Study one imported deck: front, reveal, then the same binary answer the
/// other drills use. The deck's own scheduling is thrown away on import, so
/// every card here starts fresh in `anki_state`.
class AnkiStudyScreen extends StatefulWidget {
  const AnkiStudyScreen({
    super.key,
    required this.deckId,
    required this.deckName,
  });

  final int deckId;
  final String deckName;

  @override
  State<AnkiStudyScreen> createState() => _AnkiStudyScreenState();
}

class _AnkiStudyScreenState extends State<AnkiStudyScreen> {
  final _player = AudioPlayer();

  var _cards = <({int id, String front, String back, int simplified})>[];
  int _index = 0;
  bool _revealed = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await AppDatabase.instance.dueAnkiCards(widget.deckId);
      if (!mounted) return;
      setState(() {
        _cards = [
          for (final row in rows)
            (
              id: row['id']! as int,
              front: (row['front'] as String?) ?? '',
              back: (row['back'] as String?) ?? '',
              simplified: (row['simplified'] as int?) ?? 0,
            ),
        ];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not open this deck: $e';
      });
    }
  }

  void _reveal() => setState(() => _revealed = true);

  Future<void> _answer(bool correct) async {
    final card = _cards[_index];
    setState(() => _revealed = false);
    await AppDatabase.instance.recordAnkiCard(card.id, correct: correct);
    if (!mounted) return;
    if (_index + 1 >= _cards.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _index += 1);
  }

  Future<void> _play(String name) async {
    final path = await AnkiMedia.resolve(widget.deckId, name);
    if (path == null) {
      _toast('That clip is missing from the deck.');
      return;
    }
    try {
      final bytes = await File(path).readAsBytes();
      await _player.play(BytesSource(bytes));
    } catch (e) {
      _toast('Could not play the clip: $e');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const KoePage(
        eyebrow: 'DECK',
        purpose: 'Opening the deck.',
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_error != null) {
      return KoePage(
        eyebrow: 'DECK',
        purpose: _error!,
        primary: 'Back to decks',
        onPrimary: () => Navigator.of(context).pop(),
        child: const SizedBox.shrink(),
      );
    }
    if (_cards.isEmpty) {
      return KoePage(
        eyebrow: 'DECK',
        purpose: 'Nothing left in ${widget.deckName} today.',
        primary: 'Back to decks',
        onPrimary: () => Navigator.of(context).pop(),
        child: Center(
          child: Text(
            'Come back tomorrow, or import another deck.',
            textAlign: TextAlign.center,
            style: KoeType.body.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final card = _cards[_index];
    final side = _revealed ? card.back : card.front;
    final parts = _parts(side);

    return KoePage(
      eyebrow: widget.deckName.toUpperCase(),
      purpose: _revealed
          ? 'Answer side — say it out loud, then grade yourself.'
          : 'Guess the word, then check.',
      progress: (_index + 1, _cards.length),
      primary: _revealed ? null : 'Show answer',
      onPrimary: _revealed ? null : _reveal,
      footer: _revealed
          ? BinaryAnswerRow(
              onMissed: () => _answer(false),
              onKnown: () => _answer(true),
            )
          : null,
      exitWarning: 'Leave the deck? Your place is kept.',
      child: _revealed
          ? SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: KoeSpace.s16),
                  FuriganaText(
                    parts.text,
                    textAlign: TextAlign.center,
                    style: KoeType.title.copyWith(fontSize: _sizeFor(parts.text)),
                  ),
                  for (final image in parts.images) ...[
                    const SizedBox(height: KoeSpace.s16),
                    _image(image),
                  ],
                  if (parts.sounds.isNotEmpty) ...[
                    const SizedBox(height: KoeSpace.s16),
                    _soundRow(parts.sounds),
                  ],
                  if (card.simplified == 1) ...[
                    const SizedBox(height: KoeSpace.s16),
                    Text(
                      'Some formatting in this card was simplified.',
                      textAlign: TextAlign.center,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: KoeSpace.s16),
                ],
              ),
            )
          : Column(
              children: [
                const Spacer(),
                FuriganaText(
                  parts.text,
                  textAlign: TextAlign.center,
                  style: KoeType.display.copyWith(fontSize: _sizeFor(parts.text)),
                ),
                for (final image in parts.images) ...[
                  const SizedBox(height: KoeSpace.s16),
                  _image(image),
                ],
                const Spacer(),
              ],
            ),
    );
  }

  Widget _image(String name) {
    final path = _mediaCache[name];
    return FutureBuilder<String?>(
      future: path != null ? Future.value(path) : AnkiMedia.resolve(widget.deckId, name),
      builder: (context, snapshot) {
        final resolved = snapshot.data;
        if (resolved == null) return const SizedBox.shrink();
        _mediaCache[name] = resolved;
        return ClipRRect(
          borderRadius: BorderRadius.circular(KoeRadius.field),
          child: Image.file(
            File(resolved),
            errorBuilder: (context, error, stack) => const SizedBox.shrink(),
          ),
        );
      },
    );
  }

  Widget _soundRow(List<String> names) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: KoeSpace.s8,
      runSpacing: KoeSpace.s8,
      children: [
        for (final name in names)
          OutlinedButton.icon(
            onPressed: () => _play(name),
            icon: const Icon(Icons.volume_up_outlined, size: 18),
            label: const Text('Play clip'),
          ),
      ],
    );
  }

  final _mediaCache = <String, String>{};

  /// Deck sides are Koe text already, but media markers still sit inside it.
  static ({String text, List<String> sounds, List<String> images}) _parts(String side) {
    final sounds = <String>[];
    final images = <String>[];
    final text = side.replaceAllMapped(_marker, (m) {
      if (m[1] == 'sound') {
        sounds.add(m[2]!);
      } else {
        images.add(m[2]!);
      }
      return '';
    });
    return (text: text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim(), sounds: sounds, images: images);
  }

  static final _marker = RegExp(r'\[(sound|img):([^\]]+)\]');

  static double _sizeFor(String text) {
    final n = text.replaceAll(RegExp(r'\{[^}]*\|[^}]*\}'), 'x').trim().runes.length;
    if (n <= 8) return 56;
    if (n <= 18) return 40;
    if (n <= 44) return 27;
    return 21;
  }
}
