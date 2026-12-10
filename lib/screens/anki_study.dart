import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../data/anki/importer.dart';
import '../data/anki/template.dart';
import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../data/scheduler.dart';
import '../services/fsrs.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/furigana.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';

/// Study one imported Anki deck with FSRS-5 4-grade scheduling, auto-play
/// audio on reveal, 0.75x shadowing, 1-level undo, inline kanji lookup, and
/// `Easy` JLPT kanji auto-marking.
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
  final _scheduler = Scheduler();
  final _recorder = AudioRecorder();
  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;

  var _cards = <_StudyCard>[];
  final _mediaPaths = <String, String?>{};
  int _index = 0;
  int _completedCount = 0;
  bool _revealed = false;
  bool _submitting = false;
  bool _finished = false;
  bool _moreDue = false;
  bool _loading = true;
  String? _error;

  bool _autoPlay = true;
  double _playbackRate = 1.0;
  String? _playingClip;
  List<String> _autoQueue = const [];

  Map<FsrsGrade, String> _intervals = const {
    FsrsGrade.again: '1m',
    FsrsGrade.hard: '6m',
    FsrsGrade.good: '10m',
    FsrsGrade.easy: '16d',
  };

  // Compact in-card shadowing state
  bool _shadowRecording = false;
  Uint8List? _shadowPcm;
  StreamSubscription<Uint8List>? _shadowSub;
  List<int>? _shadowChunks;

  String get _deckKey => 'anki:${widget.deckId}';

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _player = created;
    _completeSub = created.onPlayerComplete.listen((_) async {
      if (!mounted) return;
      if (_autoQueue.isNotEmpty) {
        final next = _autoQueue.first;
        _autoQueue = _autoQueue.sublist(1);
        await _play(next, keepQueue: true);
        return;
      }
      if (_playingClip != null) {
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
    _autoQueue = const [];
    _completeSub?.cancel();
    _shadowSub?.cancel();
    _recorder.dispose();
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
      _completedCount = 0;
      _moreDue = false;
      _shadowPcm = null;
      _shadowRecording = false;
    });
    _scheduler.clearUndo();

    try {
      final db = AppDatabase.instance;
      final autoPlay = await db.getBoolSetting(
        'anki_autoplay',
        defaultValue: true,
      );
      final rows = await db.dueAnkiCards(widget.deckId, limit: 25);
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
        await _prepareCard(loaded.first);
      }
      if (!mounted) return;
      setState(() {
        _autoPlay = autoPlay;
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

  Future<void> _prepareCard(_StudyCard card) async {
    await _resolveMediaForCard(card);
    try {
      final preview = await _scheduler.preview(
        _deckKey,
        '${card.id}',
        now: DateTime.now(),
      );
      if (mounted) {
        setState(() => _intervals = preview);
      }
    } catch (_) {}
  }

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

  List<String> _clipsFor(_CardParts front, _CardParts back) {
    if (back.sounds.isNotEmpty) {
      return [
        ...back.sounds,
        for (final s in front.sounds)
          if (!back.sounds.contains(s)) s,
      ];
    }
    return front.sounds;
  }

  void _reveal() {
    if (_revealed || _cards.isEmpty) return;
    setState(() => _revealed = true);
    if (_autoPlay) {
      final card = _cards[_index];
      final clips = _clipsFor(_parts(card.front), _parts(card.back));
      final playable = [
        for (final c in clips)
          if (_mediaPaths[c] != null) c,
      ];
      if (playable.isNotEmpty) {
        _autoQueue = playable.length > 1 ? playable.sublist(1) : const [];
        _play(playable.first, keepQueue: true);
      }
    }
  }

  Future<void> _toggleAutoPlay() async {
    final next = !_autoPlay;
    setState(() => _autoPlay = next);
    try {
      await AppDatabase.instance.setBoolSetting('anki_autoplay', next);
    } catch (_) {}
  }

  Future<void> _toggleSpeed() async {
    final next = _playbackRate < 0.9 ? 1.0 : 0.75;
    setState(() => _playbackRate = next);
    try {
      await _player?.setPlaybackRate(next);
    } catch (_) {}
  }

  Future<void> _answer(FsrsGrade grade) async {
    if (_submitting || _cards.isEmpty) return;
    setState(() => _submitting = true);

    final card = _cards[_index];
    _autoQueue = const [];
    await _stopShadowIfNeeded();
    await _player?.stop().catchError((_) {});

    try {
      final outcome = await _scheduler.grade(
        _deckKey,
        '${card.id}',
        grade,
        now: DateTime.now(),
        cardTextForKanji: '${card.front}\n${card.back}',
      );

      // Re-queue in-session learning cards (`Again`/`Hard`) if not yet graduated.
      if (outcome.result.isLearningStep && _cards.length < 40) {
        _cards.add(card);
      } else {
        _completedCount++;
      }

      if (outcome.newlyMarkedKanji.isNotEmpty && mounted) {
        _toast(
          'Auto-marked kanji learned: ${outcome.newlyMarkedKanji.join(' ')}',
        );
      }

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
        _playingClip = null;
        _submitting = false;
        _revealed = false;
        _shadowPcm = null;
        if (isDone) {
          _finished = true;
          _moreDue = moreDue;
        } else {
          _index = nextIndex;
        }
      });
      if (!isDone) {
        await _prepareCard(_cards[nextIndex]);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _toast('Could not save that review: $e');
    }
  }

  Future<void> _undo() async {
    if (_submitting || !_scheduler.canUndo) return;
    _autoQueue = const [];
    await _player?.stop().catchError((_) {});
    final undone = await _scheduler.undo();
    if (undone == null || !mounted) return;

    final prevIdx = math.max(0, _index - 1);
    setState(() {
      _finished = false;
      _index = prevIdx;
      _revealed = true;
      _completedCount = math.max(0, _completedCount - 1);
      _playingClip = null;
    });
    if (_cards.isNotEmpty) {
      await _prepareCard(_cards[prevIdx]);
    }
  }

  Future<void> _play(String name, {bool keepQueue = false}) async {
    if (!keepQueue) _autoQueue = const [];
    final path =
        _mediaPaths[name] ?? await AnkiMedia.resolve(widget.deckId, name);
    if (path == null) {
      if (mounted) setState(() => _mediaPaths[name] = null);
      if (!keepQueue) _toast('That clip is missing from the deck.');
      return;
    }
    try {
      final player = _ensurePlayer();
      await player.stop();
      await player.setPlaybackRate(_playbackRate);
      if (mounted) setState(() => _playingClip = name);
      final bytes = await File(path).readAsBytes();
      await player.play(BytesSource(bytes));
    } catch (e) {
      if (mounted) setState(() => _playingClip = null);
      if (!keepQueue) _toast('Could not play the clip: $e');
    }
  }

  Future<void> _toggleShadowRecord() async {
    if (_shadowRecording) {
      await _stopShadowIfNeeded();
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        _toast('Allow microphone permission to record shadowing.');
        return;
      }
      final stream = await _recorder
          .startStream(
            const RecordConfig(
              encoder: AudioEncoder.pcm16bits,
              sampleRate: 16000,
              numChannels: 1,
            ),
          )
          .timeout(const Duration(seconds: 4));
      final chunks = <int>[];
      final sub = stream.listen(chunks.addAll);
      if (!mounted) {
        await sub.cancel();
        return;
      }
      setState(() {
        _shadowRecording = true;
        _shadowPcm = null;
        _shadowSub = sub;
        _shadowChunks = chunks;
      });
    } catch (e) {
      _toast('Microphone unavailable: $e');
    }
  }

  Future<void> _stopShadowIfNeeded() async {
    if (!_shadowRecording) return;
    final sub = _shadowSub;
    final chunks = _shadowChunks;
    _shadowSub = null;
    _shadowChunks = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    await sub?.cancel();
    if (!mounted) return;
    setState(() {
      _shadowRecording = false;
      if (chunks != null && chunks.isNotEmpty) {
        _shadowPcm = Uint8List.fromList(chunks);
      }
    });
  }

  Future<void> _playShadow() async {
    final pcm = _shadowPcm;
    if (pcm == null) return;
    try {
      final player = _ensurePlayer();
      await player.stop();
      await player.setPlaybackRate(1.0);
      await player.play(BytesSource(_wrapWav(pcm, 16000)));
    } catch (_) {}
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
    final scheme = Theme.of(context).colorScheme;

    final actions = <Widget>[
      if (_scheduler.canUndo)
        IconButton(
          tooltip: 'Undo last grade',
          onPressed: _undo,
          icon: const Icon(Icons.undo_rounded, size: 20),
        ),
      IconButton(
        tooltip: _autoPlay ? 'Auto-play audio ON' : 'Auto-play audio OFF',
        onPressed: _toggleAutoPlay,
        icon: Icon(
          _autoPlay ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          size: 20,
          color: _autoPlay ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    ];

    if (_loading) {
      return KoePage(
        eyebrow: eyebrow,
        purpose: 'Opening the deck.',
        actions: actions,
        onEnd: () => Navigator.of(context).pop(),
        scroll: false,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: eyebrow,
        purpose: _error!,
        actions: actions,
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
          ? 'Say it out loud, shadow the audio, then grade yourself.'
          : 'Say it out loud, then reveal to hear native audio.',
      progress: (_index + 1, _cards.length),
      actions: actions,
      scroll: false,
      onEnd: () => Navigator.of(context).pop(),
      exitWarning: '$left ${left == 1 ? 'card' : 'cards'} left in this batch.',
      primary: _revealed ? null : 'Show answer',
      onPrimary: _revealed ? null : _reveal,
      footer: _revealed
          ? FsrsAnswerRow(
              enabled: !_submitting,
              intervals: _intervals,
              onGrade: _answer,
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

    final clips = _clipsFor(frontParts, backParts);
    final images = <String>[
      ...backParts.images,
      for (final img in frontParts.images)
        if (!backParts.images.contains(img)) img,
    ];
    final kanjiChips = DictionaryDatabase.extractKanji(
      '${frontParts.text}\n${backParts.text}',
    );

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
            _soundAndShadowRow(clips, scheme),
          ],
          if (kanjiChips.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ch in kanjiChips.take(6))
                  ActionChip(
                    label: Text(
                      '$ch  辞書',
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => showWordDetailSheet(context, kanjiChar: ch),
                  ),
              ],
            ),
          ],
          if (card.simplified == 1) ...[
            const SizedBox(height: KoeSpace.s12),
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

  Widget _soundAndShadowRow(List<String> names, ColorScheme scheme) {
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
        OutlinedButton(
          onPressed: _toggleSpeed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            side: BorderSide(
              color: _playbackRate < 0.9 ? scheme.primary : scheme.outline,
            ),
            foregroundColor:
                _playbackRate < 0.9 ? scheme.primary : scheme.onSurface,
          ),
          child: Text(_playbackRate < 0.9 ? '0.75×' : '1.0×'),
        ),
        OutlinedButton.icon(
          onPressed: _toggleShadowRecord,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            side: BorderSide(
              color: _shadowRecording ? scheme.primary : scheme.outline,
            ),
            foregroundColor:
                _shadowRecording ? scheme.primary : scheme.onSurface,
          ),
          icon: Icon(
            _shadowRecording ? Icons.stop_rounded : Icons.mic_none_rounded,
            size: 18,
          ),
          label: Text(_shadowRecording ? 'Stop' : 'Shadow'),
        ),
        if (_shadowPcm != null)
          OutlinedButton.icon(
            onPressed: _playShadow,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.hearing_rounded, size: 18),
            label: const Text('Mine'),
          ),
      ],
    );
  }

  Widget _finishedPage(String eyebrow) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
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
              color: KoeColor.success(brightness),
            ),
            const SizedBox(height: KoeSpace.s16),
            Text(
              total == 0 ? 'Nothing due' : '$_completedCount reviewed',
              style: KoeType.display.copyWith(fontSize: 36),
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
          color: playing ? scheme.primary : scheme.outline,
        ),
        foregroundColor: playing ? scheme.primary : scheme.onSurface,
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
    final n =
        text.replaceAll(RegExp(r'\{[^}]*\|[^}]*\}'), 'x').trim().runes.length;
    if (n <= 8) return 48;
    if (n <= 18) return 36;
    if (n <= 44) return 24;
    return 19;
  }

  static double _answerHeadlineSize(String text) {
    final n =
        text.replaceAll(RegExp(r'\{[^}]*\|[^}]*\}'), 'x').trim().runes.length;
    if (n <= 12) return 26;
    if (n <= 28) return 21;
    return 17;
  }
}

typedef _CardParts = ({String text, List<String> sounds, List<String> images});

Uint8List _wrapWav(Uint8List pcm, int sampleRate) {
  final byteRate = sampleRate * 2;
  final header = BytesBuilder();
  void str(String s) => header.add(s.codeUnits);
  void u32(int v) => header.add(
        [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff],
      );
  void u16(int v) => header.add([v & 0xff, (v >> 8) & 0xff]);

  str('RIFF');
  u32(36 + pcm.length);
  str('WAVE');
  str('fmt ');
  u32(16);
  u16(1);
  u16(1);
  u32(sampleRate);
  u32(byteRate);
  u16(2);
  u16(16);
  str('data');
  u32(pcm.length);
  return Uint8List.fromList([...header.toBytes(), ...pcm]);
}
