import 'package:flutter/material.dart';

import '../data/database.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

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
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      final due = await db.dueErrors(limit: 20);
      final stats = await db.errorStats();
      if (!mounted) return;
      setState(() {
        _due = due;
        _open = stats.open;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read your ledger: $e';
      });
    }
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
    String? formError;

    try {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) {
          final scheme = Theme.of(ctx).colorScheme;
          return Padding(
            padding: EdgeInsets.only(
              left: KoeSpace.s24,
              right: KoeSpace.s24,
              top: KoeSpace.s24,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + KoeSpace.s24,
            ),
            child: StatefulBuilder(
              builder: (ctx, setSheetState) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Log a correction', style: KoeType.title),
                  const SizedBox(height: KoeSpace.s4),
                  Text(
                    'What you said, and what would have been better.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  TextField(
                    controller: said,
                    decoration: const InputDecoration(labelText: 'You said'),
                    maxLines: 2,
                    onChanged: (_) {
                      if (formError != null) {
                        setSheetState(() => formError = null);
                      }
                    },
                  ),
                  const SizedBox(height: KoeSpace.s12),
                  TextField(
                    controller: better,
                    decoration: const InputDecoration(labelText: 'Better'),
                    maxLines: 2,
                    onChanged: (_) {
                      if (formError != null) {
                        setSheetState(() => formError = null);
                      }
                    },
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: KoeSpace.s8),
                    Text(
                      formError!,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: scheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: KoeSpace.s16),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final c in _categories)
                        ChoiceChip(
                          label: Text(c, style: const TextStyle(fontSize: 12)),
                          selected: category == c,
                          onSelected: (_) => setSheetState(() => category = c),
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        if (said.text.trim().isEmpty ||
                            better.text.trim().isEmpty) {
                          setSheetState(
                            () => formError = 'Fill in both lines first.',
                          );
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
          );
        },
      );
      if (saved == true) await _load();
    } finally {
      said.dispose();
      better.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const KoePage(
        eyebrow: 'REVIEW',
        purpose: 'Reading your ledger.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'REVIEW',
        purpose: 'Your ledger could not be read.',
        primary: 'Retry',
        onPrimary: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
        child: Text(
          _error!,
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    return KoePage(
      eyebrow: 'REVIEW',
      purpose: _due.isEmpty
          ? 'Where a mistake stops being a mistake.'
          : 'Say the corrected version out loud. It leaves when you get it right.',
      primary: 'Log a correction',
      onPrimary: _addCorrection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_due.isEmpty)
            _buildEmpty(theme, scheme)
          else
            for (final row in _due) _buildCard(theme, scheme, row),
          const SizedBox(height: KoeSpace.s16),
          Text(
            _open == 0
                ? 'The ledger is empty.'
                : '$_open correction${_open == 1 ? '' : 's'} filed so far.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme, ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.playlist_add_check,
              size: 22, color: KoeColor.matcha),
          const SizedBox(height: KoeSpace.s12),
          Text(
            'Nothing due in the ledger',
            style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            'When you catch yourself saying something a Japanese speaker would '
            'not, tap Log a correction below. It comes back tomorrow, then on '
            'a fixed interval, and leaves only after you say the better version '
            'out loud.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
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
      margin: const EdgeInsets.only(bottom: KoeSpace.s12),
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.toUpperCase(),
            style: KoeType.label(KoeColor.matcha),
          ),
          const SizedBox(height: KoeSpace.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3, right: KoeSpace.s8),
                child: Icon(Icons.close, size: 14, color: scheme.onSurfaceVariant),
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
          const SizedBox(height: KoeSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 3, right: KoeSpace.s8),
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
          const SizedBox(height: KoeSpace.s16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _resolve(row, false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Missed it'),
                ),
              ),
              const SizedBox(width: KoeSpace.s8),
              Expanded(
                child: FilledButton(
                  onPressed: () => _resolve(row, true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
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
