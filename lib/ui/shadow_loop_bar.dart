import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../services/tts.dart';
import '../theme.dart';
import 'koe_craft.dart';
import 'tokens.dart';

enum _LoopPhase { idle, playingNative, recordingUser, comparing }

/// 1-tap A/B Shadow Loop (F3):
/// Plays native Japanese audio (asset clip or offline TTS) -> records the user
/// with a live waveform -> plays Native -> 350ms pause -> User recording so
/// learners hear pitch and timing gaps immediately.
class ShadowLoopBar extends StatefulWidget {
  const ShadowLoopBar({
    super.key,
    this.audioAsset,
    this.ttsText,
    this.maxRecordSeconds = 6,
  });

  final String? audioAsset;
  final String? ttsText;
  final int maxRecordSeconds;

  @override
  State<ShadowLoopBar> createState() => _ShadowLoopBarState();
}

class _ShadowLoopBarState extends State<ShadowLoopBar> {
  final _recorder = AudioRecorder();
  AudioPlayer? _player;
  _LoopPhase _phase = _LoopPhase.idle;
  int _recordSecLeft = 0;
  Timer? _tick;
  StreamSubscription<Uint8List>? _pcmSub;
  final List<int> _chunks = [];
  Uint8List? _recordedPcm;
  String? _notice;

  @override
  void dispose() {
    _tick?.cancel();
    _pcmSub?.cancel();
    _recorder.dispose().catchError((_) {});
    _player?.dispose().catchError((_) {});
    super.dispose();
  }

  AudioPlayer _ensurePlayer() => _player ??= AudioPlayer();

  Future<void> _playNativeAndWait() async {
    final asset = widget.audioAsset;
    if (asset != null && asset.isNotEmpty) {
      try {
        final player = _ensurePlayer();
        final done = Completer<void>();
        late final StreamSubscription<void> sub;
        sub = player.onPlayerComplete.listen((_) {
          if (!done.isCompleted) done.complete();
        });
        try {
          await player.stop().catchError((_) {});
          await player.play(AssetSource(asset));
          await done.future.timeout(const Duration(seconds: 7), onTimeout: () {});
          return;
        } finally {
          await sub.cancel();
        }
      } catch (_) {
        // Fallback to offline TTS when clip asset fails to play.
      }
    }
    final fallback = widget.ttsText;
    if (fallback != null && fallback.isNotEmpty) {
      await TtsService.instance.speakAndWait(fallback);
    }
  }

  Future<void> _startLoop() async {
    if (_phase != _LoopPhase.idle) return;
    HapticFeedback.selectionClick();
    setState(() {
      _notice = null;
      _phase = _LoopPhase.playingNative;
    });

    await _playNativeAndWait();
    if (!mounted) return;

    await _beginRecording();
  }

  Future<void> _beginRecording() async {
    try {
      final permitted = await _recorder.hasPermission();
      if (!mounted) return;
      if (!permitted) {
        setState(() {
          _phase = _LoopPhase.idle;
          _notice = 'Allow mic access to record and compare your voice.';
        });
        return;
      }

      _chunks.clear();
      final stream = await _recorder
          .startStream(
            const RecordConfig(
              encoder: AudioEncoder.pcm16bits,
              sampleRate: 16000,
              numChannels: 1,
            ),
          )
          .timeout(const Duration(seconds: 4));

      if (!mounted) return;
      _pcmSub = stream.listen(_chunks.addAll);
      setState(() {
        _phase = _LoopPhase.recordingUser;
        _recordSecLeft = widget.maxRecordSeconds;
      });

      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _phase != _LoopPhase.recordingUser) {
          t.cancel();
          return;
        }
        if (_recordSecLeft <= 1) {
          t.cancel();
          _finishRecordingAndCompare();
        } else {
          setState(() => _recordSecLeft--);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _LoopPhase.idle;
        _notice = 'Microphone unavailable here — native audio played.';
      });
    }
  }

  Future<void> _finishRecordingAndCompare() async {
    _tick?.cancel();
    await _pcmSub?.cancel();
    _pcmSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    if (!mounted) return;

    final pcm = Uint8List.fromList(_chunks);
    if (pcm.isEmpty) {
      setState(() => _phase = _LoopPhase.idle);
      return;
    }
    setState(() => _recordedPcm = pcm);
    await _playCompare();
  }

  Future<void> _playCompare() async {
    final pcm = _recordedPcm;
    if (pcm == null || pcm.isEmpty) return;
    if (!mounted) return;
    setState(() {
      _notice = null;
      _phase = _LoopPhase.comparing;
    });

    await _playNativeAndWait();
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    try {
      final player = _ensurePlayer();
      final done = Completer<void>();
      late final StreamSubscription<void> sub;
      sub = player.onPlayerComplete.listen((_) {
        if (!done.isCompleted) done.complete();
      });
      try {
        await player.stop().catchError((_) {});
        await player.play(BytesSource(_pcmToWav(pcm, 16000)));
        await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
      } finally {
        await sub.cancel();
      }
    } catch (_) {}

    if (mounted) setState(() => _phase = _LoopPhase.idle);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final vermilion = KoeColor.vermilion(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: KoeSpace.s8,
          runSpacing: KoeSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_phase == _LoopPhase.recordingUser)
              FilledButton.icon(
                onPressed: _finishRecordingAndCompare,
                style: FilledButton.styleFrom(
                  backgroundColor: vermilion,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: KoeVoiceWave(
                  active: true,
                  color: scheme.onPrimary,
                  bars: 3,
                  height: 14,
                ),
                label: Text('Stop & Compare (${_recordSecLeft}s)'),
              )
            else
              OutlinedButton.icon(
                onPressed: _phase == _LoopPhase.idle ? _startLoop : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: Icon(
                  _phase == _LoopPhase.playingNative
                      ? Icons.graphic_eq_rounded
                      : (_phase == _LoopPhase.comparing
                          ? Icons.compare_arrows_rounded
                          : Icons.loop_rounded),
                  size: 18,
                ),
                label: Text(
                  switch (_phase) {
                    _LoopPhase.idle => 'Shadow Loop',
                    _LoopPhase.playingNative => 'Listen...',
                    _LoopPhase.recordingUser => 'Recording...',
                    _LoopPhase.comparing => 'A/B Comparing...',
                  },
                ),
              ),
            if (_recordedPcm != null && _phase == _LoopPhase.idle)
              OutlinedButton.icon(
                onPressed: _playCompare,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.hearing_rounded, size: 18),
                label: const Text('Compare A/B'),
              ),
          ],
        ),
        if (_notice != null) ...[
          const SizedBox(height: 6),
          Text(
            _notice!,
            style: KoeType.body.copyWith(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

Uint8List _pcmToWav(Uint8List pcm, int sampleRate) {
  final byteRate = sampleRate * 2;
  final header = BytesBuilder();
  void str(String s) => header.add(s.codeUnits);
  void u32(int v) => header.add(
        [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff],
      );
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
