import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../data/database.dart';
import '../data/naturalness.dart';
import '../data/prompts.dart';
import '../services/mora.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/shadow_loop_bar.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';

enum _SpeakMode { prompts, fillers, retell }

enum _Phase { ready, recording, analysing, result, unavailable }

/// Speaking hub: casual prompts with furigana & toggleable Romaji, Fillers &
/// Contractions rehearsal, and the 60-second Retell studio dial.
class SpeakingDrillScreen extends StatefulWidget {
  const SpeakingDrillScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<SpeakingDrillScreen> createState() => _SpeakingDrillScreenState();
}

class _SpeakingDrillScreenState extends State<SpeakingDrillScreen> {
  final _recorder = AudioRecorder();
  AudioPlayer? _player;
  AudioPlayer _ensurePlayer() => _player ??= AudioPlayer();

  _SpeakMode _mode = _SpeakMode.prompts;
  bool _showRomaji = true;

  // Prompts mode
  _Phase _phase = _Phase.ready;
  int _index = 0;
  MoraResult? _result;
  Uint8List? _pcm;
  String? _unavailableReason;
  int _attempts = 0;
  int _spokenSeconds = 0;
  Timer? _recTimer;
  StreamSubscription<Uint8List>? _pendingSub;
  List<int>? _pendingChunks;

  // Fillers mode
  int _fillerIndex = 0;

  // Retell mode
  static const _retellSeconds = 60;
  Timer? _retellTimer;
  int _retellLeft = _retellSeconds;
  bool _retellRunning = false;
  bool _retellDone = false;

