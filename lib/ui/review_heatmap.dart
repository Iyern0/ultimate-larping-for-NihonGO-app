import 'package:flutter/material.dart';

import '../theme.dart';
import 'tokens.dart';

/// 12-week GitHub-style Teal review heatmap backed by `revlog` daily counts.
class ReviewHeatmapCard extends StatelessWidget {
  const ReviewHeatmapCard({
    super.key,
    required this.dailyCounts,
    this.weeks = 12,
    this.today,
  });

  final Map<String, int> dailyCounts;
  final int weeks;
  final DateTime? today;

  static String _keyFor(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = today ?? DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final todayCount = dailyCounts[_keyFor(todayDate)] ?? 0;

    // Align grid so the rightmost column ends on the current week (Mon..Sun).
    final daysSinceMonday = todayDate.weekday - 1;
    final currentWeekStart =
        todayDate.subtract(Duration(days: daysSinceMonday));
    final firstMonday =
        currentWeekStart.subtract(Duration(days: (weeks - 1) * 7));

    var totalInWindow = 0;
    for (var w = 0; w < weeks; w++) {
      for (var d = 0; d < 7; d++) {
        final date = firstMonday.add(Duration(days: w * 7 + d));
        if (!date.isAfter(todayDate)) {
          totalInWindow += dailyCounts[_keyFor(date)] ?? 0;
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'REVIEW HEATMAP · ${weeks}W',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KoeType.label(scheme.primary),
                ),
              ),
              const SizedBox(width: KoeSpace.s8),
              Text(
                '$todayCount today · $totalInWindow total',
                style: KoeType.number.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 4.0;
              final cellSize = ((constraints.maxWidth - gap * (weeks - 1)) /
                      weeks)
                  .clamp(8.0, 20.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var w = 0; w < weeks; w++)
                    Column(
                      children: [
                        for (var d = 0; d < 7; d++) ...[
                          if (d > 0) const SizedBox(height: gap),
                          _HeatCell(
                            size: cellSize,
                            date: firstMonday.add(Duration(days: w * 7 + d)),
                            todayDate: todayDate,
                            count: dailyCounts[_keyFor(
                                  firstMonday.add(Duration(days: w * 7 + d)),
                                )] ??
                                0,
                          ),
                        ],
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeatCell extends StatelessWidget {
  const _HeatCell({
    required this.size,
    required this.date,
    required this.todayDate,
    required this.count,
  });

  final double size;
  final DateTime date;
  final DateTime todayDate;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isFuture = date.isAfter(todayDate);
    final isToday = date == todayDate;

    Color fill;
    if (isFuture) {
      fill = Colors.transparent;
    } else if (count <= 0) {
      fill = scheme.surfaceContainerHighest.withValues(alpha: 0.55);
    } else if (count < 5) {
      fill = scheme.primary.withValues(alpha: 0.32);
    } else if (count < 15) {
      fill = scheme.primary.withValues(alpha: 0.62);
    } else {
      fill = scheme.primary;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(3),
        border: isToday
            ? Border.all(
                color: KoeColor.softHighlight(Theme.of(context).brightness),
                width: 1.2,
              )
            : (isFuture
                ? Border.all(
                    color: scheme.outline.withValues(alpha: 0.25),
                    width: 0.8,
                  )
                : null),
      ),
    );
  }
}
