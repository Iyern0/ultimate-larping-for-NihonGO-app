import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'tokens.dart';

/// Soft atmospheric radial wash behind the top-right header.
class KoeAmbientBackdrop extends StatelessWidget {
  const KoeAmbientBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Positioned.fill(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.8, -0.9),
              radius: 1.15,
              colors: [
                scheme.primary.withValues(alpha: isDark ? 0.08 : 0.08),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft rounded pastel badge containing a calm Japanese character mark.
class KoeHankoStamp extends StatelessWidget {
  const KoeHankoStamp({
    super.key,
    required this.glyph,
    required this.color,
    this.size = 28,
  });

  final String glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Text(
        glyph,
        style: TextStyle(
          fontSize: size * 0.52,
          fontWeight: FontWeight.w700,
          height: 1.0,
          color: color,
        ),
      ),
    );
  }
}

/// Soft pill switcher for multi-mode screens (`Vocab`, `Progress`).
class KoeSoftTabs extends StatelessWidget {
  const KoeSoftTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerHigh.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(KoeRadius.chip),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (i == index) return;
                  HapticFeedback.selectionClick();
                  onChanged(i);
                },
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 8,
                  ),
                  decoration: i == index
                      ? koeElevatedSurface(
                          brightness,
                          scheme.surfaceContainerLow,
                          scheme.outline,
                          radius: KoeRadius.chip,
                        )
                      : const BoxDecoration(color: Colors.transparent),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: KoeType.fontDisplay,
                        fontSize: 13,
                        fontWeight:
                            i == index ? FontWeight.w700 : FontWeight.w600,
                        color: i == index
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Animated acoustic bars; strictly static when [active] is false so idle
/// screens and widget tests never run an unbounded animation loop.
class KoeVoiceWave extends StatefulWidget {
  const KoeVoiceWave({
    super.key,
    required this.active,
    required this.color,
    this.bars = 5,
    this.height = 22,
  });

  final bool active;
  final Color color;
  final int bars;
  final double height;

  @override
  State<KoeVoiceWave> createState() => _KoeVoiceWaveState();
}

class _KoeVoiceWaveState extends State<KoeVoiceWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant KoeVoiceWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (widget.active && !disabled) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * 2 * math.pi;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.bars; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                _buildBar(i, t),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildBar(int index, double phase) {
    final rest = [0.35, 0.72, 1.0, 0.65, 0.4][index % 5];
    final factor = widget.active
        ? 0.3 + 0.7 * (0.5 + 0.5 * math.sin(phase + index * 1.15))
        : rest;
    return Container(
      width: 3.5,
      height: (widget.height * factor).clamp(4.0, widget.height),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: widget.active ? 0.92 : 0.55),
        borderRadius: BorderRadius.circular(KoeRadius.chip),
      ),
    );
  }
}

/// Smooth animated rounded progress pill.
class KoeProgressBar extends StatelessWidget {
  const KoeProgressBar({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.height = 6,
  });

  final double value;
  final Color? color;
  final Color? backgroundColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clamped = value.clamp(0.0, 1.0);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final fill = color ?? scheme.primary;
    final track = backgroundColor ?? scheme.surfaceContainerHighest;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, animVal, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(KoeRadius.chip),
          child: SizedBox(
            height: height,
            child: LinearProgressIndicator(
              value: animVal,
              minHeight: height,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation(fill),
            ),
          ),
        );
      },
    );
  }
}

/// Soft physical flashcard stack effect: gently offset deck layer beneath
/// the active study face.
class KoeStackedCard extends StatelessWidget {
  const KoeStackedCard({
    super.key,
    required this.child,
    this.decoration,
    this.padding = const EdgeInsets.symmetric(
      horizontal: KoeSpace.s16,
      vertical: KoeSpace.s24,
    ),
  });

  final Widget child;
  final BoxDecoration? decoration;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final mainDecoration = decoration ??
        koeElevatedSurface(
          brightness,
          scheme.surfaceContainerLow,
          scheme.outline,
        );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 14,
          right: 14,
          bottom: 0,
          height: 22,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(
                alpha: brightness == Brightness.dark ? 0.10 : 0.08,
              ),
              borderRadius: BorderRadius.circular(KoeRadius.card),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Container(
            width: double.infinity,
            padding: padding,
            decoration: mainDecoration,
            child: child,
          ),
        ),
      ],
    );
  }
}

/// Tactile press wrapper with a gentle spring scale + haptic click.
class KoePressable extends StatefulWidget {
  const KoePressable({
    super.key,
    this.onTap,
    required this.child,
    this.borderRadius,
  });

  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius? borderRadius;

  @override
  State<KoePressable> createState() => _KoePressableState();
}

class _KoePressableState extends State<KoePressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final scaled = AnimatedScale(
      scale: _pressed ? 0.985 : 1.0,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 90),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );

    if (widget.onTap == null) {
      return Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: scaled,
      );
    }

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap!();
          },
          borderRadius:
              widget.borderRadius ?? BorderRadius.circular(KoeRadius.card),
          child: scaled,
        ),
      ),
    );
  }
}

/// Custom-painted 60-second Retell studio dial with subtle ticks, soft arc, and
/// live acoustic wave when recording/speaking.
class KoeRetellDial extends StatelessWidget {
  const KoeRetellDial({
    super.key,
    required this.progress,
    required this.seconds,
    required this.caption,
    required this.done,
    required this.active,
  });

  final double progress;
  final int seconds;
  final String caption;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final accent = done
        ? KoeColor.success(brightness)
        : (active ? KoeColor.vermilion(brightness) : scheme.primary);

    return SizedBox(
      width: 210,
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(210, 210),
            painter: _RetellDialPainter(
              progress: progress.clamp(0.0, 1.0),
              trackColor: scheme.outline,
              activeColor: accent,
              tickColor: scheme.onSurfaceVariant.withValues(alpha: 0.28),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$seconds',
                style: KoeType.hero.copyWith(
                  fontSize: 52,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                caption,
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (active) ...[
                const SizedBox(height: KoeSpace.s8),
                KoeVoiceWave(active: true, color: accent, height: 18),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RetellDialPainter extends CustomPainter {
  const _RetellDialPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
    required this.tickColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;
  final Color tickColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 4;
    final ringRadius = outerRadius - 12;

    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final angle = -math.pi / 2 + (i * 2 * math.pi / 60);
      final isMajor = i % 5 == 0;
      tickPaint.strokeWidth = isMajor ? 1.8 : 1.0;
      tickPaint.color = tickColor;
      final r1 = outerRadius - (isMajor ? 6 : 3);
      final p1 = Offset(
        center.dx + r1 * math.cos(angle),
        center.dy + r1 * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + outerRadius * math.cos(angle),
        center.dy + outerRadius * math.sin(angle),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = trackColor.withValues(alpha: 0.45);
    canvas.drawCircle(center, ringRadius, trackPaint);

    if (progress > 0) {
      final sweep = 2 * math.pi * progress;
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = activeColor;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: ringRadius),
        -math.pi / 2,
        sweep,
        false,
        arcPaint,
      );

      final endAngle = -math.pi / 2 + sweep;
      final dotCenter = Offset(
        center.dx + ringRadius * math.cos(endAngle),
        center.dy + ringRadius * math.sin(endAngle),
      );
      canvas.drawCircle(
        dotCenter,
        5.5,
        Paint()..color = activeColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(dotCenter, 3.2, Paint()..color = activeColor);
    }
  }

  @override
  bool shouldRepaint(covariant _RetellDialPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}
