import 'package:flutter/material.dart';

import '../data/database.dart';
import '../theme.dart';

/// The ledger: a mistake gets filed with the version you actually said, comes
/// back on a fixed interval, and leaves only after you say the corrected one
/// out loud. Fossilised errors are stable errors — this is the mechanism that
/// stops you getting permanently good at being wrong.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  static const _categories = [
    'timing',
    'particle',
    'contraction',
    'register',
    'word choice',
    'grammar',
  ];

  List<Map<String, Object?>> _due = [];
  int _open = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDatabase.instance;
    final due = await db.dueErrors(limit: 20);
    final stats = await db.errorStats();
    if (!mounted) return;
    setState(() {
      _due = due;
      _open = stats.open;
      _loading = false;
    });
  }

  Future<void> _resolve(Map<String, Object?> row, bool retired) async {
    await AppDatabase.instance
        .recordErrorReview(row['id']! as int, retired: retired);
    await _load();
  }

  Future<void> _addCorrection() async {
    final said = TextEditingController();
    final better = TextEditingController();
    var category = _categories.first;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17171A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Log a correction',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text('What you said, and what would have been better.',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 16),
              TextField(
                controller: said,
                decoration: const InputDecoration(
                  labelText: 'You said',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: better,
                decoration: const InputDecoration(
                  labelText: 'Better',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _categories)
                    ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 12)),
                      selected: category == c,
                      onSelected: (_) => setSheetState(() => category = c),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (said.text.trim().isEmpty ||
                        better.text.trim().isEmpty) {
                      return;
                    }
                    await AppDatabase.instance.addError(
                      said: said.text.trim(),
                      better: better.text.trim(),
                      category: category,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop(true);
                  },
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: _addCorrection,
        backgroundColor: KoeColor.vermilion,
        foregroundColor: Colors.black,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
          children: [
            Text('REVIEW',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: scheme.onSurfaceVariant,
                )),
            const SizedBox(height: 10),
            Text(_due.isEmpty ? 'Nothing due yet' : '${_due.length} to re-say',
                style: theme.textTheme.displaySmall),
            const SizedBox(height: 8),
            Text(
              _due.isEmpty
                  ? 'Review is where a mistake stops being a mistake.'
                  : 'Say the corrected version out loud. It leaves the ledger '
                      'when you get it right.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 22),
            if (_due.isEmpty)
              _buildEmpty(theme, scheme)
            else
              for (final row in _due) _buildCard(theme, scheme, row),
            const SizedBox(height: 24),
            Text(
              _open == 0
                  ? 'The ledger is empty.'
                  : '$_open correction${_open == 1 ? '' : 's'} filed so far.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme, ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.playlist_add_check,
              size: 22, color: KoeColor.matcha),
          const SizedBox(height: 10),
          Text('The ledger is empty because you have not filed anything yet',
              style: theme.textTheme.titleMedium?.copyWith(height: 1.4)),
          const SizedBox(height: 8),
          Text(
            'When you notice yourself saying something a Japanese speaker would '
            'not, tap + and file it. It comes back tomorrow, then on a fixed '
            'interval, and leaves only after you say the better version out '
            'loud.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
      ThemeData theme, ColorScheme scheme, Map<String, Object?> row) {
    final said = row['said'] as String? ?? '';
    final better = row['better'] as String? ?? '';
    final category = row['category'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.toUpperCase(),
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: KoeColor.matcha,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 3, right: 8),
                child: Icon(Icons.close, size: 14, color: Colors.white38),
              ),
              Expanded(
                child: Text(
                  said,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 3, right: 8),
                child: Icon(Icons.check, size: 14, color: KoeColor.matcha),
              ),
              Expanded(
                child: Text(
                  better,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: KoeColor.vermilion,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _resolve(row, false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    side: BorderSide(color: scheme.outline),
                    foregroundColor: scheme.onSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Missed it'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => _resolve(row, true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: const Text('Said it right'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
