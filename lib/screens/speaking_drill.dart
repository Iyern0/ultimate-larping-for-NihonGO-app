import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../data/database.dart';
import '../data/prompts.dart';
import '../services/mora.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Record the prompt, look at your timing, hear it back.
///
/// The analyser is honest about its limits: it counts beats and measures how
/// evenly you spaced them. Everything else is yours to judge by ear.
class SpeakingDrillScreen extends StatefulWidget {
  const SpeakingDrillScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<SpeakingDrillScreen> createState() => _SpeakingDrillScreenState();
}

enum _Phase { ready, recording, analysing, result, unavailable }

class _SpeakingDrillScreenState extends State<SpeakingDrillScreen> {
  final _recorder = AudioRecorder();
  AudioPlayer? _player;

  AudioPlayer _ensurePlayer() => _player ??= AudioPlayer();

  _Phase _phase = _Phase.ready;
  int _index = 0;
  MoraResult? _result;
  Uint8List? _pcm;
  String? _error;
  String? _unavailableReason;
  int _attempts = 0;
  int _spokenSeconds = 0;
  Timer? _timer;
  StreamSubscription<Uint8List>? _pendingSub;
  List<int>? _pendingChunks;

  SpeakingPrompt get _prompt => speakingPrompts[_index];

  bool get _isTabRoot => widget.sessionId == null;

