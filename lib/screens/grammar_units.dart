import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar_lessons.dart';
import '../data/grammar_turns.dart';
import '../data/scheduler.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'conjugation_sprint.dart';
import 'grammar_hub.dart';
import 'grammar_lesson.dart';
import 'grammar_library.dart';
import 'grammar_turn_practice.dart';

/// Grammar Studio: Blocked stance units (form -> register -> contract -> reply ->
/// shadow) paired with a Featured Interleaved Mixed Conversation mode (Suzuki &
/// Sunada 2020) plus the Sentence Builder and 526-pattern offline library.
class GrammarUnitsScreen extends StatefulWidget {
  const GrammarUnitsScreen({super.key, this.db});

  final AppDatabase? db;

  @override
  State<GrammarUnitsScreen> createState() => _GrammarUnitsScreenState();
}

class _GrammarUnitsScreenState extends State<GrammarUnitsScreen> {
  late final AppDatabase _db = widget.db ?? AppDatabase.instance;
  final Scheduler _scheduler = Scheduler();
  final _random = math.Random();

  GrammarLibrary? _library;
  Map<String, GrammarLesson> _lessons = const {};
  Map<String, int> _states = const {};
  int _due = 0;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      await _loadContent();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadContent() async {
    final library = await GrammarLibrary.load();
    final lessons = {
      for (final lesson in await loadGrammarLessons()) lesson.unitId: lesson,
    };
    await _db.seedGrammarTurns([
      for (final unit in library.units)
        for (final turn in unit.turns) turn.id,
    ]);
    final states = await _db.grammarTurnStates();
    final due = await _scheduler.loadQueue(
      'grammar',
      now: DateTime.now(),
      newPerDay: 0,
      maxCards: 500,
    );
    if (!mounted) return;
    _dueIds = due.toSet();
    setState(() {
      _library = library;
      _lessons = lessons;
      _states = states;
      _due = due.length;
      _loading = false;
    });
  }

  int _seen(GrammarUnit unit) =>
      unit.turns.where((t) => (_states[t.id] ?? 0) > 0).length;

  List<GrammarTurn> _dueTurns(GrammarLibrary library) => [
        for (final unit in library.units)
          for (final turn in unit.turns)
            if ((_states[turn.id] ?? 0) > 0 && _dueIds.contains(turn.id)) turn,
      ];

  Set<String> _dueIds = const {};

