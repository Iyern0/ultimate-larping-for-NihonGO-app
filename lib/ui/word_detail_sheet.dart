import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../services/tts.dart';
import '../theme.dart';
import 'pitch_accent.dart';
import 'tokens.dart';

/// Opens the Takoboto-style offline dictionary sheet for a word or kanji.
Future<void> showWordDetailSheet(
  BuildContext context, {
  DictWord? word,
  String? kanjiChar,
  String? inflectionNote,
  VoidCallback? onKanjiChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _WordDetailSheet(
      word: word,
      kanjiChar: kanjiChar,
      inflectionNote: inflectionNote,
      onKanjiChanged: onKanjiChanged,
    ),
  );
}

class _WordDetailSheet extends StatefulWidget {
  const _WordDetailSheet({
    this.word,
    this.kanjiChar,
    this.inflectionNote,
    this.onKanjiChanged,
  });

  final DictWord? word;
  final String? kanjiChar;
  final String? inflectionNote;
  final VoidCallback? onKanjiChanged;

  @override
  State<_WordDetailSheet> createState() => _WordDetailSheetState();
}

class _WordDetailSheetState extends State<_WordDetailSheet> {
  bool _loading = true;
  final _kanjiInfos = <DictKanji>[];
  List<DictSentence> _examples = const [];
  List<DictWord> _relatedWords = const [];
  Map<String, String> _learned = const {};
  int? _pitchDownstep;
  bool _savedToDeck = false;
  bool _savingDeck = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dict = DictionaryDatabase.instance;
    final db = AppDatabase.instance;

