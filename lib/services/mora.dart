import 'dart:math' as math;
import 'dart:typed_data';

/// What the timing analyser could measure from one recording.
///
/// This is deliberately modest: energy-based nucleus detection can estimate
/// how many beats you produced and how evenly you spaced them. It cannot hear
/// pitch accent, and it never issues a grade — only a comparison you judge.
class MoraResult {
  const MoraResult({
    required this.nuclei,
    required this.meanIntervalMs,
    required this.spreadMs,
    required this.voicedRatio,
    required this.durationMs,
    required this.peakRms,
  });

  /// Estimated vowel nuclei — a proxy for mora count.
  final int nuclei;

  /// Mean spacing between estimated beats.
  final double meanIntervalMs;

  /// Standard deviation of that spacing. High = uneven rhythm.
  final double spreadMs;

  /// Fraction of the recording that carried energy.
  final double voicedRatio;

  final double durationMs;
  final double peakRms;

  /// Coefficient of variation — the single number to look at.
  double get rhythmVariation =>
      meanIntervalMs <= 0 ? 1 : spreadMs / meanIntervalMs;

  bool get tooQuiet => peakRms < 900;

  String get verdict {
    if (tooQuiet) return 'Too quiet to judge — get closer to the mic.';
    if (nuclei == 0) return 'No speech detected.';
    if (rhythmVariation > 0.55) {
      return 'Uneven rhythm. Japanese wants roughly equal beats.';
    }
    if (rhythmVariation > 0.38) {
      return 'Slightly uneven. Worth one more take.';
    }
    return 'Even spacing. This is the part that stops sounding robotic.';
  }
}

/// Analyse 16-bit mono PCM.
///
/// Frames of 20 ms; a nucleus is a contiguous run of frames above an adaptive
/// energy threshold, at least 60 ms aside from its neighbour (Japanese beats sit
/// around 120–200 ms apart, so closer thans that is one beat).
MoraResult analyzePcm16(Uint8List bytes, {int sampleRate = 16000}) {
  final samples = Int16List.view(bytes.buffer, bytes.offsetInBytes,
      bytes.lengthInBytes ~/ 2);
  const frameMs = 20;
  final frameLen = (sampleRate * frameMs / 1000).round();
  if (samples.isEmpty || frameLen == 0) {
    return const MoraResult(
      nuclei: 0,
      meanIntervalMs: 0,
      spreadMs: 0,
      voicedRatio: 0,
      durationMs: 0,
      peakRms: 0,
    );
  }

  final frameCount = samples.length ~/ frameLen;
  final rms = Float64List(frameCount);
  var peak = 0.0;
  for (var f = 0; f < frameCount; f++) {
    var sum = 0.0;
    final start = f * frameLen;
    for (var i = start; i < start + frameLen; i++) {
      final s = samples[i].toDouble();
      sum += s * s;
    }
    final value = math.sqrt(sum / frameLen);
    rms[f] = value;
    if (value > peak) peak = value;
  }

  final threshold = math.max(peak * 0.18, 300.0);
  final minGapFrames = (60 / frameMs).round();

  final centres = <int>[];
  var runStart = -1;
  for (var f = 0; f < frameCount; f++) {
    final on = rms[f] >= threshold;
    if (on && runStart < 0) runStart = f;
    if ((!on || f == frameCount - 1) && runStart >= 0) {
      final end = on ? f : f - 1;
      final centre = ((runStart + end) / 2).round();
      if (centres.isEmpty || centre - centres.last >= minGapFrames) {
        centres.add(centre);
      }
      runStart = -1;
    }
  }

  final intervals = <double>[];
  for (var i = 1; i < centres.length; i++) {
    intervals.add((centres[i] - centres[i - 1]) * frameMs.toDouble());
  }

  final mean = intervals.isEmpty
      ? 0.0
      : intervals.reduce((a, b) => a + b) / intervals.length;
  var spread = 0.0;
  if (intervals.length > 1) {
    var acc = 0.0;
    for (final v in intervals) {
      acc += (v - mean) * (v - mean);
    }
    spread = math.sqrt(acc / intervals.length);
  }

  final voiced = rms.where((v) => v >= threshold).length;

  return MoraResult(
    nuclei: centres.length,
    meanIntervalMs: mean,
    spreadMs: spread,
    voicedRatio: frameCount == 0 ? 0 : voiced / frameCount,
    durationMs: frameCount * frameMs.toDouble(),
    peakRms: peak,
  );
}