  Future<void> _open(List<GrammarTurn> turns, String title) async {
    if (turns.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GrammarTurnPractice(title: title, turns: turns),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  /// Interleaved retrieval practice: mixes 2 turns from every stance unit so
  /// you practice choosing the right move under real conversation variety.
  Future<void> _openMixedConversation(GrammarLibrary library) async {
    final mixed = <GrammarTurn>[];
    for (final unit in library.units) {
      if (unit.turns.isEmpty) continue;
      final copy = List<GrammarTurn>.from(unit.turns)..shuffle(_random);
      mixed.addAll(copy.take(2));
    }
    mixed.shuffle(_random);
    await _open(mixed, 'Mixed Conversation');
  }

  Future<void> _openUnit(GrammarUnit unit) async {
    final lesson = _lessons[unit.id];
    if (lesson == null) {
      await _open(unit.turns, unit.title);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GrammarLessonScreen(unit: unit, lesson: lesson),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  (String, Color) _unitBadge(
    String id,
    ColorScheme scheme,
    Brightness brightness,
  ) =>
      switch (id) {
        'react' => ('応', scheme.primary),
        'ask' => ('頼', KoeColor.info(brightness)),
        'explain' => ('説', KoeColor.gold(brightness)),
        'soften' => ('和', KoeColor.success(brightness)),
        'compress' => ('縮', KoeColor.vermilion(brightness)),
        _ => ('繋', KoeColor.softHighlight(brightness)),
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final library = _library;

    return KoePage(
      eyebrow: 'GRAMMAR',
      jpMark: '話',
      purpose: 'Learn how a friend says it, then mix moves in real conversation.',
      scroll: false,
      child: _loading || library == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : Padding(
                      padding: const EdgeInsets.all(KoeSpace.s24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Could not open the grammar turns.',
                            textAlign: TextAlign.center,
                            style: KoeType.title.copyWith(fontSize: 17),
                          ),
                          const SizedBox(height: KoeSpace.s8),
                          Text(
                            '$_error',
                            textAlign: TextAlign.center,
                            style: KoeType.body.copyWith(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: KoeSpace.s16),
                          FilledButton(
                            onPressed: () {
                              setState(() => _loading = true);
                              _load();
                            },
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                if (_due > 0) _reviewCard(scheme, library),

                // Interleaved Mixed Conversation hero card
                KoePressable(
                  onTap: () => _openMixedConversation(library),
                  borderRadius: BorderRadius.circular(KoeRadius.card),
                  child: Container(
                    padding: const EdgeInsets.all(KoeSpace.s24),
                    decoration: koeHeroSurface(brightness, scheme),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: koeSurface(
                                  scheme.primary.withValues(alpha: 0.14),
                                  Colors.transparent,
                                  radius: KoeRadius.chip,
                                ),
                                child: Text(
                                  'INTERLEAVED SPEAKING',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: KoeType.label(scheme.primary),
                                ),
                              ),
                            ),
                            const SizedBox(width: KoeSpace.s8),
                            Icon(
                              Icons.shuffle_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: KoeSpace.s8),
                        Text(
                          'Mixed Conversation',
                          style: KoeType.hero.copyWith(fontSize: 22),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '12 random friend & stranger turns across all 6 speech moves.',
                          style: KoeType.body.copyWith(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KoeSpace.s12),

                // 60s Reflex Conjugation Sprint card
                KoePressable(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ConjugationSprintScreen(),
                    ),
                  ),
                  borderRadius: BorderRadius.circular(KoeRadius.field),
                  child: Container(
                    padding: const EdgeInsets.all(KoeSpace.s16),
                    decoration: koeElevatedSurface(
                      brightness,
                      scheme.surfaceContainerLow,
                      scheme.outline,
                      radius: KoeRadius.field,
                    ),
                    child: Row(
                      children: [
                        KoeHankoStamp(
                          glyph: '瞬',
                          color: KoeColor.gold(brightness),
                          size: 40,
                        ),
                        const SizedBox(width: KoeSpace.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '60s Reflex Sprint',
                                style: KoeType.title.copyWith(fontSize: 16),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Fast verb contractions (~てる, ~ちゃう, ~とく)',
                                style: KoeType.body.copyWith(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: KoeSpace.s8),
                        Icon(
                          Icons.bolt_rounded,
                          color: KoeColor.gold(brightness),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KoeSpace.s16),

                for (final unit in library.units) ...[
                  _unitCard(scheme, brightness, unit),
                  const SizedBox(height: KoeSpace.s12),
                ],
                const SizedBox(height: KoeSpace.s4),

                // Builder + Pattern Library tools
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: KoePressable(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const GrammarHubScreen(),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(KoeRadius.field),
                        child: Container(
                          padding: const EdgeInsets.all(KoeSpace.s16),
                          decoration: koeElevatedSurface(
                            brightness,
                            scheme.surfaceContainerLow,
                            scheme.outline,
                            radius: KoeRadius.field,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              KoeHankoStamp(
                                glyph: '組',
                                color: KoeColor.gold(brightness),
                                size: 32,
                              ),
                              const SizedBox(height: KoeSpace.s12),
                              Text(
                                'Sentence Builder',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: KoeType.title.copyWith(fontSize: 16),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '50 N5–N1 patterns',
                                style: KoeType.body.copyWith(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: KoeSpace.s12),
                    Expanded(
                      child: KoePressable(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const GrammarLibraryScreen(),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(KoeRadius.field),
                        child: Container(
                          padding: const EdgeInsets.all(KoeSpace.s16),
                          decoration: koeElevatedSurface(
                            brightness,
                            scheme.surfaceContainerLow,
                            scheme.outline,
                            radius: KoeRadius.field,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              KoeHankoStamp(
                                glyph: '典',
                                color: scheme.primary,
                                size: 32,
                              ),
                              const SizedBox(height: KoeSpace.s12),
                              Text(
                                'The pattern library',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: KoeType.title.copyWith(fontSize: 16),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '526 patterns · search',
                                style: KoeType.body.copyWith(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _reviewCard(ColorScheme scheme, GrammarLibrary library) {
    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s12),
      child: FilledButton.icon(
        onPressed: () => _open(_dueTurns(library), 'Review'),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text('Review $_due due'),
      ),
    );
  }

  Widget _unitCard(
    ColorScheme scheme,
    Brightness brightness,
    GrammarUnit unit,
  ) {
    final seen = _seen(unit);
    final total = unit.turns.length;
    final complete = total > 0 && seen >= total;
    final pct = total == 0 ? 0.0 : (seen / total).clamp(0.0, 1.0);
    final (emblem, accent) = _unitBadge(unit.id, scheme, brightness);
    final sample = _lessons[unit.id]?.model.jp;

    return KoePressable(
      onTap: () => _openUnit(unit),
      borderRadius: BorderRadius.circular(KoeRadius.card),
      child: Container(
        padding: const EdgeInsets.all(KoeSpace.s16),
        decoration: koeElevatedSurface(
          brightness,
          scheme.surfaceContainerLow,
          scheme.outline,
          radius: KoeRadius.card,
        ),
        child: Row(
          children: [
            KoeHankoStamp(glyph: emblem, color: accent, size: 42),
            const SizedBox(width: KoeSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          unit.title,
                          style: KoeType.title.copyWith(fontSize: 17),
                        ),
                      ),
                      if (complete) ...[
                        const SizedBox(width: KoeSpace.s8),
                        KoeHankoStamp(
                          glyph: '済',
                          color: KoeColor.success(brightness),
                          size: 22,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    unit.blurb,
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (sample != null && sample.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      sample,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ],
                  const SizedBox(height: KoeSpace.s8),
                  Row(
                    children: [
                      Expanded(
                        child: KoeProgressBar(
                          value: pct,
                          color: accent,
                          height: 4,
                        ),
                      ),
                      const SizedBox(width: KoeSpace.s8),
                      Text(
                        '$seen / $total',
                        style: KoeType.number.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: KoeSpace.s8),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
