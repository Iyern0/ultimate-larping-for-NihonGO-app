import 'dart:async';

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../theme.dart';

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.close), onPressed: _close),
        title: Text(
          'RETELL',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: scheme.onSurfaceVariant,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('One thing in, one minute out',
                  style: theme.textTheme.displaySmall),
              const SizedBox(height: 10),
              Text(
                'Listen to five minutes of anything at your level — a podcast, '
                'a video, a conversation you overheard. Then press start and '
                'retell it out loud without stopping. Do not translate in your '
                'head; keep the mouth moving even when the sentence is wrong.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant, height: 1.6),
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
                            style: const TextStyle(
                              fontSize: 64,
                              fontWeight: FontWeight.w300,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            _done ? 'seconds spoken' : 'seconds left',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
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
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('A minute of speaking is a minute of progress',
                          style: theme.textTheme.titleSmall),
                      const SizedBox(height: 6),
                      Text(
                        'Where did you stall? Which word were you reaching for? '
                        'File it in Review — that is the one sentence worth '
                        'learning today.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _reset,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        side: BorderSide(color: scheme.outline),
                        foregroundColor: scheme.onSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _running ? null : (_done ? _close : _start),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: Text(_running
                          ? 'Keep going…'
                          : (_done ? 'Finish' : 'Start talking')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
