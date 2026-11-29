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
  final _player = AudioPlayer();

  _Phase _phase = _Phase.ready;
  int _index = 0;
  MoraResult? _result;
  Uint8List? _pcm;
  String? _error;
  String? _unavailableReason;
  int _attempts = 0;
  int _spokenSeconds = 0;
  Timer? _timer;

  SpeakingPrompt get _prompt => speakingPrompts[_index];

  @override
  void initState() {
    super.initState();
    _checkMic();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _checkMic() async {
    final available = await _recorder.hasPermission();
    if (!mounted) return;
    if (!available) {
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason =
            'No microphone. This block needs one — it is the only part of '
            'the app that listens.';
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

  StreamSubscription<Uint8List>? _pendingSub;
  List<int>? _pendingChunks;

  Future<void> _stop([
    StreamSubscription<Uint8List>? sub,
    List<int>? chunks,
  ]) async {
    _timer?.cancel();
    final subscription = sub ?? _pendingSub;
    final buffer = chunks ?? _pendingChunks;
    if (subscription == null || buffer == null) return;
    await _recorder.stop();
    await subscription.cancel();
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
    await _player.stop();
    await _player.play(BytesSource(wav));
  }

  Future<void> _next() async {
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
    if (widget.sessionId != null) {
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
        onEnd: _finish,
        primary: 'Skip today',
        onPrimary: _finish,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.mic_off, size: 44, color: scheme.onSurfaceVariant),
              const SizedBox(height: KoeSpace.s16),
              Text('No mic here', style: KoeType.display.copyWith(fontSize: 34)),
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
      onEnd: _finish,
      exitWarning: recording
          ? 'One recording in progress. Leaving throws it away.'
          : null,
      primary: recording
          ? 'Stop'
          : (_phase == _Phase.result ? (last ? 'Finish' : 'Next prompt') : 'Record'),
      onPrimary: recording
          ? () => _stop()
          : (_phase == _Phase.result ? _next : _start),
      footer: _phase == _Phase.result
          ? Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _replay,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text(
                  'Hear it',
                  style: KoeType.body.copyWith(fontSize: 13),
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                recording ? 'REC $_spokenSeconds s' : 'attempts $_attempts',
                style: KoeType.number.copyWith(
                  color: recording ? KoeColor.vermilion : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s24),
          Text(
            _prompt.situation,
            style: KoeType.body.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text(
            _prompt.target,
            style: KoeType.title.copyWith(
              fontSize: 30,
              height: 1.5,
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
          const Spacer(),
          if (_phase == _Phase.analysing)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: KoeSpace.s24),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (_phase == _Phase.result && _result != null) _resultBlock(),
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
        scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _metric('BEATS', r.nuclei.toString(), 'expected ${_prompt.morae}  $diffLabel'),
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
