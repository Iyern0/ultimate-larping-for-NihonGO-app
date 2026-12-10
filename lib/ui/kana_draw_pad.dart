import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'tokens.dart';

/// Parsed KanjiVG stroke in `0..109` normalized space, with its starting point
/// for numbered stroke badges.
class ParsedSvgStroke {
  const ParsedSvgStroke({required this.path, required this.start});

  final Path path;
  final Offset start;
}

/// Parses an SVG path `d` string (KanjiVG subset: M/m, L/l, H/h, V/v, C/c,
/// S/s, Q/q, Z/z) into a Flutter [Path] in `0..109` coordinates.
ParsedSvgStroke parseKanjiVgPath(String d) {
  final tokens = RegExp(
    r'[MmLlHhVvCcSsQqZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
  ).allMatches(d).map((m) => m.group(0)!).toList();

  final path = Path();
  var i = 0;
  var cx = 0.0;
  var cy = 0.0;
  var sx = 0.0;
  var sy = 0.0;
  var lastCtrlX = 0.0;
  var lastCtrlY = 0.0;
  var lastCmd = '';
  Offset? firstPoint;

  bool isCmd(String t) =>
      t.length == 1 && 'MmLlHhVvCcSsQqZz'.contains(t);

  double nextNum() => double.parse(tokens[i++]);

  String cmd = 'M';
  while (i < tokens.length) {
    if (isCmd(tokens[i])) {
      cmd = tokens[i++];
      if (cmd == 'Z' || cmd == 'z') {
        path.close();
        cx = sx;
        cy = sy;
        lastCmd = cmd;
        continue;
      }
    }

    switch (cmd) {
      case 'M':
        cx = nextNum();
        cy = nextNum();
        sx = cx;
        sy = cy;
        path.moveTo(cx, cy);
        firstPoint ??= Offset(cx, cy);
        cmd = 'L';
      case 'm':
        cx += nextNum();
        cy += nextNum();
        sx = cx;
        sy = cy;
        path.moveTo(cx, cy);
        firstPoint ??= Offset(cx, cy);
        cmd = 'l';
      case 'L':
        cx = nextNum();
        cy = nextNum();
        path.lineTo(cx, cy);
      case 'l':
        cx += nextNum();
        cy += nextNum();
        path.lineTo(cx, cy);
      case 'H':
        cx = nextNum();
        path.lineTo(cx, cy);
      case 'h':
        cx += nextNum();
        path.lineTo(cx, cy);
      case 'V':
        cy = nextNum();
        path.lineTo(cx, cy);
      case 'v':
        cy += nextNum();
        path.lineTo(cx, cy);
      case 'C':
        final x1 = nextNum();
        final y1 = nextNum();
        final x2 = nextNum();
        final y2 = nextNum();
        cx = nextNum();
        cy = nextNum();
        path.cubicTo(x1, y1, x2, y2, cx, cy);
        lastCtrlX = x2;
        lastCtrlY = y2;
      case 'c':
        final x1 = cx + nextNum();
        final y1 = cy + nextNum();
        final x2 = cx + nextNum();
        final y2 = cy + nextNum();
        cx += nextNum();
        cy += nextNum();
        path.cubicTo(x1, y1, x2, y2, cx, cy);
        lastCtrlX = x2;
        lastCtrlY = y2;
      case 'S':
        final rx = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cx - lastCtrlX
            : cx;
        final ry = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cy - lastCtrlY
            : cy;
        final x2 = nextNum();
        final y2 = nextNum();
        cx = nextNum();
        cy = nextNum();
        path.cubicTo(rx, ry, x2, y2, cx, cy);
        lastCtrlX = x2;
        lastCtrlY = y2;
      case 's':
        final rx = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cx - lastCtrlX
            : cx;
        final ry = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cy - lastCtrlY
            : cy;
        final x2 = cx + nextNum();
        final y2 = cy + nextNum();
        cx += nextNum();
        cy += nextNum();
        path.cubicTo(rx, ry, x2, y2, cx, cy);
        lastCtrlX = x2;
        lastCtrlY = y2;
      case 'Q':
        final qx = nextNum();
        final qy = nextNum();
        cx = nextNum();
        cy = nextNum();
        path.quadraticBezierTo(qx, qy, cx, cy);
        lastCtrlX = qx;
        lastCtrlY = qy;
      case 'q':
        final qx = cx + nextNum();
        final qy = cy + nextNum();
        cx += nextNum();
        cy += nextNum();
        path.quadraticBezierTo(qx, qy, cx, cy);
        lastCtrlX = qx;
        lastCtrlY = qy;
      default:
        i++;
    }
    lastCmd = cmd;
  }

  return ParsedSvgStroke(path: path, start: firstPoint ?? Offset.zero);
}

/// Guided freehand drawing pad with faint KanjiVG stroke guides, numbered start
/// markers, and animated stroke playback.
class KanaDrawPad extends StatefulWidget {
  const KanaDrawPad({
    super.key,
    required this.glyph,
    required this.strokePaths,
  });

  final String glyph;
  final List<String> strokePaths;

  @override
  State<KanaDrawPad> createState() => KanaDrawPadState();
}

