import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar_patterns.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'grammar_builder.dart';

/// Tiered Sentence Construction hub: 50 spoken patterns from Foundation (N5)
/// through Native Nuance (N2–N1).
class GrammarHubScreen extends StatefulWidget {
  const GrammarHubScreen({super.key});

  @override
  State<GrammarHubScreen> createState() => _GrammarHubScreenState();
}

class _GrammarHubScreenState extends State<GrammarHubScreen> {
  GrammarTier? _selectedTier;
  Set<String> _completed = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final done = await AppDatabase.instance.completedGrammarIds();
      if (!mounted) return;
      setState(() {
        _completed = done;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openPattern(GrammarPattern pattern) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GrammarBuilderScreen(pattern: pattern),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final filtered = _selectedTier == null
        ? grammarPatterns
        : grammarPatterns.where((p) => p.tier == _selectedTier).toList();
    final totalDone = _completed.length;
    final pct = grammarPatterns.isEmpty
        ? 0.0
        : (totalDone / grammarPatterns.length).clamp(0.0, 1.0);

    return KoePage(
      eyebrow: 'GRAMMAR · SENTENCE BUILDER',
      purpose: 'Assemble Japanese word order, pick nuance particles, and speak.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Overall progress strip
          Container(
            padding: const EdgeInsets.all(KoeSpace.s16),
            decoration: koeSurface(
              scheme.surfaceContainerLow,
              scheme.outline,
              radius: KoeRadius.field,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'SPOKEN PATTERNS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KoeType.label(scheme.primary),
                      ),
                    ),
                    const SizedBox(width: KoeSpace.s8),
                    Text(
                      '$totalDone / ${grammarPatterns.length}',
                      style: KoeType.number,
                    ),
                  ],
                ),
                const SizedBox(height: KoeSpace.s8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 6,
                    backgroundColor: scheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation(scheme.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s12),

          // Tier filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterPill(
                  label: 'All (${grammarPatterns.length})',
                  selected: _selectedTier == null,
                  onTap: () => setState(() => _selectedTier = null),
                ),
                const SizedBox(width: KoeSpace.s8),
                for (final tier in GrammarTier.values) ...[
                  _FilterPill(
                    label: tier.shortLabel,
                    selected: _selectedTier == tier,
                    onTap: () => setState(() => _selectedTier = tier),
                  ),
                  const SizedBox(width: KoeSpace.s8),
                ],
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s16),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(KoeSpace.s24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            for (final pattern in filtered) ...[
              _PatternCard(
                pattern: pattern,
                completed: _completed.contains(pattern.id),
                successColor: KoeColor.success(brightness),
                onTap: () => _openPattern(pattern),
              ),
              const SizedBox(height: KoeSpace.s8),
            ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: scheme.primary.withValues(alpha: 0.18),
      side: BorderSide(color: selected ? scheme.primary : scheme.outline),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: selected ? scheme.primary : scheme.onSurfaceVariant,
      ),
    );
  }
}

class _PatternCard extends StatelessWidget {
  const _PatternCard({
    required this.pattern,
    required this.completed,
    required this.successColor,
    required this.onTap,
  });

  final GrammarPattern pattern;
  final bool completed;
  final Color successColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(
          color: completed ? successColor.withValues(alpha: 0.6) : scheme.outline,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.all(KoeSpace.s16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pattern.tier.label.toUpperCase(),
                      style: KoeType.label(
                        completed ? successColor : scheme.primary,
                      ),
                    ),
                    const SizedBox(height: KoeSpace.s4),
                    Text(
                      pattern.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pattern.formula,
                      style: KoeType.body.copyWith(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KoeSpace.s8),
              Icon(
                completed
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: completed ? successColor : scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
