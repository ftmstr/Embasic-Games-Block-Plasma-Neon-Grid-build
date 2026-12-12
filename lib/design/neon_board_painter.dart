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
  static const _rewardGold = Color(0xFFFFCD6B);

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
  static final Paint _gradientPaint = Paint()..isAntiAlias = true;
  static final Paint _haloPaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;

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
        activeEffect.reward != BoardRewardKind.overload &&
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

    if (activeEffect != null && !activeEffect.isIdle) {
      if (activeEffect.reward != BoardRewardKind.overload) {
        if (activeEffect.kind == BoardEffectKind.neonSweep) {
          _paintLineClear(canvas, size, cellWidth, cellHeight, activeEffect);
        } else if (activeEffect.kind == BoardEffectKind.plasmaSnap) {
          _paintSnap(canvas, size, cellWidth, cellHeight, activeEffect);
        }
      }
      if (activeEffect.reward == BoardRewardKind.record ||
          activeEffect.reward == BoardRewardKind.overload) {
        _paintRewardRim(canvas, size, activeEffect);
      }
    }
  }

  // A single clipped, stationary rim. No overlay on the HUD or result
  // controls, no extra ticker, no blur, and no extension of input lock.
  void _paintRewardRim(Canvas canvas, Size size, BoardEffectState active) {
    final p = active.progress;
    final record = active.reward == BoardRewardKind.record;
    final color = record
        ? (active.reduceMotion || p <= 0.65
            ? _rewardGold
            : Color.lerp(_rewardGold, PlasmaColors.cyan,
                ((p - 0.65) / 0.35).clamp(0.0, 1.0))!)
        : (active.reduceMotion
            ? PlasmaColors.pink
            : Color.lerp(PlasmaColors.violet, PlasmaColors.pink,
                (p * 4.0).clamp(0.0, 1.0))!);
    final opacity = (1.0 - p) * 0.96;
    final rect = (Offset.zero & size).deflate(2.0);
    if (rect.isEmpty) return;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, _boardRadius));
    try {
      _haloPaint.color = color.withValues(alpha: opacity);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, _boardRadius), _haloPaint);
    } finally {
      canvas.restore();
    }
  }

  // One restrained local stroke, clipped to the board. No blur/saveLayer,
  // no change to the settled block colors or hit targets.
  void _paintSnap(Canvas canvas, Size size, double cw, double ch,
      BoardEffectState active) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, _boardRadius));
    try {
      final p = active.progress;
      final cell = cw < ch ? cw : ch;
      final alpha = (1.0 - p) * (active.reduceMotion ? 0.38 : 0.74);
      _haloPaint.color = (active.reduceMotion
              ? PlasmaColors.cyan
              : Color.lerp(PlasmaColors.cyan, PlasmaColors.blue, p)!)
          .withValues(alpha: alpha);
      for (final index in active.placedCells) {
        final x = (index % 8) * cw;
        final y = (index ~/ 8) * ch;
        if (active.reduceMotion) {
          canvas.drawRRect(RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 3, y + 3, cw - 6, ch - 6), _innerRadius),
              _haloPaint);
        } else {
          canvas.drawCircle(Offset(x + cw / 2, y + ch / 2),
              cell * (0.48 + 0.32 * p), _haloPaint);
        }
      }
    } finally {
      canvas.restore();
    }
  }

  void _paintLineClear(Canvas canvas, Size size, double cw, double ch,
      BoardEffectState active) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, _boardRadius));
    try {
      final p = active.progress;
      final travel = active.sweepProgress;
      final pulsing = p <= 80.0 / 330.0;
      final moving = !active.reduceMotion && !pulsing;
      final pulseAlpha = (p / (80.0 / 330.0)).clamp(0.0, 1.0) * 0.42;
      final fade = 1.0 - travel;
      final opacity = moving
          ? (0.42 + 0.34 * 4.0 * travel * fade) * fade
          : active.reduceMotion ? (1.0 - p) * 0.36 : pulseAlpha;
      final shrink = moving ? 1.0 - travel * 0.55 : 1.0;

      // Two shaders per frame at most (row / column), reused over the unique
      // clear-cell union. Intersections are painted once, with row priority.
      // The shader's origin travels along the axis, not the grid or hit area.
      final palette = active.reward != BoardRewardKind.combo
          ? const [PlasmaColors.cyan, PlasmaColors.blue, PlasmaColors.violet]
          : switch (active.rewardCombo) {
              2 => const [PlasmaColors.blue, PlasmaColors.blue, PlasmaColors.violet],
              3 => const [PlasmaColors.violet, PlasmaColors.pink, PlasmaColors.pink],
              _ => const [PlasmaColors.pink, _rewardGold, _rewardGold],
            };
      final colors = moving
          ? [for (final color in palette) color.withValues(alpha: opacity)]
          : const <Color>[];
      final start = -0.4 + travel * 1.1;
      final horizontal = moving && active.clearedRows.isNotEmpty
          ? LinearGradient(colors: colors).createShader(Rect.fromLTWH(
              start * size.width, 0, size.width * 0.75, size.height))
          : null;
      final vertical = moving && active.clearedColumns.isNotEmpty
          ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: colors).createShader(Rect.fromLTWH(
              0, start * size.height, size.width, size.height * 0.75))
          : null;
      _effectPaint.color = (active.reduceMotion ? PlasmaColors.cyan
          : active.reward == BoardRewardKind.combo
              ? palette.first : active.effectColor).withValues(alpha: opacity);
      for (final index in active.clearedCells) {
        final row = index ~/ 8;
        final col = index % 8;
        final center = Offset((col + 0.5) * cw, (row + 0.5) * ch);
        final rect = Rect.fromCenter(center: center,
            width: (cw - 4) * shrink, height: (ch - 4) * shrink);
        final rounded = RRect.fromRectAndRadius(rect, _innerRadius);
        if (active.reduceMotion) {
          _haloPaint.color = PlasmaColors.cyan.withValues(alpha: opacity);
          canvas.drawRRect(rounded, _haloPaint);
        } else if (moving) {
          _gradientPaint.shader = active.clearedRows.contains(row)
              ? horizontal : vertical;
          if (_gradientPaint.shader != null) {
            canvas.drawRRect(rounded, _gradientPaint);
          } else {
            canvas.drawRRect(rounded, _effectPaint);
          }
        } else {
          canvas.drawRRect(rounded, _effectPaint);
        }
      }

      if (!active.reduceMotion) {
        final particleAlpha = (1.0 - p).clamp(0.0, 1.0);
        for (final particle in active.particles) {
          final px = (particle.originCol + particle.vx * p) * cw;
          final py = (particle.originRow + particle.vy * p) * ch;
          _effectPaint.color = particle.color.withValues(alpha: particleAlpha);
          canvas.drawCircle(Offset(px, py), particle.radius, _effectPaint);
        }
      }
    } finally {
      _gradientPaint.shader = null;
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
