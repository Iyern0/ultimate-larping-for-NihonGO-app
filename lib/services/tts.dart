import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../data/database.dart';

/// Lazy offline Japanese TTS singleton backed by the OS speech synthesizer.
///
/// Initialization happens lazily on first [speak] or [speakAndWait] call so
/// cold startup stays instant and headless widget/unit tests degrade silently.
class TtsService {
  TtsService._();

  static final instance = TtsService._();

  FlutterTts? _tts;
  bool _configured = false;

  static final RegExp _ruby = RegExp(r'\{([^{}|]+)\|[^{}|]+\}');
  static final RegExp _tag = RegExp(r'\[(sound|img):[^\]]+\]');
  static final RegExp _html = RegExp(r'<[^>]+>');

  /// Strips Koe ruby markup (`{漢字|かな}`), Anki media tags, and HTML.
  static String cleanForSpeech(String raw) {
    return raw
        .replaceAll(_ruby, r'$1')
        .replaceAll(_tag, '')
        .replaceAll(_html, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<FlutterTts?> _ensureReady() async {
    if (!kIsWeb && Platform.isWindows) return null;
    try {
      final tts = _tts ??= FlutterTts();
      if (!_configured) {
        _configured = true;
        await tts.setLanguage('ja-JP');
        await tts.setPitch(1.0);
        await tts.setVolume(1.0);
      }
      return tts;
    } catch (_) {
      return null;
    }
  }

  Future<double> _resolvedMultiplier(double? override) async {
    if (override != null) return override.clamp(0.6, 1.4);
    try {
      final saved = await AppDatabase.instance.getDoubleSetting(
        'tts_rate',
        defaultValue: 0.9,
      );
      return saved.clamp(0.6, 1.4);
    } catch (_) {
      return 0.9;
    }
  }

  double _toEngineRate(double multiplier) =>
      (multiplier * 0.5).clamp(0.25, 0.75);

  /// Speaks cleaned Japanese [text] immediately without blocking the caller.
  Future<void> speak(String text, {double? rateMultiplier}) async {
    final clean = cleanForSpeech(text);
    if (clean.isEmpty) return;
    try {
      final tts = await _ensureReady();
      if (tts == null) return;
      final mult = await _resolvedMultiplier(rateMultiplier);
      await tts.awaitSpeakCompletion(false);
      await tts.setSpeechRate(_toEngineRate(mult));
      await tts.stop();
      await tts.speak(clean);
    } catch (_) {
      // Missing OS speech engine or test environment must never fail the UI.
    }
  }

  /// Speaks cleaned Japanese [text] and waits until utterance completion
  /// (bounded by a timeout so missing completion callbacks never hang).
  Future<void> speakAndWait(
    String text, {
    double? rateMultiplier,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final clean = cleanForSpeech(text);
    if (clean.isEmpty) return;
    try {
      final tts = await _ensureReady();
      if (tts == null) return;
      final mult = await _resolvedMultiplier(rateMultiplier);
      await tts.awaitSpeakCompletion(true);
      await tts.setSpeechRate(_toEngineRate(mult));
      await tts.stop();
      await tts.speak(clean).timeout(timeout, onTimeout: () => 0);
    } catch (_) {
      // Safe fallback when OS TTS engine is unavailable.
    }
  }

  /// Stops any active TTS utterance cleanly.
  Future<void> stop() async {
    try {
      final tts = _tts;
      if (tts == null) return;
      await tts.stop();
    } catch (_) {}
  }
}
