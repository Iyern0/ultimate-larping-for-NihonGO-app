import 'package:flutter/material.dart';

import '../theme.dart';
import 'furigana.dart';
import 'tokens.dart';

/// One card, used by every drill. The front is a guess and nothing else; the
/// reading, meaning, example and translation live behind the reveal, in a fixed
/// slot order so the same card never rearranges itself between screens.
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
  });

  /// What the owner must guess: a word, a glyph, a sentence with a blank.
  final String prompt;
  final double promptSize;
  final bool revealed;

  /// Slot 1 — kana and romaji.
  final String? reading;

  /// Slot 2 — the gloss.
  final String? meaning;

  /// Slot 3 — example line, `{漢字|かんじ}` notation allowed.
  final String? example;

  /// Slot 4 — translation of the example.
  final String? translation;

  /// Slot 5 — short facts, e.g. `word`, `12 / 60 seen`, `simplified`.
  final List<String> chips;

  /// Anything a specific deck needs above the chips (audio buttons, images).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      children: [
        Expanded(
          child: Center(
            child: Text(
              prompt,
              textAlign: TextAlign.center,
              style: KoeType.display.copyWith(fontSize: promptSize),
            ),
          ),
        ),
        if (revealed) ...[
          if (reading != null)
            Text(
              reading!,
              textAlign: TextAlign.center,
              style: KoeType.title.copyWith(
                fontSize: 15,
                color: KoeColor.vermilion,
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
          const SizedBox(height: KoeSpace.s8),
        ],
      ],
    );
  }
}

/// The binary answer row. The FSRS batch replaces exactly this widget with four
/// grades; nothing else on the card screens changes.
class BinaryAnswerRow extends StatelessWidget {
  const BinaryAnswerRow({
    super.key,
    required this.onMissed,
    required this.onKnown,
  });

  final VoidCallback onMissed;
  final VoidCallback onKnown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onMissed,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: BorderSide(color: scheme.outline),
              foregroundColor: scheme.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KoeRadius.field),
              ),
            ),
            child: const Text("Didn't get it"),
          ),
        ),
        const SizedBox(width: KoeSpace.s8),
        Expanded(
          child: FilledButton(
            onPressed: onKnown,
            child: const Text('Got it'),
          ),
        ),
      ],
    );
  }
}