    try {
      final learned = await db.learnedKanji();
      final chars = <String>[
        if (widget.kanjiChar != null) widget.kanjiChar!,
        if (widget.word != null)
          ...DictionaryDatabase.extractKanji(widget.word!.headword),
      ];
      final uniqueChars = chars.toSet().toList();

      final infos = <DictKanji>[];
      for (final ch in uniqueChars) {
        final info = await dict.getKanji(ch);
        if (info != null) infos.add(info);
      }

      List<DictSentence> examples = const [];
      List<DictWord> related = const [];
      int? pitch = widget.word?.pitch;
      if (widget.word != null) {
        examples = await dict.examplesForWord(widget.word!, limit: 4);
        if (pitch == null) {
          final found = await dict.lookupPitch(
            widget.word!.headword,
            reading: widget.word!.reading,
          );
          pitch = found?.downstep;
        }
      } else if (widget.kanjiChar != null) {
        examples = await dict.examplesForKanji(widget.kanjiChar!, limit: 4);
        related = await dict.wordsForKanji(widget.kanjiChar!, limit: 6);
      }

      if (!mounted) return;
      setState(() {
        _learned = learned;
        _pitchDownstep = pitch;
        _kanjiInfos
          ..clear()
          ..addAll(infos);
        _examples = examples;
        _relatedWords = related;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _saveToMyDeck(DictWord word) async {
    if (_savingDeck || _savedToDeck) return;
    setState(() => _savingDeck = true);
    try {
      final hasKanji = word.kanji != null &&
          word.kanji!.isNotEmpty &&
          word.kanji != word.reading;
      final front = hasKanji ? '{${word.kanji}|${word.reading}}' : word.reading;
      final pitchLine = _pitchDownstep == null ? '' : ' [Pitch $_pitchDownstep]';
      final exLine = _examples.isEmpty
          ? ''
          : '\n${_examples.first.jp}\n${_examples.first.en}';
      final back = '$front\n---\n${word.reading} (${word.romaji})$pitchLine\n${word.gloss}$exLine';
      final res = await AppDatabase.instance.addCustomCard(
        front: front,
        back: back,
      );
      if (!mounted) return;
      setState(() {
        _savingDeck = false;
        _savedToDeck = true;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              res.alreadyExisted
                  ? 'Already in My Speaking Deck'
                  : 'Saved to My Speaking Deck',
            ),
          ),
        );
    } catch (_) {
      if (mounted) setState(() => _savingDeck = false);
    }
  }

  Future<void> _toggleKanji(String ch) async {
    final isLearned = _learned.containsKey(ch);
    if (isLearned) {
      await AppDatabase.instance.unmarkKanji(ch);
    } else {
      await AppDatabase.instance.markKanjiLearned(ch, source: 'manual');
    }
    final next = await AppDatabase.instance.learnedKanji();
    if (!mounted) return;
    setState(() => _learned = next);
    widget.onKanjiChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final word = widget.word;
    final singleChar = widget.kanjiChar;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, controller) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            KoeSpace.s24,
            KoeSpace.s12,
            KoeSpace.s24,
            KoeSpace.s24,
          ),
          child: ListView(
            controller: controller,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: KoeSpace.s16),
                  decoration: BoxDecoration(
                    color: scheme.outline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (word != null) ...[
                if (widget.inflectionNote != null &&
                    widget.inflectionNote!.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: KoeSpace.s12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: koeSurface(
                        scheme.primary.withValues(alpha: 0.14),
                        Colors.transparent,
                        radius: KoeRadius.chip,
                      ),
                      child: Text(
                        widget.inflectionNote!,
                        style: KoeType.label(scheme.primary),
                      ),
                    ),
                  ),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            word.headword,
                            style: KoeType.display.copyWith(fontSize: 36),
                          ),
                          const SizedBox(height: KoeSpace.s4),
                          Text(
                            '${word.reading}  ·  ${word.romaji}',
                            style: KoeType.body.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (word.jlpt != null)
                      _Badge(label: 'N${word.jlpt}', color: scheme.primary),
                  ],
                ),
                const SizedBox(height: KoeSpace.s12),
                Wrap(
                  spacing: KoeSpace.s8,
                  runSpacing: KoeSpace.s8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => TtsService.instance.speak(
                        word.headword,
                        rateMultiplier: 1.0,
                      ),
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      label: const Text('Listen'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => TtsService.instance.speak(
                        word.headword,
                        rateMultiplier: 0.72,
                      ),
                      icon: const Icon(Icons.slow_motion_video_rounded, size: 18),
                      label: const Text('Slow'),
                    ),
                  ],
                ),
                const SizedBox(height: KoeSpace.s12),
                Text(word.gloss, style: KoeType.title.copyWith(fontSize: 18)),
                if (_pitchDownstep != null) ...[
                  const SizedBox(height: KoeSpace.s12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PitchAccentBadge(
                      reading: word.reading,
                      downstep: _pitchDownstep!,
                    ),
                  ),
                ],
                const SizedBox(height: KoeSpace.s16),
                SizedBox(
                  width: double.infinity,
                  child: _savedToDeck
                      ? OutlinedButton.icon(
                          onPressed: null,
                          icon: Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: scheme.primary,
                          ),
                          label: const Text('Saved to My Deck ✓'),
                        )
                      : FilledButton.icon(
                          onPressed: _savingDeck ? null : () => _saveToMyDeck(word),
                          icon: const Icon(Icons.playlist_add_rounded, size: 18),
                          label: const Text('+ Save to My Deck'),
                        ),
                ),
              ] else if (singleChar != null) ...[
                _KanjiHero(
                  char: singleChar,
                  info: _kanjiInfos.isNotEmpty ? _kanjiInfos.first : null,
                  isLearned: _learned.containsKey(singleChar),
                  source: _learned[singleChar],
                  onToggle: () => _toggleKanji(singleChar),
                ),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: KoeSpace.s24),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else ...[
                if (word != null && _kanjiInfos.isNotEmpty) ...[
                  const SizedBox(height: KoeSpace.s24),
                  Text(
                    'KANJI BREAKDOWN & RADICALS',
                    style: KoeType.label(scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  for (final info in _kanjiInfos)
                    _KanjiRow(
                      info: info,
                      isLearned: _learned.containsKey(info.char),
                      source: _learned[info.char],
                      onToggle: () => _toggleKanji(info.char),
                    ),
                ],
                if (_relatedWords.isNotEmpty) ...[
                  const SizedBox(height: KoeSpace.s24),
                  Text(
                    'COMMON WORDS USING $singleChar',
                    style: KoeType.label(scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  for (final rw in _relatedWords)
                    Container(
                      margin: const EdgeInsets.only(bottom: KoeSpace.s8),
                      padding: const EdgeInsets.all(KoeSpace.s12),
                      decoration: koeSurface(
                        scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                        scheme.outline,
                        radius: KoeRadius.field,
                      ),
                      child: Row(
                        children: [
                          Text(
                            rw.headword,
                            style: KoeType.title.copyWith(fontSize: 17),
                          ),
                          const SizedBox(width: KoeSpace.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${rw.reading} (${rw.romaji})',
                                  style: KoeType.body.copyWith(
                                    fontSize: 12,
                                    color: scheme.primary,
                                  ),
                                ),
                                Text(
                                  rw.gloss,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: KoeType.body.copyWith(
                                    fontSize: 13,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (_examples.isNotEmpty) ...[
                  const SizedBox(height: KoeSpace.s24),
                  Text(
                    'EXAMPLE PHRASES',
                    style: KoeType.label(scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  for (final ex in _examples)
                    Container(
                      margin: const EdgeInsets.only(bottom: KoeSpace.s8),
                      padding: const EdgeInsets.all(KoeSpace.s12),
                      decoration: koeSurface(
                        scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                        scheme.outline,
                        radius: KoeRadius.field,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ex.jp,
                                  style: KoeType.body.copyWith(
                                    fontWeight: FontWeight.w600,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: KoeSpace.s4),
                                Text(
                                  ex.en,
                                  style: KoeType.body.copyWith(
                                    fontSize: 13,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Listen to example',
                            onPressed: () => TtsService.instance.speak(ex.jp),
                            icon: const Icon(Icons.volume_up_rounded, size: 19),
                            color: scheme.primary,
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                ] else if (word != null || singleChar != null) ...[
                  const SizedBox(height: KoeSpace.s16),
                  Text(
                    'No example sentences in the offline pack for this entry.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: KoeColor.softHighlight(brightness)
                          .withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _KanjiHero extends StatelessWidget {
  const _KanjiHero({
    required this.char,
    required this.info,
    required this.isLearned,
    required this.source,
    required this.onToggle,
  });

  final String char;
  final DictKanji? info;
  final bool isLearned;
  final String? source;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: koeSurface(
                scheme.surfaceContainerHighest,
                isLearned ? scheme.primary : scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Text(
                char,
                style: KoeType.display.copyWith(
                  fontSize: 44,
                  color: isLearned
                      ? KoeColor.softHighlight(brightness)
                      : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: KoeSpace.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (info != null)
                        _Badge(label: 'JLPT N${info!.jlpt}', color: scheme.primary),
                      if (info != null && info!.strokes > 0) ...[
                        const SizedBox(width: KoeSpace.s8),
                        Text(
                          '${info!.strokes} strokes',
                          style: KoeType.number.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  Text(
                    info?.meanings ?? 'Kanji',
                    style: KoeType.title.copyWith(fontSize: 17),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (info != null && (info!.onyomi.isNotEmpty || info!.kunyomi.isNotEmpty)) ...[
          const SizedBox(height: KoeSpace.s12),
          if (info!.onyomi.isNotEmpty)
            Text(
              'On: ${info!.onyomi}',
              style: KoeType.body.copyWith(fontSize: 13, color: scheme.primary),
            ),
          if (info!.kunyomi.isNotEmpty)
            Text(
              'Kun: ${info!.kunyomi}',
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
        if (info != null && info!.radicals.isNotEmpty) ...[
          const SizedBox(height: KoeSpace.s12),
          Wrap(
            spacing: KoeSpace.s8,
            runSpacing: KoeSpace.s8,
            children: [
              Text(
                'Radicals:',
                style: KoeType.body.copyWith(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              for (final r in info!.radicals)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: koeSurface(
                    scheme.surfaceContainerHighest,
                    scheme.outline,
                    radius: KoeRadius.chip,
                  ),
                  child: Text(r, style: KoeType.body.copyWith(fontSize: 13)),
                ),
            ],
          ),
        ],
        const SizedBox(height: KoeSpace.s16),
        SizedBox(
          width: double.infinity,
          child: isLearned
              ? OutlinedButton.icon(
                  onPressed: onToggle,
                  icon: Icon(Icons.check_circle, color: scheme.primary, size: 18),
                  label: Text(
                    source == 'anki_easy'
                        ? 'Learned (via Anki Easy) · Tap to unmark'
                        : 'Learned · Tap to unmark',
                  ),
                )
              : FilledButton.icon(
                  onPressed: onToggle,
                  icon: const Icon(Icons.add_task, size: 18),
                  label: const Text('Mark Kanji Learned'),
                ),
        ),
      ],
    );
  }
}

class _KanjiRow extends StatelessWidget {
  const _KanjiRow({
    required this.info,
    required this.isLearned,
    required this.source,
    required this.onToggle,
  });

  final DictKanji info;
  final bool isLearned;
  final String? source;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: KoeSpace.s8),
      padding: const EdgeInsets.all(KoeSpace.s12),
      decoration: koeSurface(
        scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        isLearned ? scheme.primary.withValues(alpha: 0.7) : scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                info.char,
                style: KoeType.title.copyWith(fontSize: 26),
              ),
              const SizedBox(width: KoeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.meanings,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.body.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'N${info.jlpt} · ${info.strokes} strokes'
                      '${info.radicals.isEmpty ? '' : ' · Parts: ${info.radicals.join(" ")}'}',
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onToggle,
                child: Text(
                  isLearned ? 'Learned ✓' : '+ Learn',
                  style: TextStyle(
                    color: isLearned ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(KoeRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: KoeType.label(color)),
    );
  }
}
