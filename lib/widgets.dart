import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';
import 'ui/tokens.dart';

/// Accent colour per block kind — meaningful, not decorative.
Color accentFor(BlockKind kind, ColorScheme scheme, Brightness brightness) =>
    switch (kind) {
      BlockKind.naturalness || BlockKind.speaking => scheme.primary,
      BlockKind.vocab || BlockKind.review => KoeColor.success(brightness),
      BlockKind.grammar => KoeColor.warning(brightness),
      BlockKind.kana || BlockKind.input || BlockKind.retell =>
        KoeColor.info(brightness),
    };

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KoeType.label(scheme.onSurfaceVariant),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: KoeSpace.s8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class BlockCard extends StatelessWidget {
  const BlockCard({
    super.key,
    required this.position,
    required this.block,
    this.onTap,
  });

  final int position;
  final SessionBlock block;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = accentFor(block.kind, scheme, theme.brightness);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KoeSpace.s16,
            KoeSpace.s12,
            KoeSpace.s12,
            KoeSpace.s12,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  position.toString().padLeft(2, '0'),
                  style: KoeType.number.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 2.0,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          block.kind.label.toUpperCase(),
                          style: KoeType.label(accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: KoeSpace.s4),
                    Text(block.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: KoeSpace.s4),
                    Text(
                      block.instruction,
                      style: KoeType.body.copyWith(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KoeSpace.s8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${block.minutes}m',
                        style: KoeType.number.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.accent,
    this.caption,
  });

  final String label;
  final String value;
  final Color accent;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label.toUpperCase(),
              style: KoeType.label(theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 2),
              Text(
                caption!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Empty state that explains the mechanism instead of apologising.
class EmptyNote extends StatelessWidget {
  const EmptyNote({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: scheme.onSurfaceVariant),
          const SizedBox(height: KoeSpace.s12),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: KoeSpace.s4),
          Text(
            body,
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
