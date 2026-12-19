import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../data/anki/importer.dart';
import '../data/anki/template.dart';
import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../data/scheduler.dart';
import '../services/fsrs.dart';
import '../services/tts.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/furigana.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/pitch_accent.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';

enum _AnkiStudyMode { standard, listen, speak }

/// Study one imported or custom Anki deck with FSRS-5 4-grade scheduling,
/// selective Easy kanji picking, pitch accent, spoken chunks, Speed Focus
/// countdown, Audio-First Listening mode, Reverse Speaking mode, and 3-word
/// mini-story output at batch completion.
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
  _AnkiStudyMode _studyMode = _AnkiStudyMode.standard;

  // P2 Speed Focus countdown (`0` = off, `5` or `7` seconds)
  int _speedFocusSec = 0;
  int _focusMillisLeft = 0;
  Timer? _focusTimer;

  // P1 Pitch & V3 Spoken Chunks for the active card
  ({String reading, int downstep})? _cardPitch;
  List<DictSentence> _cardChunks = const [];

  // V5 Mini-story words collected from this batch
  final List<String> _reviewedWords = [];

  Map<FsrsGrade, String> _intervals = const {
    FsrsGrade.again: '1m',
    FsrsGrade.hard: '6m',
    FsrsGrade.good: '10m',
    FsrsGrade.easy: '16d',
  };

  // Compact in-card shadowing / mini-story mic state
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
    _focusTimer?.cancel();
    _autoQueue = const [];
    _completeSub?.cancel();
    _shadowSub?.cancel();
    _recorder.dispose().catchError((_) {});
    _player?.dispose().catchError((_) {});
    super.dispose();
  }

  Future<void> _load() async {
    _stopFocusTimer();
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
      _reviewedWords.clear();
    });
    _scheduler.clearUndo();

    try {
      final db = AppDatabase.instance;
      final autoPlay = await db.getBoolSetting(
        'anki_autoplay',
        defaultValue: true,
      );
      final smartOrder = await db.getBoolSetting(
        'anki_smart_order',
        defaultValue: true,
      );
      final speedSec = await db.getIntSetting(
        'anki_speed_focus_sec',
        defaultValue: 0,
      );
      final modeRaw = await db.getSetting('anki_study_mode');
      final mode = _AnkiStudyMode.values.firstWhere(
        (m) => m.name == modeRaw,
        orElse: () => _AnkiStudyMode.standard,
      );

      final rows = await db.dueAnkiCardsSmart(
        widget.deckId,
        limit: 25,
        smartOrder: smartOrder,
      );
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
      _autoPlay = autoPlay;
      _speedFocusSec = speedSec;
      _studyMode = mode;

      if (loaded.isNotEmpty) {
        await _prepareCard(loaded.first);
      }
      if (!mounted) return;
      setState(() {
        _cards = loaded;
        _loading = false;
        _finished = loaded.isEmpty;
      });
      if (loaded.isNotEmpty) {
        _onCardPresented(loaded.first);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not open this deck: $e';
      });
    }
  }

  Future<void> _prepareCard(_StudyCard card) async {
    _cardPitch = null;
    _cardChunks = const [];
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

    try {
      final frontPlain = _plainHeadword(_parts(card.front).text);
      final backPlain = _plainHeadword(_parts(card.back).text);
      final dict = DictionaryDatabase.instance;
      final pitch = await dict.lookupPitch(
        frontPlain,
        reading: _extractKanaLine(backPlain),
      );
      final chunks = await dict.spokenChunksForText(card.front, limit: 2);
      if (mounted) {
        setState(() {
          _cardPitch = pitch;
          _cardChunks = chunks;
        });
      }
    } catch (_) {}
  }

  void _onCardPresented(_StudyCard card) {
    _startFocusTimer();
    if (_studyMode == _AnkiStudyMode.listen) {
      final clips = _clipsFor(_parts(card.front), _parts(card.back));
      final playable = [
        for (final c in clips)
          if (_mediaPaths[c] != null) c,
      ];
      if (playable.isNotEmpty) {
        _autoQueue = playable.length > 1 ? playable.sublist(1) : const [];
        _play(playable.first, keepQueue: true);
      } else {
        TtsService.instance.speak(
          _ttsTargetForCard(card),
          rateMultiplier: _playbackRate,
        );
      }
    }
  }

  void _startFocusTimer() {
    _stopFocusTimer();
    if (_speedFocusSec <= 0 || _revealed || _finished) return;
    _focusMillisLeft = _speedFocusSec * 1000;
    _focusTimer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (!mounted || _revealed || _finished) {
        t.cancel();
        return;
      }
      if (_focusMillisLeft <= 200) {
        t.cancel();
        setState(() => _focusMillisLeft = 0);
        _reveal();
      } else {
        setState(() => _focusMillisLeft -= 200);
      }
    });
  }

  void _stopFocusTimer() {
    _focusTimer?.cancel();
    _focusTimer = null;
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
    HapticFeedback.selectionClick();
    _stopFocusTimer();
    setState(() => _revealed = true);
    if (_autoPlay && _studyMode != _AnkiStudyMode.listen) {
      final card = _cards[_index];
      final clips = _clipsFor(_parts(card.front), _parts(card.back));
      final playable = [
        for (final c in clips)
          if (_mediaPaths[c] != null) c,
      ];
      if (playable.isNotEmpty) {
        _autoQueue = playable.length > 1 ? playable.sublist(1) : const [];
        _play(playable.first, keepQueue: true);
      } else {
        TtsService.instance.speak(
          _ttsTargetForCard(card),
          rateMultiplier: _playbackRate,
        );
      }
    }
  }

  String _ttsTargetForCard(_StudyCard card) {
    final frontLine = _plainHeadword(_parts(card.front).text);
    if (frontLine.isNotEmpty) return frontLine;
    return _plainHeadword(_parts(card.back).text);
  }

  Future<void> _toggleAutoPlay() async {
    final next = !_autoPlay;
    setState(() => _autoPlay = next);
    try {
      await AppDatabase.instance.setBoolSetting('anki_autoplay', next);
    } catch (_) {}
  }

  Future<void> _cycleSpeedFocus() async {
    final next = switch (_speedFocusSec) {
      0 => 5,
      5 => 7,
      _ => 0,
    };
    setState(() => _speedFocusSec = next);
    if (next == 0) {
      _stopFocusTimer();
    } else if (!_revealed && !_finished) {
      _startFocusTimer();
    }
    try {
      await AppDatabase.instance.setSetting('anki_speed_focus_sec', '$next');
    } catch (_) {}
  }

  Future<void> _setStudyMode(_AnkiStudyMode mode) async {
    if (mode == _studyMode) return;
    setState(() => _studyMode = mode);
    try {
      await AppDatabase.instance.setSetting('anki_study_mode', mode.name);
    } catch (_) {}
    if (!_revealed && !_finished && _cards.isNotEmpty) {
      _onCardPresented(_cards[_index]);
    }
  }

  Future<void> _toggleSpeed() async {
    final next = _playbackRate < 0.9 ? 1.0 : 0.75;
    setState(() => _playbackRate = next);
    try {
      await _player?.setPlaybackRate(next);
    } catch (_) {}
  }

  Future<List<String>> _pickKanjiToMark(List<String> unlearned) async {
    final selected = <String>{};
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final soft = KoeColor.softHighlight(Theme.of(ctx).brightness);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                KoeSpace.s24,
                KoeSpace.s16,
                KoeSpace.s24,
                KoeSpace.s24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Which kanji do you know?',
                          style: KoeType.title.copyWith(fontSize: 18),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            if (selected.length == unlearned.length) {
                              selected.clear();
                            } else {
                              selected
                                ..clear()
                                ..addAll(unlearned);
                            }
                          });
                        },
                        child: Text(
                          selected.length == unlearned.length
                              ? 'Clear'
                              : 'Select all',
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Tap the kanji you want to mark learned in JLPT Kanji.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final ch in unlearned)
                        InkWell(
                          borderRadius: BorderRadius.circular(KoeRadius.field),
                          onTap: () {
                            setSheetState(() {
                              if (!selected.add(ch)) {
                                selected.remove(ch);
                              }
                            });
                          },
                          child: Container(
                            width: 56,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: koeSurface(
                              selected.contains(ch)
                                  ? scheme.primary.withValues(alpha: 0.2)
                                  : scheme.surfaceContainerHighest,
                              selected.contains(ch)
                                  ? scheme.primary
                                  : scheme.outline,
                              radius: KoeRadius.field,
                            ),
                            child: Text(
                              ch,
                              style: KoeType.title.copyWith(
                                fontSize: 26,
                                color: selected.contains(ch)
                                    ? soft
                                    : scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              Navigator.of(ctx).pop(const <String>[]),
                          child: const Text('Skip'),
                        ),
                      ),
                      const SizedBox(width: KoeSpace.s8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(ctx).pop(selected.toList()),
                          child: Text(
                            selected.isEmpty
                                ? 'Done'
                                : 'Mark ${selected.length} learned',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    return result ?? const <String>[];
  }

  Future<void> _answer(FsrsGrade grade) async {
    if (_submitting || _cards.isEmpty) return;
    HapticFeedback.lightImpact();
    _stopFocusTimer();
    setState(() => _submitting = true);

    final card = _cards[_index];
    _autoQueue = const [];
    await _stopShadowIfNeeded();
    await _player?.stop().catchError((_) {});

    var selectedKanji = const <String>[];
    if (grade == FsrsGrade.easy) {
      final candidates =
          DictionaryDatabase.extractKanji('${card.front}\n${card.back}');
      if (candidates.isNotEmpty) {
        final learned = await AppDatabase.instance.learnedKanji();
        final unlearned = [
          for (final ch in candidates)
            if (!learned.containsKey(ch)) ch,
        ];
        if (unlearned.isNotEmpty && mounted) {
          selectedKanji = await _pickKanjiToMark(unlearned);
        }
      }
    }

    if (!mounted) return;

    try {
      final outcome = await _scheduler.grade(
        _deckKey,
        '${card.id}',
        grade,
        now: DateTime.now(),
        kanjiToMark: selectedKanji,
      );

      final headword = _parts(card.front).text.split('\n').first.trim();
      if (headword.isNotEmpty && !_reviewedWords.contains(headword)) {
        _reviewedWords.add(headword);
      }

      if (outcome.result.isLearningStep && _cards.length < 40) {
        _cards.add(card);
      } else {
        _completedCount++;
      }

      if (outcome.newlyMarkedKanji.isNotEmpty && mounted) {
        _toast(
          'Marked kanji learned: ${outcome.newlyMarkedKanji.join(' ')}',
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
        if (mounted) _onCardPresented(_cards[nextIndex]);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _toast('Could not save that review: $e');
    }
  }

  Future<void> _undo() async {
    if (_submitting || !_scheduler.canUndo) return;
    _stopFocusTimer();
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
        _toast('Allow microphone permission to record.');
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
        tooltip: _speedFocusSec == 0
            ? 'Speed focus OFF'
            : 'Speed focus ${_speedFocusSec}s',
        onPressed: _cycleSpeedFocus,
        icon: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 20,
              color:
                  _speedFocusSec > 0 ? scheme.primary : scheme.onSurfaceVariant,
            ),
            if (_speedFocusSec > 0)
              Positioned(
                bottom: 0,
                right: 0,
                child: Text(
                  '$_speedFocusSec',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ),
          ],
        ),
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

    final String purpose;
    if (_revealed) {
      purpose = 'Say it out loud, check pitch & chunks, then grade yourself.';
    } else if (_studyMode == _AnkiStudyMode.listen) {
      purpose = 'Listen first, repeat out loud, then reveal the text.';
    } else if (_studyMode == _AnkiStudyMode.speak) {
      purpose = 'Say the Japanese out loud from the meaning, then check.';
    } else {
      purpose = 'Say it out loud, then reveal to hear native audio.';
    }

    return KoePage(
      eyebrow: eyebrow,
      purpose: purpose,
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
      child: Column(
        children: [
          SegmentedButton<_AnkiStudyMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _AnkiStudyMode.standard,
                label: Text('Standard'),
              ),
              ButtonSegment(
                value: _AnkiStudyMode.listen,
                label: Text('Listen'),
              ),
              ButtonSegment(
                value: _AnkiStudyMode.speak,
                label: Text('Speak'),
              ),
            ],
            selected: {_studyMode},
            onSelectionChanged: (s) => _setStudyMode(s.first),
          ),
          if (_speedFocusSec > 0 && !_revealed) ...[
            const SizedBox(height: KoeSpace.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (_focusMillisLeft / (_speedFocusSec * 1000))
                    .clamp(0.0, 1.0),
                minHeight: 3,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(scheme.primary),
              ),
            ),
          ],
          const SizedBox(height: KoeSpace.s12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxImageHeight =
                    math.min(200.0, constraints.maxHeight * 0.34);
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          child: KeyedSubtree(
                            key: ValueKey('${card.id}-$_revealed'),
                            child: _revealed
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
                                    backParts: backParts,
                                    maxImageHeight: maxImageHeight,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrontCard(
    BuildContext context, {
    required _CardParts frontParts,
    required _CardParts backParts,
    required double maxImageHeight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = frontParts.text;
    final clips = _clipsFor(frontParts, backParts);
    final playable = [
      for (final c in clips)
        if (_mediaPaths[c] != null) c,
    ];

    final brightness = Theme.of(context).brightness;
    // V1 Audio-First Listening Mode
    if (_studyMode == _AnkiStudyMode.listen && playable.isNotEmpty) {
      return KoeStackedCard(
        decoration: koeHeroSurface(brightness, scheme),
        padding: const EdgeInsets.symmetric(
          horizontal: KoeSpace.s16,
          vertical: KoeSpace.s32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KoeVoiceWave(
              active: _playingClip != null,
              color: scheme.primary,
              bars: 7,
              height: 30,
            ),
            const SizedBox(height: KoeSpace.s16),
            Text(
              'Listen & repeat out loud',
              textAlign: TextAlign.center,
              style: KoeType.pageTitle.copyWith(fontSize: 22),
            ),
            const SizedBox(height: KoeSpace.s16),
            OutlinedButton.icon(
              onPressed: () => _play(playable.first),
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Replay audio'),
            ),
          ],
        ),
      );
    }

    // V2 Reverse Speaking Mode (English cue -> speak Japanese)
    if (_studyMode == _AnkiStudyMode.speak) {
      final cue = _extractEnglishCue(frontParts.text, backParts.text);
      final vermilion = KoeColor.vermilion(brightness);
      return KoeStackedCard(
        decoration: koeHeroSurface(brightness, scheme),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'SAY IN JAPANESE',
                  style: KoeType.label(scheme.primary),
                ),
                if (_shadowRecording) ...[
                  const SizedBox(width: KoeSpace.s8),
                  KoeVoiceWave(
                    active: true,
                    color: vermilion,
                    bars: 4,
                    height: 14,
                  ),
                ],
              ],
            ),
            const SizedBox(height: KoeSpace.s12),
            Text(
              cue,
              textAlign: TextAlign.center,
              style: KoeType.pageTitle.copyWith(fontSize: 24, height: 1.3),
            ),
            const SizedBox(height: KoeSpace.s16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: KoeSpace.s8,
              runSpacing: KoeSpace.s8,
              children: [
                OutlinedButton.icon(
                  onPressed: _toggleShadowRecord,
                  style: _shadowRecording
                      ? OutlinedButton.styleFrom(
                          side: BorderSide(color: vermilion),
                          foregroundColor: vermilion,
                        )
                      : null,
                  icon: Icon(
                    _shadowRecording
                        ? Icons.stop_rounded
                        : Icons.mic_none_rounded,
                    size: 18,
                  ),
                  label: Text(_shadowRecording ? 'Stop' : 'Speak'),
                ),
                if (_shadowPcm != null)
                  OutlinedButton.icon(
                    onPressed: _playShadow,
                    icon: const Icon(Icons.hearing_rounded, size: 18),
                    label: const Text('Mine'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    // Standard Mode
    return KoeStackedCard(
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

    return KoeStackedCard(
      padding: const EdgeInsets.all(KoeSpace.s24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (promptSection != null && promptSection.isNotEmpty) ...[
            TappableJpText(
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
            TappableJpText(
              primaryAnswer,
              textAlign: TextAlign.center,
              style: KoeType.title.copyWith(
                fontSize: _answerHeadlineSize(primaryAnswer),
                height: 1.35,
              ),
            ),
          if (_cardPitch != null) ...[
            const SizedBox(height: KoeSpace.s12),
            PitchAccentBadge(
              reading: _cardPitch!.reading,
              downstep: _cardPitch!.downstep,
            ),
          ],
          if (detailLines.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s12),
            for (var i = 0; i < detailLines.length; i++) ...[
              TappableJpText(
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
          if (_cardChunks.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s16),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'SPOKEN CHUNKS',
                style: KoeType.label(scheme.primary),
              ),
            ),
            const SizedBox(height: KoeSpace.s8),
            for (final chunk in _cardChunks)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: KoeSpace.s8),
                padding: const EdgeInsets.all(KoeSpace.s12),
                decoration: koeSurface(
                  scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  scheme.outline,
                  radius: KoeRadius.field,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TappableJpText(
                      chunk.jp,
                      style: KoeType.body.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      chunk.en,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: KoeSpace.s12),
          _soundAndShadowRow(
            clips,
            scheme,
            ttsFallback: _ttsTargetForCard(card),
          ),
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

  Widget _soundAndShadowRow(
    List<String> names,
    ColorScheme scheme, {
    required String ttsFallback,
  }) {
    final hasPlayableClip = names.any((n) => _mediaPaths[n] != null);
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
        if (!hasPlayableClip && ttsFallback.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => TtsService.instance.speak(
              ttsFallback,
              rateMultiplier: _playbackRate,
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.record_voice_over_rounded, size: 18),
            label: const Text('Read aloud'),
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
    final storyWords = _reviewedWords.take(3).toList();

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
      scroll: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: KoeSpace.s16),
          Icon(
            total == 0 ? Icons.check_circle_outline : Icons.done_all,
            size: 44,
            color: KoeColor.success(brightness),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text(
            total == 0 ? 'Nothing due' : '$_completedCount reviewed',
            style: KoeType.hero.copyWith(fontSize: 32),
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
          if (storyWords.length >= 3) ...[
            const SizedBox(height: KoeSpace.s24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeHeroSurface(brightness, scheme),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MINI-STORY CHALLENGE',
                    style: KoeType.label(scheme.primary),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  Text(
                    'Say 1 natural Japanese sentence out loud using these 3 words:',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KoeSpace.s12),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final w in storyWords)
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
                          child: FuriganaText(
                            w,
                            style: KoeType.body.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s12),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _toggleShadowRecord,
                        icon: Icon(
                          _shadowRecording
                              ? Icons.stop_rounded
                              : Icons.mic_none_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _shadowRecording ? 'Stop' : 'Record sentence',
                        ),
                      ),
                      if (_shadowPcm != null)
                        OutlinedButton.icon(
                          onPressed: _playShadow,
                          icon: const Icon(Icons.hearing_rounded, size: 18),
                          label: const Text('Hear mine'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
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

  static String _plainHeadword(String text) => text
      .replaceAll(RegExp(r'\{([^{}|]+)\|[^{}|]+\}'), r'$1')
      .split('\n')
      .first
      .trim();

  static String? _extractKanaLine(String backText) {
    for (final line in backText.split('\n')) {
      final t = line.trim();
      if (t.isEmpty || t == '---') continue;
      final clean = t.split(' ').first.trim();
      if (RegExp(r'^[\u3040-\u30FFー]+$').hasMatch(clean)) {
        return clean;
      }
    }
    return null;
  }

  static String _extractEnglishCue(String frontText, String backText) {
    final sections = _splitSections(backText);
    final body = sections.length > 1 ? sections.sublist(1).join('\n') : backText;
    final lines = body
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l != '---' && l != frontText.trim())
        .toList();
    for (final line in lines) {
      if (RegExp(r'[A-Za-z]').hasMatch(line)) {
        return line;
      }
    }
    return lines.isNotEmpty ? lines.first : frontText;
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
