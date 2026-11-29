import 'dart:async';

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Listen for five minutes, then talk for sixty seconds without stopping.
///
/// The retell is the bridge between input and output: passive listening leaves
/// nothing behind, and the timer stops you from silently translating instead of
/// speaking.
class RetellScreen extends StatefulWidget {
  const RetellScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<RetellScreen> createState() => _RetellScreenState();
}

class _RetellScreenState extends State<RetellScreen> {
  static const _seconds = 60;

  Timer? _timer;
  int _left = _seconds;
  bool _running = false;
  bool _done = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    setState(() {
      _running = true;
      _done = false;
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (_left <= 1) {
          t.cancel();
          setState(() {
            _left = 0;
            _running = false;
            _done = true;
          });
        } else {
          setState(() => _left--);
        }
      });
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _left = _seconds;
      _running = false;
      _done = false;
    });
  }

  Future<void> _close() async {
    if (widget.sessionId != null) {
      await AppDatabase.instance.completeSession(
        widget.sessionId!,
        spokenMinutes: _done ? 1 : 0,
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return KoePage(
      eyebrow: 'RETELL',
      purpose: 'Listen for five minutes, then talk for one without stopping.',
      scroll: false,
      onEnd: _close,
      exitWarning: _running
          ? 'The timer is running. Leaving ends this retell.'
          : (_done ? null : 'You have not spoken yet. Leaving ends this retell.'),
      primary: _running ? null : (_done ? 'Finish' : 'Start talking'),
      onPrimary: _running ? null : (_done ? _close : _start),
      footer: _running || _done
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _reset,
                child: Text(
                  'Reset timer',
                  style: KoeType.body.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Listen to five minutes of anything at your level — a podcast, a '
            'video, a conversation you overheard. Then press start and retell it '
            'out loud without stopping. Do not translate in your head; keep the '
            'mouth moving even when the sentence is wrong.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              height: 1.6,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Center(
            child: SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    height: 220,
                    child: CircularProgressIndicator(
                      value: _left / _seconds,
                      strokeWidth: 6,
                      backgroundColor:
                          scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      valueColor: AlwaysStoppedAnimation(
                        _done ? KoeColor.matcha : KoeColor.vermilion,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$_left',
                        style: KoeType.display.copyWith(
                          fontSize: 64,
                          fontWeight: FontWeight.w300,
                        ),
                      ),
                      Text(
                        _done ? 'seconds spoken' : 'seconds left',
                        style: KoeType.body.copyWith(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (_done)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeSurface(
                scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'A minute of speaking is a minute of progress',
                    style: KoeType.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: KoeSpace.s4),
                  Text(
                    'Where did you stall? Which word were you reaching for? '
                    'File it in Review — that is the one sentence worth '
                    'learning today.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      height: 1.55,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
