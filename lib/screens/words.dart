import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database.dart';
import '../data/library.dart';
import '../services/fsrs.dart';
import '../services/tts.dart';
import '../theme.dart';
import '../ui/furigana.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../widgets.dart';

const _levels = ['All', 'N5', 'N4', 'N3', 'N2', 'N1'];

/// The vocabulary bank: 7,811 words, filtered by JLPT level, graded with FSRS.
class WordsScreen extends StatefulWidget {
  const WordsScreen({super.key, this.topBanner});

  final Widget? topBanner;

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> {
  Library? _library;
  String? _error;
  String _level = 'All';
  String _query = '';
  Set<String> _seen = const {};
  int _due = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final library = await Library.load();
      final db = await AppDatabase.instance.db;
      final seen = await db.query(
        'card_state',
        columns: ['card_id'],
        where: "deck = 'word'",
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      final due = await db.rawQuery(
        "SELECT COUNT(*) AS n FROM card_state WHERE deck = 'word' AND due_at IS NOT NULL AND due_at <= ?",
        [now],
      );
      if (!mounted) return;
      setState(() {
        _library = library;
        _seen = {for (final row in seen) row['card_id'] as String};
        _due = (due.first['n'] as int?) ?? 0;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  List<LibraryWord> get _visible {
    final library = _library;
    if (library == null) return const [];
    final level = _level == 'All' ? null : _level;
    var words = library.wordsAt(level);
    final query = _query.trim();
    if (query.isNotEmpty) {
      words = words
          .where(
            (w) =>
                w.word.contains(query) ||
                w.reading.contains(query) ||
                w.meanings
                    .any((m) => m.toLowerCase().contains(query.toLowerCase())),
          )
          .toList(growable: false);
    }
    return words;
  }

  Future<void> _study() async {
    final library = _library;
    if (library == null) return;
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!mounted) return;
    final dueRows = await db.rawQuery(
      "SELECT card_id FROM card_state WHERE deck = 'word' AND due_at IS NOT NULL AND due_at <= ? "
      'ORDER BY due_at LIMIT 20',
      [now],
    );
    final byId = {for (final w in library.words) w.id: w};
    final queue = [
      for (final row in dueRows)
        if (byId[row['card_id'] as String] != null)
          byId[row['card_id'] as String]!,
    ];
    if (queue.isEmpty) {
      queue.addAll(library.words.where((w) => !_seen.contains(w.id)).take(20));
    }
    if (queue.isEmpty) return;
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WordStudyScreen(
          words: queue,
          level: _level == 'All' ? null : _level,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final library = _library;
    final words = _visible;
    return KoePage(
      eyebrow: 'WORDS',
      jpMark: '語',
      topBanner: widget.topBanner,
      purpose: 'Thousands of words, one deck at a time.',
      scroll: false,
      actions: [
        IconButton(
          tooltip: 'Search',
          onPressed: () async {
            final query = await showSearch<String?>(
              context: context,
              delegate: _WordSearchDelegate(words: library?.words ?? const []),
            );
            if (query != null && mounted) setState(() => _query = query);
          },
          icon: const Icon(Icons.search_rounded),
        ),
      ],
      primary: 'Study $_due due',
      onPrimary: library != null ? _study : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _levels.length,
              separatorBuilder: (_, _) => const SizedBox(width: KoeSpace.s8),
              itemBuilder: (context, i) {
                final level = _levels[i];
                return ChoiceChip(
                  label: Text(level),
                  selected: _level == level,
                  onSelected: (_) => setState(() => _level = level),
                );
              },
            ),
          ),
          const SizedBox(height: KoeSpace.s12),
          if (_query.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '“$_query” · ${words.length} words',
                      style: KoeType.label(scheme.onSurfaceVariant),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _query = ''),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyNote(
                      icon: Icons.error_outline,
                      title: 'Could not open Word Bank',
                      body: _error!,
                    ),
                    const SizedBox(height: KoeSpace.s12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else if (library == null)
            const Expanded(
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: words.length,
                separatorBuilder: (_, _) => const SizedBox(height: KoeSpace.s8),
                itemBuilder: (context, i) {
                  final word = words[i];
                  return _WordRow(
                    word: word,
                    seen: _seen.contains(word.id),
                    onTap: () => _openWord(word),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openWord(LibraryWord word) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WordSheet(word: word),
    );
    if (mounted) _load();
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.word,
    required this.seen,
    required this.onTap,
  });

  final LibraryWord word;
  final bool seen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(
          color: seen ? scheme.primary.withValues(alpha: 0.4) : scheme.outline,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KoeSpace.s16,
            vertical: KoeSpace.s12,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: koeSurface(
                  seen
                      ? scheme.primary.withValues(alpha: 0.14)
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                  seen ? scheme.primary.withValues(alpha: 0.4) : scheme.outline,
                  radius: 8,
                ),
                child: Text(
                  word.level,
                  style: KoeType.label(
                    seen ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: KoeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      word.word,
                      style: KoeType.title.copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [word.reading, word.gloss]
                          .where((s) => s.isNotEmpty)
                          .join('  ·  '),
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
              if (seen) ...[
                const SizedBox(width: KoeSpace.s8),
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: KoeColor.success(brightness),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Word detail sheet with the four FSRS grades at the bottom.
class WordSheet extends StatefulWidget {
  const WordSheet({super.key, required this.word});

  final LibraryWord word;

  @override
  State<WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends State<WordSheet> {
  bool _revealed = false;

  Future<void> _grade(FsrsGrade grade) async {
    HapticFeedback.lightImpact();
    await AppDatabase.instance.recordWord(widget.word.id, grade);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final word = widget.word;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          KoeSpace.s24,
          0,
          KoeSpace.s24,
          KoeSpace.s24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(word.word, style: KoeType.display.copyWith(fontSize: 44)),
                      const SizedBox(height: KoeSpace.s4),
                      Text(
                        [word.reading, word.romaji]
                            .where((s) => s.isNotEmpty)
                            .join('  ·  '),
                        style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Listen',
                  onPressed: () => TtsService.instance.speak(word.word),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ],
            ),
            const SizedBox(height: KoeSpace.s16),
            if (!_revealed)
              FilledButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _revealed = true);
                },
                child: const Text('Show the meaning'),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(KoeSpace.s16),
                decoration: koeElevatedSurface(
                  brightness,
                  scheme.surfaceContainerHigh.withValues(alpha: 0.45),
                  scheme.outline,
                  radius: KoeRadius.field,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      word.gloss,
                      style: KoeType.title.copyWith(fontSize: 20),
                    ),
                    if (word.examples.isNotEmpty)
                      const SizedBox(height: KoeSpace.s12),
                    for (final example in word.examples.take(2)) ...[
                      FuriganaText(
                        example.furigana.isNotEmpty
                            ? example.furigana
                            : example.japanese,
                        style: KoeType.body,
                      ),
                      if (example.english.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: 2,
                            bottom: KoeSpace.s8,
                          ),
                          child: Text(
                            example.english,
                            style: KoeType.body.copyWith(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: KoeSpace.s16),
              Text(
                'How did that feel?',
                style: KoeType.label(scheme.onSurfaceVariant),
              ),
              const SizedBox(height: KoeSpace.s8),
              _WordGradeRow(onGrade: _grade),
            ],
          ],
        ),
      ),
    );
  }
}

/// The due queue: meaning first, then the word.
class WordStudyScreen extends StatefulWidget {
  const WordStudyScreen({super.key, required this.words, this.level});

  final List<LibraryWord> words;
  final String? level;

  @override
  State<WordStudyScreen> createState() => _WordStudyScreenState();
}

class _WordStudyScreenState extends State<WordStudyScreen> {
  int _index = 0;
  bool _revealed = false;
  final _graded = <String, FsrsGrade>{};

  LibraryWord get _word => widget.words[_index];
  bool get _done => _index >= widget.words.length;

  Future<void> _grade(FsrsGrade grade) async {
    HapticFeedback.lightImpact();
    await AppDatabase.instance.recordWord(_word.id, grade);
    _graded[_word.id] = grade;
    setState(() {
      _index++;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return KoePage(
      eyebrow: 'WORDS${widget.level == null ? '' : ' · ${widget.level}'}',
      purpose: 'Say the meaning before you flip.',
      progress: (_index, widget.words.length),
      scroll: false,
      onEnd: () => Navigator.of(context).pop(),
      footer: _done
          ? FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            )
          : (!_revealed
              ? FilledButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _revealed = true);
                  },
                  child: const Text('Show the meaning'),
                )
              : _WordGradeRow(onGrade: _grade)),
      child: _done
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: KoeSpace.s24),
                Text(
                  'Queue clear.',
                  style: KoeType.hero.copyWith(fontSize: 28),
                ),
                const SizedBox(height: KoeSpace.s8),
                Text(
                  '${_graded.length} words graded.',
                  style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: KoeSpace.s8),
                  KoeStackedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          _word.word,
                          textAlign: TextAlign.center,
                          style: KoeType.display.copyWith(fontSize: 52),
                        ),
                        const SizedBox(height: KoeSpace.s8),
                        Text(
                          _word.reading,
                          textAlign: TextAlign.center,
                          style: KoeType.title.copyWith(
                            color: scheme.primary,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: KoeSpace.s8),
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: () => TtsService.instance.speak(_word.word),
                            icon: const Icon(Icons.volume_up_rounded, size: 18),
                            label: const Text('Listen'),
                          ),
                        ),
                        if (_revealed) ...[
                          const SizedBox(height: KoeSpace.s16),
                          const Divider(height: 1),
                          const SizedBox(height: KoeSpace.s16),
                          Text(
                            _word.gloss,
                            textAlign: TextAlign.center,
                            style: KoeType.title.copyWith(fontSize: 20),
                          ),
                          if (_word.examples.isNotEmpty)
                            const SizedBox(height: KoeSpace.s16),
                          for (final example in _word.examples.take(2))
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: KoeSpace.s8),
                              padding: const EdgeInsets.all(KoeSpace.s12),
                              decoration: koeSurface(
                                scheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                scheme.outline,
                                radius: KoeRadius.field,
                              ),
                              child: Column(
                                children: [
                                  FuriganaText(
                                    example.furigana.isNotEmpty
                                        ? example.furigana
                                        : example.japanese,
                                    textAlign: TextAlign.center,
                                    style: KoeType.body,
                                  ),
                                  if (example.english.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      example.english,
                                      textAlign: TextAlign.center,
                                      style: KoeType.body.copyWith(
                                        fontSize: 13,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ] else ...[
                          const SizedBox(height: KoeSpace.s12),
                          Text(
                            _word.level,
                            style: KoeType.label(
                              KoeColor.softHighlight(brightness),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _WordGradeRow extends StatelessWidget {
  const _WordGradeRow({required this.onGrade});

  final ValueChanged<FsrsGrade> onGrade;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Row(
      children: [
        for (var i = 0; i < FsrsGrade.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Material(
              color: KoeColor.forGrade(brightness, FsrsGrade.values[i])
                  .withValues(alpha: 0.14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KoeRadius.field),
                side: BorderSide(
                  color: KoeColor.forGrade(brightness, FsrsGrade.values[i])
                      .withValues(alpha: 0.72),
                  width: 1.2,
                ),
              ),
              child: InkWell(
                onTap: () => onGrade(FsrsGrade.values[i]),
                borderRadius: BorderRadius.circular(KoeRadius.field),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 4,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      FsrsGrade.values[i].label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: KoeType.fontSans,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color:
                            KoeColor.forGrade(brightness, FsrsGrade.values[i]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WordSearchDelegate extends SearchDelegate<String?> {
  _WordSearchDelegate({required this.words});

  final List<LibraryWord> words;

  @override
  List<Widget>? buildActions(BuildContext context) => [
        IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
      ];

  @override
  Widget? buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty) return const SizedBox.shrink();
    final hits = words
        .where(
          (w) =>
              w.word.contains(q) ||
              w.reading.contains(q) ||
              w.meanings.any((m) => m.toLowerCase().contains(q.toLowerCase())),
        )
        .take(50)
        .toList();
    return ListView.builder(
      itemCount: hits.length,
      itemBuilder: (context, i) => ListTile(
        title: Text('${hits[i].word}  ${hits[i].reading}'),
        subtitle: Text(
          hits[i].gloss,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => close(context, q),
      ),
    );
  }
}