  SpeakingPrompt get _prompt => speakingPrompts[_index];
  NaturalnessCard get _filler => naturalnessCards[_fillerIndex];
  bool get _isTabRoot => widget.sessionId == null;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    try {
      final show = await AppDatabase.instance.getBoolSetting(
        'speak_romaji',
        defaultValue: true,
      );
      if (mounted) setState(() => _showRomaji = show);
    } catch (_) {}
  }

  Future<void> _toggleRomaji() async {
    final next = !_showRomaji;
    setState(() => _showRomaji = next);
    try {
      await AppDatabase.instance.setBoolSetting('speak_romaji', next);
    } catch (_) {}
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    _retellTimer?.cancel();
    _pendingSub?.cancel();
    _recorder.dispose().catchError((_) {});
    _player?.dispose().catchError((_) {});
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
              'No microphone permission. Allow mic access to record and hear yourself back.';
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

  Future<void> _startRec() async {
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;
        setState(() {
          _phase = _Phase.unavailable;
          _unavailableReason =
              'No microphone permission. Allow mic access to record and hear yourself back.';
        });
        return;
      }
      final stream = await _recorder
          .startStream(
            const RecordConfig(
              encoder: AudioEncoder.pcm16bits,
              sampleRate: 16000,
              numChannels: 1,
            ),
          )
          .timeout(const Duration(seconds: 4));
      final chunks = <int>[];
      final sub = stream.listen(chunks.addAll);
      setState(() {
        _pcm = null;
        _result = null;
        _phase = _Phase.recording;
        _spokenSeconds = 0;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _spokenSeconds++);
        if (_spokenSeconds >= 20) _stopRec(sub, chunks);
      });
      _pendingSub = sub;
      _pendingChunks = chunks;
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason = 'Microphone timed out while starting.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.unavailable;
        _unavailableReason = 'Could not open the microphone: $e';
      });
    }
  }

  Future<void> _stopRec([
    StreamSubscription<Uint8List>? sub,
    List<int>? chunks,
  ]) async {
    _recTimer?.cancel();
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
    try {
      final wav = _wrapWav(pcm, 16000);
      final player = _ensurePlayer();
      await player.stop().catchError((_) {});
      await player.play(BytesSource(wav));
    } catch (_) {}
  }

  Future<void> _nextPrompt() async {
    await _player?.stop();
    if (_index + 1 >= speakingPrompts.length) {
      await _finishPrompts();
      return;
    }
    setState(() {
      _index++;
      _phase = _Phase.ready;
      _result = null;
      _pcm = null;
    });
  }

  Future<void> _finishPrompts() async {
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
            const SnackBar(
                content: Text('Set complete — starting from prompt 1.')),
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

  void _startRetell() {
    _retellTimer?.cancel();
    setState(() {
      _retellRunning = true;
      _retellDone = false;
      _retellTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (_retellLeft <= 1) {
          t.cancel();
          setState(() {
            _retellLeft = 0;
            _retellRunning = false;
            _retellDone = true;
          });
        } else {
          setState(() => _retellLeft--);
        }
      });
    });
  }

  void _resetRetell() {
    _retellTimer?.cancel();
    setState(() {
      _retellLeft = _retellSeconds;
      _retellRunning = false;
      _retellDone = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final romajiAction = _mode == _SpeakMode.prompts
        ? Padding(
            padding: const EdgeInsets.only(right: KoeSpace.s4),
            child: Material(
              color: _showRomaji
                  ? scheme.primary.withValues(alpha: 0.14)
                  : scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KoeRadius.chip),
                side: BorderSide(
                  color: _showRomaji ? scheme.primary : scheme.outline,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(KoeRadius.chip),
                onTap: _toggleRomaji,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Text(
                    'Romaji ${_showRomaji ? 'ON' : 'OFF'}',
                    style: KoeType.number.copyWith(
                      color:
                          _showRomaji ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          )
        : null;

    final String? primaryLabel;
    final VoidCallback? onPrimary;
    Widget? secondary;

    if (_mode == _SpeakMode.prompts) {
      if (_phase == _Phase.unavailable) {
        primaryLabel = _isTabRoot ? 'Check mic again' : 'Back';
        onPrimary = _isTabRoot ? _checkMic : () => Navigator.of(context).pop();
      } else if (_phase == _Phase.recording) {
        primaryLabel = 'Stop';
        onPrimary = () => _stopRec();
      } else if (_phase == _Phase.result) {
        final last = _index + 1 >= speakingPrompts.length;
        primaryLabel =
            last ? (_isTabRoot ? 'Start over' : 'Finish') : 'Next prompt';
        onPrimary = _nextPrompt;
        secondary = OutlinedButton.icon(
          onPressed: _replay,
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('Hear it'),
        );
      } else {
        primaryLabel = 'Record';
        onPrimary = _startRec;
      }
    } else if (_mode == _SpeakMode.fillers) {
      primaryLabel = _fillerIndex + 1 >= naturalnessCards.length
          ? 'Start fillers over'
          : 'Next natural expression';
      onPrimary = () {
        setState(() {
          _fillerIndex = (_fillerIndex + 1) % naturalnessCards.length;
        });
      };
    } else {
      primaryLabel = _retellRunning
          ? null
          : (_retellDone ? 'Reset timer' : 'Start 60s talking');
      onPrimary = _retellRunning
          ? null
          : (_retellDone ? _resetRetell : _startRetell);
      if (!_retellRunning && _retellLeft < _retellSeconds && !_retellDone) {
        secondary = OutlinedButton(
          onPressed: _resetRetell,
          child: const Text('Reset timer'),
        );
      }
    }

    return KoePage(
      eyebrow: 'SPEAK',
      jpMark: '話',
      purpose: _mode == _SpeakMode.prompts
          ? 'Read with furigana or romaji, then speak out loud.'
          : _mode == _SpeakMode.fillers
              ? 'Rehearse natural fillers, backchannels, and contractions.'
              : 'Talk for 60 seconds without stopping or translating.',
      progress: _mode == _SpeakMode.prompts
          ? (_index + 1, speakingPrompts.length)
          : _mode == _SpeakMode.fillers
              ? (_fillerIndex + 1, naturalnessCards.length)
              : null,
      actions: [?romajiAction],
      onEnd: _isTabRoot ? null : () => Navigator.of(context).pop(),
      primary: primaryLabel,
      onPrimary: onPrimary,
      secondary: secondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_SpeakMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _SpeakMode.prompts,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text('Prompts')),
              ),
              ButtonSegment(
                value: _SpeakMode.fillers,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text('Fillers')),
              ),
              ButtonSegment(
                value: _SpeakMode.retell,
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('60s Retell'),
                ),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: KoeSpace.s16),
          if (_mode == _SpeakMode.prompts) _buildPromptsBody(context),
          if (_mode == _SpeakMode.fillers) _buildFillersBody(context),
          if (_mode == _SpeakMode.retell) _buildRetellBody(context),
        ],
      ),
    );
  }

  Widget _buildPromptsBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final recording = _phase == _Phase.recording;
    final vermilion = KoeColor.vermilion(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(KoeSpace.s24),
          decoration: koeElevatedSurface(
            brightness,
            scheme.surfaceContainerLow,
            recording ? vermilion : scheme.outline,
            radius: KoeRadius.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: koeSurface(
                        scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                        scheme.outline.withValues(alpha: 0.6),
                        radius: KoeRadius.chip,
                      ),
                      child: Text(
                        _prompt.situation,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: KoeType.body.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  if (recording) ...[
                    const SizedBox(width: KoeSpace.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: vermilion.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(KoeRadius.chip),
                        border: Border.all(
                          color: vermilion.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          KoeVoiceWave(
                            active: true,
                            color: vermilion,
                            bars: 3,
                            height: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'REC ${_spokenSeconds}s',
                            style: KoeType.number.copyWith(color: vermilion),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: KoeSpace.s16),
              TappableJpText(
                _prompt.furiganaTarget,
                style: KoeType.title.copyWith(
                  fontSize: 26,
                  height: 1.5,
                  color: scheme.onSurface,
                ),
              ),
              if (_showRomaji) ...[
                const SizedBox(height: KoeSpace.s12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: KoeSpace.s12,
                    vertical: KoeSpace.s8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: isDark ? 0.10 : 0.08),
                    borderRadius: BorderRadius.circular(KoeRadius.field),
                  ),
                  child: Text(
                    _prompt.romaji,
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: KoeColor.softHighlight(brightness),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: KoeSpace.s12),
              Text(
                _prompt.note,
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KoeSpace.s12),
              ShadowLoopBar(ttsText: _prompt.target),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        if (_phase == _Phase.unavailable)
          Container(
            padding: const EdgeInsets.all(KoeSpace.s16),
            decoration: koeElevatedSurface(
              brightness,
              scheme.surfaceContainerLow,
              scheme.outline,
              radius: KoeRadius.field,
            ),
            child: Row(
              children: [
                Icon(Icons.mic_off_outlined, color: vermilion),
                const SizedBox(width: KoeSpace.s12),
                Expanded(
                  child: Text(
                    _unavailableReason ?? 'Microphone unavailable.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_phase == _Phase.analysing)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(KoeSpace.s16),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (_phase == _Phase.result && _result != null) _resultBlock(context),
      ],
    );
  }

  Widget _resultBlock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final r = _result!;
    final diff = r.nuclei - _prompt.morae;
    final diffLabel = diff == 0
        ? 'matches'
        : diff > 0
            ? '+$diff'
            : '$diff';

    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeElevatedSurface(
        brightness,
        scheme.surfaceContainerLow,
        scheme.primary.withValues(alpha: 0.45),
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _metric(
                context,
                'BEATS',
                '${r.nuclei}',
                'expected ${_prompt.morae} $diffLabel',
              ),
              const SizedBox(width: KoeSpace.s12),
              _metric(
                context,
                'EVENNESS',
                (1 - r.rhythmVariation).clamp(0.0, 1.0).toStringAsFixed(2),
                'want > 0.62',
              ),
              const SizedBox(width: KoeSpace.s12),
              _metric(
                context,
                'GAP',
                '${r.meanIntervalMs.round()}',
                'ms / beat',
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),
          const Divider(height: 1),
          const SizedBox(height: KoeSpace.s8),
          Text(r.verdict, style: KoeType.body.copyWith(fontSize: 13)),
        ],
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String val, String sub) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: KoeType.label(scheme.primary)),
          Text(
            val,
            style: KoeType.hero.copyWith(
              fontSize: 22,
              color: scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            sub,
            style: KoeType.body.copyWith(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFillersBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final gold = KoeColor.gold(brightness);
    final card = _filler;

    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: koeElevatedSurface(
        brightness,
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: koeSurface(
              gold.withValues(alpha: 0.14),
              gold.withValues(alpha: 0.45),
              radius: KoeRadius.chip,
            ),
            child: Text(
              card.kind.label.toUpperCase(),
              style: KoeType.label(gold),
            ),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text(
            card.prompt,
            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text(
            card.target,
            style: KoeType.title.copyWith(
              fontSize: 28,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: KoeSpace.s12),
          Text(
            card.note,
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRetellBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          'Listen to 5 minutes of Japanese audio, then speak for 60 seconds straight without stopping to translate.',
          style: KoeType.body.copyWith(
            fontSize: 13,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: KoeSpace.s24),
        KoeRetellDial(
          progress: _retellDone ? 1.0 : _retellLeft / _retellSeconds,
          seconds: _retellDone ? _retellSeconds : _retellLeft,
          caption: _retellDone ? 'seconds spoken' : 'seconds left',
          done: _retellDone,
          active: _retellRunning,
        ),
      ],
    );
  }
}

Uint8List _wrapWav(Uint8List pcm, int sampleRate) {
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
