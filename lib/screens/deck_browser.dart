import 'dart:async';

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../widgets.dart';

/// Search, filter, edit, suspend, and delete individual cards in an Anki deck.
class DeckBrowserScreen extends StatefulWidget {
  const DeckBrowserScreen({
    super.key,
    required this.deckId,
    required this.deckName,
  });

  final int deckId;
  final String deckName;

  @override
  State<DeckBrowserScreen> createState() => _DeckBrowserScreenState();
}

class _DeckBrowserScreenState extends State<DeckBrowserScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _filter = 'all';
  bool _loading = true;
  List<Map<String, Object?>> _cards = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await AppDatabase.instance.deckCards(
        widget.deckId,
        query: _searchCtrl.text,
        filter: _filter,
      );
      if (!mounted) return;
      setState(() {
        _cards = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), _load);
  }

  String _plain(String text) => text
      .replaceAll(RegExp(r'\{([^{}|]+)\|[^{}|]+\}'), r'$1')
      .replaceAll(RegExp(r'\[(sound|img):[^\]]+\]'), '')
      .replaceAll('---', ' · ')
      .replaceAll('\n', ' ')
      .trim();

  Future<void> _openCardSheet(Map<String, Object?> row) async {
    final cardId = row['id'] as int;
    final frontCtrl = TextEditingController(text: row['front'] as String? ?? '');
    final backCtrl = TextEditingController(text: row['back'] as String? ?? '');
    final isSuspended = ((row['suspended'] as int?) ?? 0) == 1;

    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            KoeSpace.s24,
            KoeSpace.s16,
            KoeSpace.s24,
            KoeSpace.s24 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'EDIT OR MANAGE CARD',
                  style: KoeType.label(scheme.primary),
                ),
                const SizedBox(height: KoeSpace.s12),
                TextField(
                  controller: frontCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Front'),
                ),
                const SizedBox(height: KoeSpace.s12),
                TextField(
                  controller: backCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Back'),
                ),
                const SizedBox(height: KoeSpace.s16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await AppDatabase.instance.setCardSuspended(
                            'anki:${widget.deckId}',
                            '$cardId',
                            suspended: !isSuspended,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        },
                        icon: Icon(
                          isSuspended
                              ? Icons.play_circle_outline_rounded
                              : Icons.pause_circle_outline_rounded,
                          size: 18,
                        ),
                        label: Text(isSuspended ? 'Unsuspend' : 'Suspend'),
                      ),
                    ),
                    const SizedBox(width: KoeSpace.s8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.error,
                          side: BorderSide(
                            color: scheme.error.withValues(alpha: 0.5),
                          ),
                        ),
                        onPressed: () async {
                          await AppDatabase.instance
                              .deleteAnkiCard(widget.deckId, cardId);
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KoeSpace.s8),
                FilledButton(
                  onPressed: () async {
                    await AppDatabase.instance.updateAnkiCard(
                      cardId,
                      front: frontCtrl.text.trim(),
                      back: backCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop(true);
                  },
                  child: const Text('Save changes'),
                ),
              ],
            ),
          ),
        );
      },
    );

    frontCtrl.dispose();
    backCtrl.dispose();
    if (changed == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    const filters = [
      ('all', 'All'),
      ('due', 'Due'),
      ('new', 'New'),
      ('suspended', 'Suspended'),
    ];

    return KoePage(
      eyebrow: '${widget.deckName.toUpperCase()} · BROWSER',
      purpose: 'Search, edit, suspend, or remove cards from this deck.',
      onEnd: () => Navigator.of(context).pop(true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search front or back text...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        _load();
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: KoeSpace.s12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in filters) ...[
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    onSelected: (_) {
                      setState(() {
                        _filter = f.$1;
                        _loading = true;
                      });
                      _load();
                    },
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
          else if (_cards.isEmpty)
            const EmptyNote(
              icon: Icons.filter_none_rounded,
              title: 'No matching cards',
              body: 'Try clearing the search query or switching filters.',
            )
          else
            for (final row in _cards) ...[
              _CardRow(
                front: _plain(row['front'] as String? ?? ''),
                back: _plain(row['back'] as String? ?? ''),
                suspended: ((row['suspended'] as int?) ?? 0) == 1,
                reps: (row['reps'] as int?) ?? 0,
                warningColor: KoeColor.warning(brightness),
                successColor: KoeColor.success(brightness),
                onTap: () => _openCardSheet(row),
              ),
              const SizedBox(height: KoeSpace.s8),
            ],
        ],
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.front,
    required this.back,
    required this.suspended,
    required this.reps,
    required this.warningColor,
    required this.successColor,
    required this.onTap,
  });

  final String front;
  final String back;
  final bool suspended;
  final int reps;
  final Color warningColor;
  final Color successColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = suspended ? 'SUSPENDED' : (reps == 0 ? 'NEW' : 'REVIEW');
    final statusColor =
        suspended ? warningColor : (reps == 0 ? scheme.primary : successColor);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.all(KoeSpace.s12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      front.isEmpty ? '(empty)' : front,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.title.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      back,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KoeSpace.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: koeSurface(
                  statusColor.withValues(alpha: 0.14),
                  statusColor.withValues(alpha: 0.45),
                  radius: KoeRadius.chip,
                ),
                child: Text(status, style: KoeType.label(statusColor)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
