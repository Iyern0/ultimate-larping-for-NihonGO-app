import 'package:flutter/material.dart';

import '../theme.dart';
import 'tokens.dart';

const _smallKana = 'ゃゅょぁぃぅぇぉャュョァィゥェォ';

/// Splits a kana reading into Japanese morae, combining small glides (`ゃゅょ`)
/// with the preceding character (`きゃ`, `しょ`, etc.).
List<String> splitMorae(String kana) {
  final out = <String>[];
  for (final rune in kana.trim().runes) {
    final ch = String.fromCharCode(rune);
    if (_smallKana.contains(ch) && out.isNotEmpty) {
      out[out.length - 1] = '${out.last}$ch';
    } else if (ch.trim().isNotEmpty) {
      out.add(ch);
    }
  }
  return out;
}

/// Computes High (`true`) / Low (`false`) pitch levels for [moraCount] morae
/// given a standard Japanese [downstep] (`0` = Heiban, `1` = Atamadaka,
/// `2..n-1` = Nakadaka, `n` = Odaka).
List<bool> pitchLevels(int moraCount, int downstep) {
  if (moraCount <= 0) return const [];
  if (downstep == 1) {
    return [true, for (var i = 1; i < moraCount; i++) false];
  }
  if (downstep == 0) {
    return [false, for (var i = 1; i < moraCount; i++) true];
  }
  final drop = downstep.clamp(1, moraCount);
  return [
    false,
    for (var i = 1; i < moraCount; i++) i < drop,
  ];
}

String pitchTypeLabel(int moraCount, int downstep) {
  if (downstep == 0) return 'Heiban [0]';
  if (downstep == 1) return 'Atamadaka [1]';
  if (downstep >= moraCount) return 'Odaka [$downstep]';
  return 'Nakadaka [$downstep]';
}

/// Compact visual Japanese pitch-accent diagram (`overline + drop`) paired with
/// its pattern label (`Heiban [0]`, `Nakadaka [2]`, etc.).
class PitchAccentBadge extends StatelessWidget {
  const PitchAccentBadge({
    super.key,
    required this.reading,
    required this.downstep,
  });

  final String reading;
  final int downstep;

  @override
  Widget build(BuildContext context) {
    final morae = splitMorae(reading);
    if (morae.isEmpty) return const SizedBox.shrink();
    final levels = pitchLevels(morae.length, downstep);
    final scheme = Theme.of(context).colorScheme;
    final accent = KoeColor.softHighlight(Theme.of(context).brightness);
    final label = pitchTypeLabel(morae.length, downstep);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KoeSpace.s12,
        vertical: KoeSpace.s8,
      ),
      decoration: koeSurface(
        scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: KoeSpace.s12,
        runSpacing: KoeSpace.s4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < morae.length; i++)
                _MoraCell(
                  mora: morae[i],
                  high: levels[i],
                  dropAfter: downstep > 0 && i == downstep - 1,
                  accent: accent,
                  muted: scheme.onSurfaceVariant,
                ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: koeSurface(
              scheme.primary.withValues(alpha: 0.14),
              scheme.primary.withValues(alpha: 0.45),
              radius: KoeRadius.chip,
            ),
            child: Text(label, style: KoeType.label(scheme.primary)),
          ),
        ],
      ),
    );
  }
}

class _MoraCell extends StatelessWidget {
  const _MoraCell({
    required this.mora,
    required this.high,
    required this.dropAfter,
    required this.accent,
    required this.muted,
  });

  final String mora;
  final bool high;
  final bool dropAfter;
  final Color accent;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final color = high ? accent : muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        border: Border(
          top: high
              ? BorderSide(color: accent, width: 2)
              : BorderSide.none,
          bottom: !high
              ? BorderSide(color: muted.withValues(alpha: 0.5), width: 1.5)
              : BorderSide.none,
          right: dropAfter
              ? BorderSide(color: accent, width: 2)
              : BorderSide.none,
        ),
      ),
      child: Text(
        mora,
        style: KoeType.body.copyWith(
          fontSize: 15,
          fontWeight: high ? FontWeight.w700 : FontWeight.w500,
          color: color,
          height: 1.15,
        ),
      ),
    );
  }
}