  @override
  void initState() {
    super.initState();
    _checkMic();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pendingSub?.cancel();
    _recorder.dispose();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _checkMic() async {
    try {
      final available = await _recorder.hasPermission();
      if (!mounted) return;
      if (available) {
        if (_phase == _Phase.unavailable) {
          setState(() {
            _phase = _Phase.ready;
            _unavailableReason = null;
          });
        }
      } else {
        setState(() {
          _phase = _Phase.unavailable;
          _unavailableReason =
              'No microphone permission. Allow mic access to record and measure timing.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason =
            'Microphone is unavailable on this device or environment.';
      });
    }
  }

  Future<void> _start() async {
    try {
      final stream = await _recorder
          .startStream(const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: 16000,
            numChannels: 1,
          ))
          .timeout(const Duration(seconds: 4));
      final chunks = <int>[];
      final sub = stream.listen(chunks.addAll);
      setState(() {
        _pcm = null;
        _result = null;
        _error = null;
        _phase = _Phase.recording;
        _spokenSeconds = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _spokenSeconds++);
        if (_spokenSeconds >= 20) _stop(sub, chunks);
      });
      _pendingSub = sub;
      _pendingChunks = chunks;
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason =
            'The microphone did not start. On Android this usually means the '
            'mic is busy or the emulator has no audio input.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason = 'Could not open the microphone: $e';
      });
    }
  }

  Future<void> _stop([
    StreamSubscription<Uint8List>? sub,
    List<int>? chunks,
  ]) async {
    _timer?.cancel();
    final subscription = sub ?? _pendingSub;
    final buffer = chunks ?? _pendingChunks;
    _pendingSub = null;
    _pendingChunks = null;
    if (subscription == null || buffer == null) return;
    try {
      await _recorder.stop();
    } finally {
      await subscription.cancel();
    }
    if (!mounted) return;
    setState(() => _phase = _Phase.analysing);
    final bytes = Uint8List.fromList(buffer);
    final result = analyzePcm16(bytes);
    if (!mounted) return;
    setState(() {
      _pcm = bytes;
      _result = result;
      _attempts++;
      _phase = _Phase.result;
    });
  }

  Future<void> _replay() async {
    final pcm = _pcm;
    if (pcm == null) return;
    final wav = _wrapWav(pcm, 16000);
    final player = _ensurePlayer();
    await player.stop();
    await player.play(BytesSource(wav));
  }

  Future<void> _next() async {
    await _player?.stop();
    if (_index + 1 >= speakingPrompts.length) {
      await _finish();
      return;
    }
    setState(() {
      _index++;
      _phase = _Phase.ready;
      _result = null;
      _pcm = null;
    });
  }

  Future<void> _finish() async {
    await _player?.stop();
    if (_isTabRoot) {
      setState(() {
        _index = 0;
        _phase = _Phase.ready;
        _result = null;
        _pcm = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Set complete — starting from prompt 1.')),
          );
      }
      return;
    }
    if (widget.sessionId != null && _attempts > 0) {
      await AppDatabase.instance
          .completeSession(widget.sessionId!, spokenMinutes: _attempts);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (_phase == _Phase.unavailable) {
      return KoePage(
        eyebrow: 'SPEAKING',
        purpose: 'This block needs a microphone.',
        scroll: false,
        onEnd: _isTabRoot ? null : _finish,
        primary: _isTabRoot ? 'Check mic again' : 'Skip today',
        onPrimary: _isTabRoot ? _checkMic : _finish,
        child: Center(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(KoeSpace.s24),
            decoration: koeSurface(
              scheme.surfaceContainerLow,
              scheme.outline,
              radius: KoeRadius.card,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.mic_off_outlined,
                    size: 40, color: scheme.onSurfaceVariant),
                const SizedBox(height: KoeSpace.s16),
                Text('No mic here',
                    style: KoeType.display.copyWith(fontSize: 30)),
                const SizedBox(height: KoeSpace.s8),
                Text(
                  _unavailableReason ?? 'The microphone is unavailable.',
                  textAlign: TextAlign.center,
                  style: KoeType.body.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final recording = _phase == _Phase.recording;
    final last = _index + 1 >= speakingPrompts.length;

    return KoePage(
      eyebrow: 'SPEAKING',
      purpose: recording
          ? 'Recording — keep talking.'
          : (_phase == _Phase.result
              ? 'Listen back, then move on.'
              : 'Read the target, then record it out loud.'),
      progress: (_index + 1, speakingPrompts.length),
      scroll: false,
      onEnd: _isTabRoot ? null : _finish,
      exitWarning: recording
          ? 'One recording in progress. Leaving throws it away.'
          : null,
      primary: recording
          ? 'Stop'
          : (_phase == _Phase.result
              ? (last ? (_isTabRoot ? 'Start over' : 'Finish') : 'Next prompt')
              : 'Record'),
      onPrimary: recording
          ? () => _stop()
          : (_phase == _Phase.result ? _next : _start),
      secondary: _phase == _Phase.result
          ? OutlinedButton.icon(
              onPressed: _replay,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Hear it'),
            )
          : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: recording
                                  ? KoeColor.vermilion
                                  : scheme.outline,
                            ),
                          ),
                          const SizedBox(width: KoeSpace.s8),
                          Text(
                            recording
                                ? 'REC $_spokenSeconds s'
                                : 'attempts $_attempts',
                            style: KoeType.number.copyWith(
                              color: recording
                                  ? KoeColor.vermilion
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KoeSpace.s16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(KoeSpace.s16),
                        decoration: koeSurface(
                          scheme.surfaceContainerLow,
                          scheme.outline,
                          radius: KoeRadius.card,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _prompt.situation,
                              style: KoeType.body.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: KoeSpace.s12),
                            Text(
                              _prompt.target,
                              style: KoeType.title.copyWith(
                                fontSize: 28,
                                height: 1.45,
                                color: KoeColor.vermilion,
                              ),
                            ),
                            const SizedBox(height: KoeSpace.s8),
                            Text(
                              _prompt.note,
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
                  const SizedBox(height: KoeSpace.s16),
                  Column(
                    children: [
                      if (_phase == _Phase.analysing)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: KoeSpace.s24),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      if (_phase == _Phase.result && _result != null)
                        _resultBlock(),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: KoeSpace.s12),
                          child: Text(
                            _error!,
                            style: KoeType.body.copyWith(
                              fontSize: 13,
                              color: scheme.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _resultBlock() {
    final scheme = Theme.of(context).colorScheme;
    final r = _result!;
    final diff = r.nuclei - _prompt.morae;
    final diffLabel = diff == 0
        ? 'matches'
        : diff > 0
            ? '+$diff'
            : '$diff';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: KoeSpace.s16,
        vertical: KoeSpace.s12,
      ),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _metric('BEATS', r.nuclei.toString(),
                  'expected ${_prompt.morae}  $diffLabel'),
              const SizedBox(width: KoeSpace.s16),
              _metric(
                  'EVENNESS',
                  (1 - r.rhythmVariation).clamp(0.0, 1.0).toStringAsFixed(2),
                  'want > 0.62'),
              const SizedBox(width: KoeSpace.s16),
              _metric('GAP', '${r.meanIntervalMs.round()}', 'ms between beats'),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),
          Text(
            r.verdict,
            style: KoeType.body.copyWith(fontSize: 13, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, String sub) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: KoeType.label(KoeColor.matcha)),
          const SizedBox(height: KoeSpace.s4),
          Text(value, style: KoeType.title.copyWith(fontSize: 22)),
          Text(
            sub,
            style: KoeType.body.copyWith(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal 44-byte WAV header so the player can take raw PCM.
Uint8List _wrapWav(Uint8List pcm, int sampleRate) {
  final byteRate = sampleRate * 2;
  final header = BytesBuilder();
  void str(String s) => header.add(s.codeUnits);
  void u32(int v) =>
      header.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
  void u16(int v) => header.add([v & 0xff, (v >> 8) & 0xff]);

  str('RIFF');
  u32(36 + pcm.length);
  str('WAVE');
  str('fmt ');
  u32(16);
  u16(1);
  u16(1);
  u32(sampleRate);
  u32(byteRate);
  u16(2);
  u16(16);
  str('data');
  u32(pcm.length);
  return Uint8List.fromList([...header.toBytes(), ...pcm]);
}
