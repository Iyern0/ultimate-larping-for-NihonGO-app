import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets.dart';

class SpeakScreen extends StatelessWidget {
  const SpeakScreen({super.key});

  static const _prompt = 'きのう、なにを食べましたか？';
  static const _romaji = 'kinō, nani o tabemashita ka?';
  static const _english = 'What did you eat yesterday?';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text(
          'SPEAKING GYM',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Text('Answer out loud', style: theme.textTheme.displaySmall),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _prompt,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    height: 1.5,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _romaji,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _english,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: KoeColor.vermilion.withValues(alpha: 0.12),
              border: Border.all(
                color: KoeColor.vermilion.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.mic_none_rounded,
              size: 42,
              color: KoeColor.vermilion,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'Recording arrives in stage 2',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 28),
        const SectionLabel('What this will check'),
        const EmptyNote(
          icon: Icons.straighten,
          title: 'Mora timing, not accent judgement',
          body: 'The analyser measures how long each mora actually took, '
              'whether long vowels and っ got their second beat, and where you '
              'paused. It cannot tell you whether a Japanese person would find '
              'it charming — that needs a human, weekly.',
        ),
        const SizedBox(height: 12),
        const EmptyNote(
          icon: Icons.repeat,
          title: 'Then say it again',
          body: 'A correction is a sentence you say once more, not a note you '
              'read. Anything you get wrong is filed and comes back later.',
        ),
      ],
    );
  }
}
