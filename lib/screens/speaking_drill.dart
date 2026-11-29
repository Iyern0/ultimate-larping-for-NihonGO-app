import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../data/database.dart';
import '../data/prompts.dart';
import '../services/mora.dart';
import '../theme.dart';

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: widget.sessionId == null
            ? null
            : IconButton(icon: const Icon(Icons.close), onPressed: _finish),
        title: Text(
          'SPEAKING',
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
          child: _phase == _Phase.unavailable
              ? _buildUnavailable(theme, scheme)
              : _buildMain(theme, scheme),
        ),
      ),
    );
  }

  Widget _buildUnavailable(ThemeData theme, ColorScheme scheme) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.mic_off, size: 44, color: scheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text('No mic here', style: theme.textTheme.displaySmall),
        const SizedBox(height: 10),
        Text(
          _unavailableReason ?? 'The microphone is unavailable.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: 26),
        FilledButton(onPressed: _finish, child: const Text('Skip today')),
      ],
    );
  }

  Widget _buildMain(ThemeData theme, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${_index + 1} / ${speakingPrompts.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            Text(
              _phase == _Phase.recording ? 'REC $_spokenSeconds s' : 'attempts $_attempts',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _phase == _Phase.recording
                    ? KoeColor.vermilion
                    : scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Text(
          _prompt.situation,
          style: theme.textTheme.titleMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _prompt.target,
          style: const TextStyle(
            fontSize: 30,
            height: 1.5,
            fontWeight: FontWeight.w500,
            color: KoeColor.vermilion,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _prompt.note,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.55,
          ),
        ),
        const Spacer(),
        if (_phase == _Phase.result && _result != null)
          _buildResult(theme, scheme),
        if (_phase == _Phase.analysing)
          const Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.error)),
          ),
        _buildControls(theme, scheme),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildResult(ThemeData theme, ColorScheme scheme) {
    final r = _result!;
    final diff = r.nuclei - _prompt.morae;
    final diffLabel = diff == 0
        ? 'matches'
        : diff > 0
            ? '+$diff'
            : '$diff';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _metric('BEATS', r.nuclei.toString(), 'expected ${_prompt.morae}  $diffLabel'),
              const SizedBox(width: 18),
              _metric(
                  'EVENNESS',
                  (1 - r.rhythmVariation).clamp(0.0, 1.0).toStringAsFixed(2),
                  'want > 0.62'),
              const SizedBox(width: 18),
              _metric('GAP', '${r.meanIntervalMs.round()}', 'ms between beats'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            r.verdict,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurface,
              height: 1.5,
            ),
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
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: KoeColor.matcha,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            sub,
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(ThemeData theme, ColorScheme scheme) {
    if (_phase == _Phase.result) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _replay,
              icon: const Icon(Icons.play_arrow, size: 18),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                side: BorderSide(color: scheme.outline),
                foregroundColor: scheme.onSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: const Text('Hear it'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _next,
              child: Text(_index + 1 >= speakingPrompts.length
                  ? 'Finish'
                  : 'Next prompt'),
            ),
          ),
        ],
      );
    }

    final recording = _phase == _Phase.recording;
    return FilledButton.icon(
      onPressed: recording ? _stop : _start,
      icon: Icon(recording ? Icons.stop : Icons.mic, size: 20),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: recording ? scheme.error : KoeColor.vermilion,
      ),
      label: Text(recording ? 'Stop' : 'Record'),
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
