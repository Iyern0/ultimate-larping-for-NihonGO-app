import 'package:flutter/material.dart';

import '../theme.dart';
import 'tokens.dart';

/// The one screen shell. Every screen returns a [KoePage]; none of them builds
/// its own `Scaffold`, `AppBar` or back button.
///
/// Four guarantees are enforced here so they cannot regress per screen:
/// 1. at most one primary action (the bottom filled button),
/// 2. exactly one exit — the `End` button and Android back share one path,
/// 3. the eyebrow and the purpose sentence always render,
/// 4. safe area and keyboard insets are handled once.
class KoePage extends StatelessWidget {
  const KoePage({
    super.key,
    required this.eyebrow,
    required this.purpose,
    this.progress,
    this.primary,
    this.onPrimary,
    this.secondary,
    this.footer,
    this.onEnd,
    this.exitWarning,
    this.scroll = true,
    required this.child,
  });

  /// Small uppercase label, e.g. `WORDS`.
  final String eyebrow;

  /// One sentence saying what this screen is for.
  final String purpose;

  /// `(done, total)`; a thin bar appears when non-null.
  final (int, int)? progress;

  /// Label of the single filled button. Null for read-only screens.
  final String? primary;
  final VoidCallback? onPrimary;

  /// Quiet secondary control rendered above [primary] (e.g. `Reset timer`,
  /// `Hear it`) without hiding [primary].
  final Widget? secondary;

  /// Replaces the primary button slot. Card screens use it for the binary
  /// `Didn't get it` / `Got it` pair, which the FSRS batch swaps for four grades.
  final Widget? footer;

  /// The only way out. Null means this page is a tab root and has no exit.
  final VoidCallback? onEnd;

  /// When set, leaving with cards still in the session asks first.
  final String? exitWarning;

  /// Card screens pin their content; lists scroll.
  final bool scroll;

  final Widget child;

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final total = progress?.$2 ?? 0;
    final done = progress?.$1 ?? 0;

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
        body: SafeArea(
          bottom: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KoeSpace.s24,
                  KoeSpace.s8,
                  KoeSpace.s12,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        eyebrow.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KoeType.label(muted),
                      ),
                    ),
                    if (progress != null)
                      Padding(
                        padding: const EdgeInsets.only(right: KoeSpace.s4),
                        child: Text(
                          '$done / $total',
                          style: KoeType.number.copyWith(color: muted),
                        ),
                      ),
                    if (onEnd != null)
                      TextButton(
                        onPressed: () => _leave(context),
                        style: TextButton.styleFrom(
                          foregroundColor: muted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: KoeSpace.s12,
                          ),
                          minimumSize: const Size(48, 48),
                        ),
                        child: const Text('End', style: TextStyle(fontSize: 14)),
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
                  style: KoeType.body.copyWith(color: muted),
                ),
              ),
              if (progress != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KoeSpace.s24,
                    KoeSpace.s12,
                    KoeSpace.s24,
                    0,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 2,
                      backgroundColor: scheme.outline,
                      valueColor: const AlwaysStoppedAnimation(
                        KoeColor.vermilion,
                      ),
                    ),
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
                    border: Border(
                      top: BorderSide(color: scheme.outline, width: 1),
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
                          onPressed: onPrimary,
                          child: Text(primary!),
                        ),
                    ],
                  ),
                ),
            ],
          ),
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
