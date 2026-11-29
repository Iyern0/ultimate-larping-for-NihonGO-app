import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/anki/importer.dart';
import '../data/anki/template.dart';
import '../data/database.dart';
import '../theme.dart';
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

typedef _StudyCard = ({int id, String front, String back, int simplified});

class _AnkiStudyScreenState extends State<AnkiStudyScreen> {
  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;

  var _cards = <_StudyCard>[];
  final _mediaPaths = <String, String?>{};
  int _index = 0;
  int _known = 0;
  bool _revealed = false;
  bool _submitting = false;
  bool _finished = false;
  bool _moreDue = false;
  bool _loading = true;
  String? _error;
  String? _playingClip;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _player = created;
    _completeSub = created.onPlayerComplete.listen((_) {
      if (mounted && _playingClip != null) {
        setState(() => _playingClip = null);
      }
    });
    return created;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _finished = false;
      _revealed = false;
      _index = 0;
      _known = 0;
      _moreDue = false;
    });

    try {
      final rows = await AppDatabase.instance.dueAnkiCards(widget.deckId);
      if (!mounted) return;
      final loaded = <_StudyCard>[
        for (final row in rows)
          (
            id: row['id']! as int,
            front: _ensureClean((row['front'] as String?) ?? ''),
            back: _ensureClean((row['back'] as String?) ?? ''),
            simplified: (row['simplified'] as int?) ?? 0,
          ),
      ];
      if (loaded.isNotEmpty) {
        await _resolveMediaForCard(loaded.first);
      }
      if (!mounted) return;
      setState(() {
        _cards = loaded;
        _loading = false;
        _finished = loaded.isEmpty;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not open this deck: $e';
      });
    }
  }

  /// Defensive fallback if a stored card still holds raw HTML tags.
  static String _ensureClean(String side) {
    if (_rawHtmlRe.hasMatch(side)) {
      return cleanAnkiHtml(side).text;
    }
    return side;
  }

  static final _rawHtmlRe = RegExp(r'<[a-zA-Z/!][^>]*>');

  Future<void> _resolveMediaForCard(_StudyCard card) async {
    final frontParts = _parts(card.front);
    final backParts = _parts(card.back);
    final names = <String>{
      ...frontParts.images,
      ...backParts.images,
      ...frontParts.sounds,
      ...backParts.sounds,
    };
    if (names.isEmpty) return;

    final resolved = <String, String?>{};
    for (final name in names) {
      if (_mediaPaths.containsKey(name)) continue;
      try {
        resolved[name] = await AnkiMedia.resolve(widget.deckId, name);
      } catch (_) {
        resolved[name] = null;
      }
    }
    if (!mounted || resolved.isEmpty) return;
    setState(() => _mediaPaths.addAll(resolved));
  }

  void _reveal() => setState(() => _revealed = true);

  Future<void> _answer(bool correct) async {
    if (_submitting || _cards.isEmpty) return;
    setState(() => _submitting = true);

    final card = _cards[_index];
    await _player?.stop().catchError((_) {});

    try {
      await AppDatabase.instance.recordAnkiCard(card.id, correct: correct);
      final nextIndex = _index + 1;
      final isDone = nextIndex >= _cards.length;
      var moreDue = false;
      if (isDone) {
        final nextBatch =
            await AppDatabase.instance.dueAnkiCards(widget.deckId, limit: 1);
        moreDue = nextBatch.isNotEmpty;
      }
      if (!mounted) return;
      setState(() {
        if (correct) _known++;
        _playingClip = null;
        _submitting = false;
        _revealed = false;
        if (isDone) {
          _finished = true;
          _moreDue = moreDue;
        } else {
          _index = nextIndex;
        }
      });
      if (!isDone) {
        await _resolveMediaForCard(_cards[nextIndex]);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _toast('Could not save that review: $e');
    }
  }

  Future<void> _play(String name) async {
    final path = _mediaPaths[name] ?? await AnkiMedia.resolve(widget.deckId, name);
    if (path == null) {
      if (mounted) setState(() => _mediaPaths[name] = null);
      _toast('That clip is missing from the deck.');
      return;
    }
    try {
      final player = _ensurePlayer();
      await player.stop();
      if (mounted) setState(() => _playingClip = name);
      final bytes = await File(path).readAsBytes();
      await player.play(BytesSource(bytes));
    } catch (e) {
      if (mounted) setState(() => _playingClip = null);
      _toast('Could not play the clip: $e');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final eyebrow = widget.deckName.toUpperCase();

    if (_loading) {
      return KoePage(
        eyebrow: eyebrow,
        purpose: 'Opening the deck.',
        onEnd: () => Navigator.of(context).pop(),
        scroll: false,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: eyebrow,
        purpose: _error!,
        onEnd: () => Navigator.of(context).pop(),
        secondary: OutlinedButton(
          onPressed: _load,
          child: const Text('Retry'),
        ),
        primary: 'Back to decks',
        onPrimary: () => Navigator.of(context).pop(),
        scroll: false,
        child: const SizedBox.shrink(),
      );
    }

    if (_finished) return _finishedPage(eyebrow);

    final card = _cards[_index];
    final left = _cards.length - _index;
    final frontParts = _parts(card.front);
    final backParts = _parts(card.back);

    return KoePage(
      eyebrow: eyebrow,
      purpose: _revealed
          ? 'Say it out loud, then grade yourself.'
          : 'Guess the card, then check.',
      progress: (_index + 1, _cards.length),
      scroll: false,
      onEnd: () => Navigator.of(context).pop(),
      exitWarning: '$left ${left == 1 ? 'card' : 'cards'} left in this batch.',
      primary: _revealed ? null : 'Show answer',
      onPrimary: _revealed ? null : _reveal,
      footer: _revealed
          ? BinaryAnswerRow(
              enabled: !_submitting,
              onMissed: () => _answer(false),
              onKnown: () => _answer(true),
            )
          : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxImageHeight = math.min(220.0, constraints.maxHeight * 0.34);
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _revealed
                      ? _buildAnswerCard(
                          context,
                          card: card,
                          frontParts: frontParts,
                          backParts: backParts,
                          maxImageHeight: maxImageHeight,
                        )
                      : _buildFrontCard(
                          context,
                          frontParts: frontParts,
                          maxImageHeight: maxImageHeight,
                        ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFrontCard(
    BuildContext context, {
    required _CardParts frontParts,
    required double maxImageHeight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = frontParts.text;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: KoeSpace.s16,
        vertical: KoeSpace.s24,
      ),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.card,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final image in frontParts.images) ...[
            _image(image, maxHeight: maxImageHeight),
            if (text.isNotEmpty) const SizedBox(height: KoeSpace.s16),
          ],
          if (text.isNotEmpty)
            FuriganaText(
              text,
              textAlign: TextAlign.center,
              style: KoeType.display.copyWith(fontSize: _sizeFor(text)),
            ),
        ],
      ),
    );
  }

  Widget _buildAnswerCard(
    BuildContext context, {
    required _StudyCard card,
    required _CardParts frontParts,
    required _CardParts backParts,
    required double maxImageHeight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final sections = _splitSections(backParts.text);

    // Separate prompt header and answer body when `<hr>` produced `---` or
    // when the back template omitted `{{FrontSide}}`.
    final String? promptSection;
    final String answerSection;
    if (sections.length > 1) {
      promptSection = sections.first;
      answerSection = sections.sublist(1).join('\n\n');
    } else {
      final backBody = backParts.text;
      final frontText = frontParts.text;
      if (frontText.isNotEmpty && !backBody.startsWith(frontText)) {
        promptSection = frontText;
      } else {
        promptSection = null;
      }
      answerSection = backBody;
    }

    final answerLines = answerSection
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l != '---')
        .toList();

    final primaryAnswer = answerLines.isNotEmpty ? answerLines.first : '';
    final detailLines =
        answerLines.length > 1 ? answerLines.sublist(1) : const <String>[];

    // Collect clips from the answer side plus any front-only clips (audio never
    // autoplays and lives on the answer side).
    final clips = <String>[
      ...backParts.sounds,
      for (final s in frontParts.sounds)
        if (!backParts.sounds.contains(s)) s,
    ];

    // Images from back, plus any front-only images if back omitted FrontSide.
    final images = <String>[
      ...backParts.images,
      for (final img in frontParts.images)
        if (!backParts.images.contains(img)) img,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.card,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (promptSection != null && promptSection.isNotEmpty) ...[
            FuriganaText(
              promptSection,
              textAlign: TextAlign.center,
              style: KoeType.title.copyWith(
                fontSize: math.min(26, _sizeFor(promptSection)),
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: KoeSpace.s16),
            const Divider(height: 1),
            const SizedBox(height: KoeSpace.s16),
          ],
          for (final image in images) ...[
            _image(image, maxHeight: maxImageHeight),
            const SizedBox(height: KoeSpace.s16),
          ],
          if (primaryAnswer.isNotEmpty)
            FuriganaText(
              primaryAnswer,
              textAlign: TextAlign.center,
              style: KoeType.title.copyWith(
                fontSize: _answerHeadlineSize(primaryAnswer),
                height: 1.35,
              ),
            ),
          if (detailLines.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s12),
            for (var i = 0; i < detailLines.length; i++) ...[
              FuriganaText(
                detailLines[i],
                textAlign: TextAlign.center,
                style: KoeType.body.copyWith(
                  fontSize: 15,
                  height: 1.55,
                  color: i == 0 ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
              if (i < detailLines.length - 1) const SizedBox(height: KoeSpace.s8),
            ],
          ],
          if (clips.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s16),
            _soundRow(clips),
          ],
          if (card.simplified == 1) ...[
            const SizedBox(height: KoeSpace.s16),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: KoeSpace.s12,
                vertical: 6,
              ),
              decoration: koeSurface(
                scheme.surfaceContainerHighest,
                scheme.outline,
                radius: KoeRadius.chip,
              ),
              child: Text(
                'SIMPLIFIED',
                style: KoeType.label(scheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _finishedPage(String eyebrow) {
    final scheme = Theme.of(context).colorScheme;
    final total = _cards.length;
    return KoePage(
      eyebrow: eyebrow,
      purpose: total == 0
          ? 'Nothing left in ${widget.deckName} today.'
          : 'Batch finished.',
      primary: 'Back to decks',
      onPrimary: () => Navigator.of(context).pop(),
      secondary: _moreDue
          ? OutlinedButton(
              onPressed: _load,
              child: const Text('Study next batch'),
            )
          : null,
      scroll: false,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              total == 0 ? Icons.check_circle_outline : Icons.done_all,
              size: 44,
              color: KoeColor.matcha,
            ),
            const SizedBox(height: KoeSpace.s16),
            Text(
              total == 0 ? 'Nothing due' : '$_known of $total',
              style: KoeType.display.copyWith(fontSize: 40),
            ),
            const SizedBox(height: KoeSpace.s8),
            Text(
              total == 0
                  ? 'Come back tomorrow, or import another deck.'
                  : (_moreDue
                      ? 'More cards are waiting in this deck whenever you want another round.'
                      : 'All due cards in this batch are done for now.'),
              textAlign: TextAlign.center,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _image(String name, {required double maxHeight}) {
    final resolved = _mediaPaths[name];
    if (resolved == null) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Image.file(
          File(resolved),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _soundRow(List<String> names) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: KoeSpace.s8,
      runSpacing: KoeSpace.s8,
      children: [
        for (var i = 0; i < names.length; i++)
          _soundButton(
            name: names[i],
            label: names.length == 1 ? 'Play' : 'Play ${i + 1}',
            scheme: scheme,
          ),
      ],
    );
  }

  Widget _soundButton({
    required String name,
    required String label,
    required ColorScheme scheme,
  }) {
    final known = _mediaPaths.containsKey(name);
    final path = _mediaPaths[name];
    final missing = known && path == null;
    final playing = _playingClip == name;

    return OutlinedButton.icon(
      onPressed: missing ? null : () => _play(name),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: KoeSpace.s16,
          vertical: KoeSpace.s8,
        ),
        side: BorderSide(
          color: playing ? KoeColor.vermilion : scheme.outline,
        ),
        foregroundColor: playing ? KoeColor.vermilion : scheme.onSurface,
      ),
      icon: Icon(
        missing
            ? Icons.volume_off_outlined
            : (playing ? Icons.graphic_eq_rounded : Icons.volume_up_outlined),
        size: 18,
      ),
      label: Text(missing ? 'Audio missing' : label),
    );
  }

  /// Deck sides are Koe text already, but media markers still sit inside it.
  static _CardParts _parts(String side) {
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
    return (
      text: text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim(),
      sounds: sounds,
      images: images,
    );
  }

  static List<String> _splitSections(String text) {
    final sections = <String>[];
    final current = <String>[];
    for (final line in text.split('\n')) {
      if (line.trim() == '---') {
        final joined = current.join('\n').trim();
        if (joined.isNotEmpty) sections.add(joined);
        current.clear();
      } else {
        current.add(line);
      }
    }
    final tail = current.join('\n').trim();
    if (tail.isNotEmpty) sections.add(tail);
    return sections;
  }

  static final _marker = RegExp(r'\[(sound|img):([^\]]+)\]');

  static double _sizeFor(String text) {
    final n = text.replaceAll(RegExp(r'\{[^}]*\|[^}]*\}'), 'x').trim().runes.length;
    if (n <= 8) return 48;
    if (n <= 18) return 36;
    if (n <= 44) return 24;
    return 19;
  }

  static double _answerHeadlineSize(String text) {
    final n = text.replaceAll(RegExp(r'\{[^}]*\|[^}]*\}'), 'x').trim().runes.length;
    if (n <= 12) return 26;
    if (n <= 28) return 21;
    return 17;
  }
}

typedef _CardParts = ({String text, List<String> sounds, List<String> images});
