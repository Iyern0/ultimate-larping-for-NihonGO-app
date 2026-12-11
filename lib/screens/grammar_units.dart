import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar_lessons.dart';
import '../data/grammar_turns.dart';
import '../data/scheduler.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'grammar_hub.dart';
import 'grammar_library.dart';
import 'grammar_lesson.dart';
import 'grammar_turn_practice.dart';

/// Grammar is practice, not reading: six everyday functions, twenty turns
/// each. The only way to finish a unit is to answer out loud.
class GrammarUnitsScreen extends StatefulWidget {
  const GrammarUnitsScreen({super.key, this.db});

  final AppDatabase? db;

  @override
  State<GrammarUnitsScreen> createState() => _GrammarUnitsScreenState();
}

class _GrammarUnitsScreenState extends State<GrammarUnitsScreen> {
  late final AppDatabase _db = widget.db ?? AppDatabase.instance;
  final Scheduler _scheduler = Scheduler();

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
    _onDueLoaded(due);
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
            if ((_states[turn.id] ?? 0) > 0 && _isDue(turn.id)) turn,
      ];

  bool _isDue(String id) {
    // `loadQueue` already filtered; re-derived here to keep the list honest.
    return _dueIds.contains(id);
  }

  Set<String> _dueIds = const {};

  void _onDueLoaded(List<String> due) {
    _dueIds = due.toSet();
  }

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

  /// A unit starts by teaching its form, then hands over to the turns.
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final library = _library;

    return KoePage(
      eyebrow: 'GRAMMAR',
      purpose: 'Hear a line, pick your listener, answer out loud.',
      scroll: false,
      child: _loading || library == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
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
                for (final unit in library.units) ...[
                  _unitCard(scheme, unit),
                  const SizedBox(height: KoeSpace.s12),
                ],
                const SizedBox(height: KoeSpace.s8),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(KoeRadius.card),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const GrammarLibraryScreen(),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(KoeSpace.s16),
                      decoration: koeSurface(
                        scheme.surfaceContainerLow,
                        scheme.outline,
                        radius: KoeRadius.card,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('The pattern library',
                              style: KoeType.title.copyWith(fontSize: 18)),
                          const SizedBox(height: KoeSpace.s4),
                          Text(
                            '526 patterns · 2,959 real sentences. Read how each one is built, then see it used.',
                            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: KoeSpace.s8),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const GrammarHubScreen(),
                    ),
                  ),
                  child: const Text('Classic pattern reference'),
                ),
              ],
            ),
    );
  }

  Widget _reviewCard(ColorScheme scheme, GrammarLibrary library) {
    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s16),
      child: FilledButton(
        onPressed: () => _open(_dueTurns(library), 'Review'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
        ),
        child: Text('Review $_due due'),
      ),
    );
  }

  Widget _unitCard(ColorScheme scheme, GrammarUnit unit) {
    final seen = _seen(unit);
    final total = unit.turns.length;
    final complete = seen >= total;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(KoeRadius.card),
        onTap: () => _openUnit(unit),
        child: Container(
          padding: const EdgeInsets.all(KoeSpace.s16),
          decoration: koeSurface(
            scheme.surfaceContainerLow,
            scheme.outline,
            radius: KoeRadius.card,
          ),
          child: Row(
            children: [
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
                        if (complete)
                          Icon(
                            Icons.check_circle_outline,
                            size: 18,
                            color: scheme.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: KoeSpace.s4),
                    Text(
                      unit.blurb,
                      style: KoeType.body.copyWith(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: KoeSpace.s8),
                    Text(
                      '$seen / $total turns · form first',
                      style: KoeType.number.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KoeSpace.s12),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