class KanaDrawPadState extends State<KanaDrawPad>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  final List<List<Offset>> _userStrokes = [];
  List<ParsedSvgStroke> _parsed = const [];

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..value = 1.0;
    _reparse();
  }

  @override
  void didUpdateWidget(covariant KanaDrawPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.glyph != widget.glyph ||
        oldWidget.strokePaths != widget.strokePaths) {
      _userStrokes.clear();
      _reparse();
      _anim.value = 1.0;
    }
  }

  void _reparse() {
    _parsed = [
      for (final d in widget.strokePaths)
        if (d.isNotEmpty) parseKanjiVgPath(d),
    ];
  }

  void clear() {
    setState(() => _userStrokes.clear());
  }

  void watchStrokes() {
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: koeSurface(
              scheme.surface,
              scheme.outline,
              radius: KoeRadius.card,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(KoeRadius.card),
              child: GestureDetector(
                onPanStart: (d) {
                  setState(() => _userStrokes.add([d.localPosition]));
                },
                onPanUpdate: (d) {
                  if (_userStrokes.isEmpty) return;
                  setState(() => _userStrokes.last.add(d.localPosition));
                },
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (context, _) {
                    return CustomPaint(
                      size: Size.infinite,
                      painter: _KanaPadPainter(
                        glyph: widget.glyph,
                        guides: _parsed,
                        userStrokes: _userStrokes,
                        animValue: _anim.value,
                        isAnimating: _anim.isAnimating,
                        gridColor: scheme.outline.withValues(alpha: 0.45),
                        guideColor: scheme.onSurfaceVariant.withValues(alpha: 0.22),
                        animColor: scheme.secondary,
                        inkColor: scheme.primary,
                        badgeBg: scheme.surfaceContainerHighest,
                        badgeFg: scheme.onSurface,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: KoeSpace.s12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _parsed.isEmpty ? null : watchStrokes,
                icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                label: Text(
                  _parsed.isEmpty
                      ? 'No guide'
                      : 'Watch (${_parsed.length} ${_parsed.length == 1 ? 'stroke' : 'strokes'})',
                ),
              ),
            ),
            const SizedBox(width: KoeSpace.s8),
            OutlinedButton.icon(
              onPressed: _userStrokes.isEmpty ? null : clear,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Clear'),
            ),
          ],
        ),
      ],
    );
  }
}

class _KanaPadPainter extends CustomPainter {
  const _KanaPadPainter({
    required this.glyph,
    required this.guides,
    required this.userStrokes,
    required this.animValue,
    required this.isAnimating,
    required this.gridColor,
    required this.guideColor,
    required this.animColor,
    required this.inkColor,
    required this.badgeBg,
    required this.badgeFg,
  });

  final String glyph;
  final List<ParsedSvgStroke> guides;
  final List<List<Offset>> userStrokes;
  final double animValue;
  final bool isAnimating;
  final Color gridColor;
  final Color guideColor;
  final Color animColor;
  final Color inkColor;
  final Color badgeBg;
  final Color badgeFg;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Quadrant crosshairs for handwriting alignment.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(Offset(w / 2, 0), Offset(w / 2, h), gridPaint);
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), gridPaint);

    if (guides.isNotEmpty) {
      final scaleX = w / 109.0;
      final scaleY = h / 109.0;
      final matrix = Matrix4.diagonal3Values(scaleX, scaleY, 1.0).storage;

      final ghostPaint = Paint()
        ..color = guideColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.055).clamp(6.0, 14.0)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      for (final g in guides) {
        canvas.drawPath(g.path.transform(matrix), ghostPaint);
      }

      if (isAnimating) {
        final total = guides.length;
        final scaled = animValue * total;
        final animPaint = Paint()
          ..color = animColor.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (w * 0.05).clamp(5.0, 12.0)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

        for (var i = 0; i < total; i++) {
          final p = guides[i].path.transform(matrix);
          if (scaled >= i + 1) {
            canvas.drawPath(p, animPaint);
          } else if (scaled > i) {
            final frac = scaled - i;
            for (final metric in p.computeMetrics()) {
              canvas.drawPath(
                metric.extractPath(0, metric.length * frac),
                animPaint,
              );
            }
          }
        }
      }

      // Stroke order number badges.
      for (var i = 0; i < guides.length; i++) {
        final pt = Offset(guides[i].start.dx * scaleX, guides[i].start.dy * scaleY);
        canvas.drawCircle(pt, 9, Paint()..color = badgeBg);
        canvas.drawCircle(
          pt,
          9,
          Paint()
            ..color = guideColor.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: TextStyle(
              color: badgeFg,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: ui.TextDirection.ltr,
        )..layout();
        tp.paint(canvas, pt - Offset(tp.width / 2, tp.height / 2));
      }
    } else {
      // Fallback faint text guide if KanjiVG strokes weren't loaded.
      final tp = TextPainter(
        text: TextSpan(
          text: glyph,
          style: TextStyle(
            fontSize: w * 0.68,
            color: guideColor,
            fontWeight: FontWeight.w400,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
    }

    // User freehand strokes.
    final inkPaint = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.052).clamp(6.0, 14.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in userStrokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, inkPaint.strokeWidth / 2, inkPaint..style = PaintingStyle.fill);
        inkPaint.style = PaintingStyle.stroke;
      } else {
        final p = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (var i = 1; i < stroke.length; i++) {
          p.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(p, inkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _KanaPadPainter old) => true;
}
