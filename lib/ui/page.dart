import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'koe_craft.dart';
import 'tokens.dart';

/// The one screen shell. Every screen returns a [KoePage]; none of them builds
/// its own `Scaffold`, `AppBar` or back button.
///
/// Four guarantees are enforced here so they cannot regress per screen:
/// 1. at most one primary action (the bottom filled button),
/// 2. exactly one exit — the `End` button and Android back share one path,
/// 3. the soft rounded title and purpose sentence always render,
/// 4. safe area and keyboard insets are handled once.
class KoePage extends StatelessWidget {
  const KoePage({
    super.key,
    required this.eyebrow,
    required this.purpose,
    this.jpMark,
    this.topBanner,
    this.progress,
    this.primary,
    this.onPrimary,
    this.secondary,
    this.footer,
    this.actions,
    this.onEnd,
    this.exitWarning,
    this.scroll = true,
    required this.child,
  });

  /// Screen title, e.g. `TODAY` (softly title-cased in Nunito display).
  final String eyebrow;

  /// Optional compact Japanese mark shown beside the title.
  final String? jpMark;

  /// Optional pinned sub-navigation or banner below the purpose line.
  final Widget? topBanner;

  /// One sentence saying what this screen is for.
  final String purpose;

  /// `(done, total)`; a smooth progress pill bar appears when non-null.
  final (int, int)? progress;

  /// Label of the single filled button. Null for read-only screens.
  final String? primary;
  final VoidCallback? onPrimary;

  /// Quiet secondary control rendered above [primary].
  final Widget? secondary;

  /// Replaces the primary button slot (e.g., 4-grade FSRS answer row).
  final Widget? footer;

  /// Optional compact header actions (48x48 touch targets).
  final List<Widget>? actions;

  /// The only way out. Null means this page is a tab root and has no exit.
  final VoidCallback? onEnd;

  /// When set, leaving with cards still in the session asks first.
  final String? exitWarning;

  /// Card screens pin their content; lists scroll.
  final bool scroll;

  final Widget child;

  static const _acronyms = {
    'JLPT',
    'FSRS',
    'N5',
    'N4',
    'N3',
    'N2',
    'N1',
    'AI',
    'OK',
  };

  static String _formatTitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed != trimmed.toUpperCase()) return trimmed;
    final parts = trimmed.split(' ');
    return [
      for (final word in parts)
        if (word.isEmpty || _acronyms.contains(word))
          word
        else if (word.length == 1)
          word
        else
          '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
    ].join(' ');
  }

  Future<void> _leave(BuildContext context) async {
    final onEnd = this.onEnd;
    if (onEnd == null) return;
    final warning = exitWarning;
    if (warning != null) {
      final scheme = Theme.of(context).colorScheme;
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave this session?'),
          content: Text(warning),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep going'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: scheme.primary),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (leave != true) return;
    }
    onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    final total = progress?.$2 ?? 0;
    final done = progress?.$1 ?? 0;
    final titleText = _formatTitle(eyebrow);

    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: KoeSpace.s24),
      child: child,
    );

    final hasDock = footer != null || primary != null || secondary != null;

    return PopScope(
      canPop: onEnd == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _leave(context);
      },
      child: Scaffold(
        body: Stack(
          children: [
            const KoeAmbientBackdrop(),
            SafeArea(
              bottom: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      onEnd != null ? KoeSpace.s12 : KoeSpace.s24,
                      KoeSpace.s12,
                      KoeSpace.s12,
                      0,
                    ),
                    child: Row(
                      children: [
                        if (onEnd != null) ...[
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              _leave(context);
                            },
                            icon: const Icon(Icons.arrow_back_rounded),
                            color: scheme.onSurface,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                          ),
                          const SizedBox(width: KoeSpace.s4),
                        ],
                        if (jpMark != null) ...[
                          KoeHankoStamp(
                            glyph: jpMark!,
                            color: scheme.primary,
                            size: 26,
                          ),
                          const SizedBox(width: KoeSpace.s8),
                        ],
                        Expanded(
                          child: Text(
                            titleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KoeType.pageTitle.copyWith(
                              fontSize: 24,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (progress != null)
                          Padding(
                            padding: const EdgeInsets.only(right: KoeSpace.s4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: koeSurface(
                                scheme.surfaceContainerHigh,
                                Colors.transparent,
                                radius: KoeRadius.chip,
                              ),
                              child: Text(
                                '$done/$total',
                                style: KoeType.number.copyWith(color: muted),
                              ),
                            ),
                          ),
                        ...?actions,
                        if (onEnd != null)
                          TextButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              _leave(context);
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: muted,
                              padding: const EdgeInsets.symmetric(
                                horizontal: KoeSpace.s12,
                              ),
                              minimumSize: const Size(48, 48),
                            ),
                            child: const Text('End',
                                style: TextStyle(fontSize: 14)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      KoeSpace.s24,
                      KoeSpace.s4,
                      KoeSpace.s24,
                      0,
                    ),
                    child: Text(
                      purpose,
                      style: KoeType.body.copyWith(
                        fontSize: 14,
                        color: muted,
                      ),
                    ),
                  ),
                  if (topBanner != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        KoeSpace.s24,
                        KoeSpace.s12,
                        KoeSpace.s24,
                        0,
                      ),
                      child: topBanner!,
                    ),
                  if (progress != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        KoeSpace.s24,
                        KoeSpace.s12,
                        KoeSpace.s24,
                        0,
                      ),
                      child: KoeProgressBar(
                        value: total == 0 ? 0 : done / total,
                        height: 5,
                        backgroundColor:
                            scheme.surfaceContainerHigh.withValues(alpha: 0.8),
                      ),
                    ),
                  Expanded(
                    child: scroll
                        ? SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                              vertical: KoeSpace.s16,
                            ),
                            child: body,
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: KoeSpace.s16,
                            ),
                            child: body,
                          ),
                  ),
                  if (hasDock)
                    Container(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow.withValues(alpha: 0.94),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(KoeRadius.card),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        KoeSpace.s24,
                        KoeSpace.s12,
                        KoeSpace.s24,
                        KoeSpace.s16 + MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (secondary != null) ...[
                            secondary!,
                            if (footer != null || primary != null)
                              const SizedBox(height: KoeSpace.s8),
                          ],
                          if (footer != null)
                            footer!
                          else if (primary != null)
                            FilledButton(
                              onPressed: onPrimary == null
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      onPrimary!();
                                    },
                              child: Text(primary!),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Push a [KoePage] with no app bar and no hand-built transitions.
Future<T?> pushKoeScreen<T>(BuildContext context, KoePage page) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(builder: (_) => page),
  );
}
