import 'package:flutter/material.dart';

import '../features/game/animation_director.dart';
import 'tokens.dart';

/// Pure presentation of the 8x8 immutable snapshot plus bounded transient
/// animations. Input and scoring stay inside DragTarget/GameEngine layers.
class NeonBoardPainter extends CustomPainter {
  NeonBoardPainter({
    required this.cells,
    BoardAnimationDirector? animationDirector,
  })  : assert(cells.length == 64),
        _animationDirector = animationDirector,
        super(repaint: animationDirector);

  final List<int?> cells;
  final BoardAnimationDirector? _animationDirector;

  BoardEffectState? get effect => _animationDirector?.effect;

  static const Radius _boardRadius = Radius.circular(6);
  static const Radius _cellRadius = Radius.circular(5);
  static const Radius _innerRadius = Radius.circular(4);

  static final Paint _fill = Paint()..isAntiAlias = true;
  static final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  static final Paint _shine = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;
  static final Paint _motif = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.fill;
  static final Paint _effectPaint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final boardRect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(boardRect, _boardRadius),
      _fill..color = PlasmaColors.board,
    );

    final cellWidth = size.width / 8;
    final cellHeight = size.height / 8;
    if (cellWidth <= 0 || cellHeight <= 0) return;
    const inset = 1.5;

    final activeEffect = _animationDirector?.effect;
    final hasSnap = activeEffect != null &&
        !activeEffect.isIdle &&
        !activeEffect.reduceMotion &&
        activeEffect.placedCells.isNotEmpty;

    for (var index = 0; index < 64; index++) {
      final row = index ~/ 8;
      final col = index % 8;
      final left = col * cellWidth + inset;
      final top = row * cellHeight + inset;
      final width = cellWidth - 2 * inset;
      final height = cellHeight - 2 * inset;
      if (width <= 0 || height <= 0) continue;

      final rect = Rect.fromLTWH(left, top, width, height);
      final rounded = RRect.fromRectAndRadius(rect, _cellRadius);
      final colorIndex = cells[index];
      if (colorIndex == null) {
        canvas.drawRRect(rounded, _fill..color = PlasmaColors.empty);
        canvas.drawRRect(
          rounded,
          _stroke..color = PlasmaColors.gridStroke,
        );
        continue;
      }

      var drawRect = rect;
      if (hasSnap && activeEffect.placedCells.contains(index)) {
        final t = activeEffect.isLineClear
            ? (activeEffect.progress * 3.0).clamp(0.0, 1.0)
            : activeEffect.progress;
        final scale = 0.88 + 0.12 * Curves.easeOutBack.transform(t);
        drawRect = Rect.fromCenter(
          center: rect.center,
          width: rect.width * scale,
          height: rect.height * scale,
        );
      }

      final drawRounded = RRect.fromRectAndRadius(drawRect, _cellRadius);
      final color = PlasmaColors.block(colorIndex);
      canvas.drawRRect(
        drawRounded,
        _fill..color = color.withValues(alpha: 0.28),
      );
      final inside = RRect.fromRectAndRadius(drawRect.deflate(1.2), _innerRadius);
      canvas.drawRRect(inside, _fill..color = color);
      canvas.drawRRect(
        inside,
        _stroke..color = PlasmaColors.text.withValues(alpha: 0.6),
      );
      canvas.drawLine(
        Offset(drawRect.left + 5, drawRect.top + 3),
        Offset(drawRect.right - 5, drawRect.top + 3),
        _shine..color = PlasmaColors.text.withValues(alpha: 0.66),
      );
      canvas.drawLine(
        Offset(drawRect.left + 5, drawRect.bottom - 3),
        Offset(drawRect.right - 5, drawRect.bottom - 3),
        _shine..color = PlasmaColors.background.withValues(alpha: 0.55),
      );
      _drawColorVisionCue(canvas, drawRect, colorIndex);
    }

    if (activeEffect != null && !activeEffect.isIdle && activeEffect.isLineClear) {
      _paintLineClear(canvas, size, cellWidth, cellHeight, activeEffect);
    }
  }

  void _paintLineClear(
    Canvas canvas,
    Size size,
    double cellWidth,
    double cellHeight,
    BoardEffectState active,
  ) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, _boardRadius));
    try {
      final p = active.progress;
      final pulseAlpha = p < 0.24
          ? (p / 0.24) * 0.42
          : ((1.0 - p) / 0.76) * 0.42;
      final clampedAlpha = pulseAlpha.clamp(0.0, 0.42);

      _effectPaint.color = active.effectColor.withValues(alpha: clampedAlpha);
      for (final r in active.clearedRows) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, r * cellHeight + 1.5, size.width, cellHeight - 3),
            _cellRadius,
          ),
          _effectPaint,
        );
      }
      for (final c in active.clearedColumns) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(c * cellWidth + 1.5, 0, cellWidth - 3, size.height),
            _cellRadius,
          ),
          _effectPaint,
        );
      }

      if (!active.reduceMotion) {
        final cellAlpha = ((1.0 - p) * 0.8).clamp(0.0, 0.8);
        final shrink = (1.0 - p * 0.55).clamp(0.35, 1.0);
        for (final idx in active.clearedCells) {
          final r = idx ~/ 8;
          final c = idx % 8;
          final center = Offset((c + 0.5) * cellWidth, (r + 0.5) * cellHeight);
          final dissolveRect = Rect.fromCenter(
            center: center,
            width: (cellWidth - 4) * shrink,
            height: (cellHeight - 4) * shrink,
          );
          final dissolveRRect = RRect.fromRectAndRadius(dissolveRect, _innerRadius);
          _effectPaint.color = active.effectColor.withValues(alpha: cellAlpha * 0.75);
          canvas.drawRRect(dissolveRRect, _effectPaint);
          if (dissolveRect.width > 6 && dissolveRect.height > 6) {
            _effectPaint.color = PlasmaColors.text.withValues(alpha: cellAlpha * 0.35);
            canvas.drawRRect(
              RRect.fromRectAndRadius(dissolveRect.deflate(2.0), _innerRadius),
              _effectPaint,
            );
          }
        }

        final particleAlpha = (1.0 - p).clamp(0.0, 1.0);
        for (final particle in active.particles) {
          final px = (particle.originCol + particle.vx * p) * cellWidth;
          final py = (particle.originRow + particle.vy * p) * cellHeight;
          _effectPaint.color = particle.color.withValues(alpha: particleAlpha);
          canvas.drawCircle(Offset(px, py), particle.radius, _effectPaint);
        }
      }
    } finally {
      canvas.restore();
    }
  }

  void _drawColorVisionCue(Canvas canvas, Rect rect, int colorIndex) {
    final cx = rect.center.dx;
    final cy = rect.center.dy;
    final cueColor = PlasmaColors.text.withValues(alpha: 0.45);
    switch (colorIndex) {
      case 1:
        canvas.drawCircle(
          Offset(rect.left + 6, rect.top + 6),
          1.5,
          _motif..color = cueColor,
        );
      case 2:
        canvas.drawLine(
          Offset(cx - 4, cy),
          Offset(cx + 4, cy),
          _shine..color = cueColor,
        );
      case 3:
        canvas.drawCircle(
          Offset(cx, cy),
          2.0,
          _motif..color = cueColor,
        );
      case 4:
        canvas.drawCircle(Offset(cx - 3.2, cy), 1.5, _motif..color = cueColor);
        canvas.drawCircle(Offset(cx + 3.2, cy), 1.5, _motif..color = cueColor);
      default:
        canvas.drawLine(
          Offset(rect.left + 5, rect.bottom - 5),
          Offset(rect.left + 9, rect.bottom - 9),
          _shine..color = cueColor,
        );
    }
  }

  @override
  bool shouldRepaint(covariant NeonBoardPainter oldDelegate) =>
      !identical(oldDelegate.cells, cells) || oldDelegate.effect != effect;
}
