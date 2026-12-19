import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/fsrs.dart';
import '../theme.dart';
import 'furigana.dart';
import 'koe_craft.dart';
import 'tappable_jp_text.dart';
import 'tokens.dart';

/// One card, used by drills. The front is a guess and nothing else; the
/// reading, meaning, example and translation live behind the reveal, in a fixed
/// slot order.
class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.prompt,
    this.promptSize = 56,
    this.revealed = false,
    this.reading,
    this.meaning,
    this.example,
    this.translation,
    this.chips = const [],
    this.extra,
    this.tappable = false,
  });

  final String prompt;
  final double promptSize;
  final bool revealed;
  final String? reading;
  final String? meaning;
  final String? example;
  final String? translation;
  final List<String> chips;
  final Widget? extra;
  final bool tappable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final answerBlock = !revealed
        ? const SizedBox.shrink(key: ValueKey('hidden'))
        : Column(
            key: const ValueKey('revealed'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              const SizedBox(height: KoeSpace.s16),
              if (reading != null)
                Text(
                  reading!,
                  textAlign: TextAlign.center,
                  style: KoeType.title.copyWith(
                    fontSize: 15,
                    color: scheme.primary,
                    letterSpacing: 0.5,
                  ),
                ),
              if (meaning != null) ...[
                const SizedBox(height: KoeSpace.s8),
                Text(
                  meaning!,
                  textAlign: TextAlign.center,
                  style: KoeType.title,
                ),
              ],
              if (example != null) ...[
                const SizedBox(height: KoeSpace.s16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: KoeSpace.s16,
                    vertical: KoeSpace.s12,
                  ),
                  decoration: koeSurface(
                    scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    scheme.outline,
                    radius: KoeRadius.field,
                  ),
                  child: Column(
                    children: [
                      if (tappable)
                        TappableJpText(
                          example!,
                          textAlign: TextAlign.center,
                          style: KoeType.title.copyWith(fontSize: 17),
                        )
                      else
                        FuriganaText(
                          example!,
                          textAlign: TextAlign.center,
                          style: KoeType.title.copyWith(fontSize: 17),
                        ),
                      if (translation != null) ...[
                        const SizedBox(height: KoeSpace.s4),
                        Text(
                          translation!,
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
              ],
              if (extra != null) ...[
                const SizedBox(height: KoeSpace.s12),
                extra!,
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: KoeSpace.s12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: KoeSpace.s8,
                  runSpacing: KoeSpace.s8,
                  children: [
                    for (final chip in chips)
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
                          chip.toUpperCase(),
                          style: KoeType.label(scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                KoeStackedCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        prompt,
                        textAlign: TextAlign.center,
                        style: KoeType.display.copyWith(fontSize: promptSize),
                      ),
                      if (revealed) const SizedBox(height: KoeSpace.s24),
                      AnimatedSwitcher(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutCubic,
                        child: answerBlock,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Four-grade FSRS answer row (`Again`, `Hard`, `Good`, `Easy`) with interval
/// previews, color-and-text coding, and overflow-safe sizing at 1.3x text scale.
class FsrsAnswerRow extends StatelessWidget {
  const FsrsAnswerRow({
    super.key,
    required this.intervals,
    required this.onGrade,
    this.enabled = true,
  });

  final Map<FsrsGrade, String> intervals;
  final ValueChanged<FsrsGrade> onGrade;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Row(
      children: [
        for (var i = 0; i < FsrsGrade.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _GradeButton(
              grade: FsrsGrade.values[i],
              interval: intervals[FsrsGrade.values[i]] ?? '',
              color: KoeColor.forGrade(brightness, FsrsGrade.values[i]),
              onPressed: enabled ? () => onGrade(FsrsGrade.values[i]) : null,
            ),
          ),
        ],
      ],
    );
  }
}

class _GradeButton extends StatelessWidget {
  const _GradeButton({
    required this.grade,
    required this.interval,
    required this.color,
    this.onPressed,
  });

  final FsrsGrade grade;
  final String interval;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: color.withValues(alpha: 0.75), width: 1.2),
      ),
      child: InkWell(
        onTap: onPressed == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onPressed!();
              },
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  grade.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  interval,
                  maxLines: 1,
                  style: KoeType.number.copyWith(
                    fontSize: 11,
                    color: color.withValues(alpha: 0.9),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Legacy binary row retained for simple two-way drills where needed.
class BinaryAnswerRow extends StatelessWidget {
  const BinaryAnswerRow({
    super.key,
    required this.onMissed,
    required this.onKnown,
    this.enabled = true,
  });

  final VoidCallback onMissed;
  final VoidCallback onKnown;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: enabled ? onMissed : null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: BorderSide(color: scheme.outline),
              foregroundColor: scheme.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KoeRadius.field),
              ),
            ),
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text("Didn't get it"),
          ),
        ),
        const SizedBox(width: KoeSpace.s8),
        Expanded(
          child: FilledButton.icon(
            onPressed: enabled ? onKnown : null,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Got it'),
          ),
        ),
      ],
    );
  }
}
