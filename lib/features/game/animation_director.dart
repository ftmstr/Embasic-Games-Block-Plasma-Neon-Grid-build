import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../domain/game_engine.dart';

/// Immutable transient particle coordinates normalized in 8x8 cell units.
class PlasmaParticle {
  const PlasmaParticle({
    required this.originRow,
    required this.originCol,
    required this.vx,
    required this.vy,
    required this.radius,
    required this.color,
  });

  final double originRow;
  final double originCol;
  final double vx;
  final double vy;
  final double radius;
  final Color color;
}

enum BoardEffectKind { idle, plasmaSnap, neonSweep }

/// A single dominant presentation-only reward per acknowledged move.
/// Volatile play retains its existing basic effect and feedback.
enum BoardRewardKind { none, combo, record, overload }

BoardRewardKind classifyBoardReward(
  GameState previous,
  MoveResult result, {
  required bool durable,
  required bool recordShown,
}) {
  if (!durable || !result.accepted) return BoardRewardKind.none;
  if (result.state.gameOver) return BoardRewardKind.overload;
  if (!recordShown &&
      previous.bestScore > 0 &&
      result.state.score >= 100 &&
      result.state.score > previous.bestScore &&
      result.state.bestScore > previous.bestScore) {
    return BoardRewardKind.record;
  }
  if (result.clearedCellIndices.isNotEmpty && result.state.combo > 1) {
    return BoardRewardKind.combo;
  }
  return BoardRewardKind.none;
}

/// Immutable deterministic presentation descriptor consumed by the painter.
class BoardEffectState {
  const BoardEffectState({
    this.placedCells = const [],
    this.clearedCells = const [],
    this.clearedRows = const [],
    this.clearedColumns = const [],
    this.effectColor = PlasmaColors.cyan,
    this.progress = 0.0,
    this.reduceMotion = false,
    this.isLineClear = false,
    this.particles = const [],
    this.reward = BoardRewardKind.none,
    this.rewardCombo = 0,
  });

  static const idle = BoardEffectState();

  final List<int> placedCells;
  final List<int> clearedCells;
  final List<int> clearedRows;
  final List<int> clearedColumns;
  final Color effectColor;
  final double progress;
  final bool reduceMotion;
  final bool isLineClear;
  final List<PlasmaParticle> particles;
  final BoardRewardKind reward;
  final int rewardCombo;

  bool get isIdle =>
      placedCells.isEmpty && clearedCells.isEmpty && particles.isEmpty;

  BoardEffectKind get kind => isIdle
      ? BoardEffectKind.idle
      : isLineClear ? BoardEffectKind.neonSweep : BoardEffectKind.plasmaSnap;

  /// The first 80ms of the 330ms sweep is a stationary pulse.
  double get sweepProgress =>
      ((progress * 330.0 - 80.0) / 250.0).clamp(0.0, 1.0);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BoardEffectState &&
          other.progress == progress &&
          other.isLineClear == isLineClear &&
          other.reduceMotion == reduceMotion &&
          other.effectColor == effectColor &&
          other.reward == reward &&
          other.rewardCombo == rewardCombo &&
          identical(other.placedCells, placedCells) &&
          identical(other.clearedCells, clearedCells) &&
          identical(other.clearedRows, clearedRows) &&
          identical(other.clearedColumns, clearedColumns) &&
          identical(other.particles, particles);

  @override
  int get hashCode => Object.hash(
        progress,
        isLineClear,
        reduceMotion,
        effectColor,
        reward,
        rewardCombo,
        identityHashCode(placedCells),
        identityHashCode(clearedCells),
        identityHashCode(clearedRows),
        identityHashCode(clearedColumns),
        identityHashCode(particles),
      );
}

/// Coordinates bounded placement snap (110ms) and plasma line-clear (330ms)
/// animations via one controller and a capped particle pool (<= 64).
class BoardAnimationDirector extends ChangeNotifier {
  BoardAnimationDirector({required TickerProvider vsync})
      : _controller = AnimationController(vsync: vsync) {
    _controller.addListener(_onTick);
    _controller.addStatusListener(_onStatus);
  }

  static const int maxParticles = 64;
  static const Duration placeSnapDuration = Duration(milliseconds: 110);
  static const Duration lineClearDuration = Duration(milliseconds: 330);
  static const Duration reduceMotionPlaceDuration = Duration(milliseconds: 70);
  static const Duration reduceMotionClearDuration = Duration(milliseconds: 90);

  final AnimationController _controller;
  bool _disposed = false;
  List<int> _placedCells = const [];
  List<int> _clearedCells = const [];
  List<int> _clearedRows = const [];
  List<int> _clearedColumns = const [];
  Color _effectColor = PlasmaColors.cyan;
  bool _reduceMotion = false;
  bool _isLineClear = false;
  BoardRewardKind _reward = BoardRewardKind.none;
  int _rewardCombo = 0;
  final List<PlasmaParticle> _particleBuffer = <PlasmaParticle>[];
  List<PlasmaParticle> _frozenParticles = const [];
  BoardEffectState _effect = BoardEffectState.idle;

  BoardEffectState get effect => _effect;
  bool get isAnimating => !_disposed && _controller.isAnimating;

  void trigger(MoveResult result, {required bool reduceMotion,
      BoardRewardKind reward = BoardRewardKind.none}) {
    if (_disposed || !result.accepted) return;
    _controller.stop();
    _placedCells = List<int>.unmodifiable(result.placedCellIndices.toSet());
    _clearedCells = List<int>.unmodifiable(result.clearedCellIndices.toSet());
    _clearedRows = List<int>.unmodifiable(result.clearedRowIndices.toSet());
    _clearedColumns = List<int>.unmodifiable(result.clearedColumnIndices.toSet());
    _effectColor = result.placedColorIndex > 0
        ? PlasmaColors.block(result.placedColorIndex)
        : PlasmaColors.cyan;
    _reduceMotion = reduceMotion;
    _isLineClear = _clearedCells.isNotEmpty;
    _reward = reward;
    _rewardCombo = reward == BoardRewardKind.combo ? result.state.combo : 0;

    _populateParticles();

    final duration = _isLineClear
        ? (reduceMotion ? reduceMotionClearDuration : lineClearDuration)
        : (reduceMotion ? reduceMotionPlaceDuration : placeSnapDuration);
    _controller.duration = duration;
    _syncEffect(0.0);
    _controller.forward(from: 0.0);
  }

  void _populateParticles() {
    _particleBuffer.clear();
    if (_reduceMotion || _clearedCells.isEmpty) {
      _frozenParticles = const [];
      return;
    }

    final perCell = math.max(1, math.min(4, maxParticles ~/ _clearedCells.length));
    for (var i = 0; i < _clearedCells.length && _particleBuffer.length < maxParticles; i++) {
      final index = _clearedCells[i];
      final row = (index ~/ 8) + 0.5;
      final col = (index % 8) + 0.5;
      for (var p = 0; p < perCell && _particleBuffer.length < maxParticles; p++) {
        final angle = ((i * 3 + p * 2) % 8) * (math.pi / 4);
        final speed = 0.65 + (p % 2) * 0.45;
        _particleBuffer.add(PlasmaParticle(
          originRow: row,
          originCol: col,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed,
          radius: 1.8 + (p % 2) * 0.9,
          color: switch (p % 4) {
            0 => PlasmaColors.cyan,
            1 => PlasmaColors.blue,
            2 => PlasmaColors.violet,
            _ => PlasmaColors.text,
          },
        ));
      }
    }
    _frozenParticles = List<PlasmaParticle>.unmodifiable(_particleBuffer);
  }

  // Quantize to the controller's integer-microsecond timeline so equivalent
  // sampled times use identical presentation geometry, independent of float
  // arithmetic at a frame boundary.
  double _sampleProgress(double progress) {
    final micros = _controller.duration!.inMicroseconds;
    return (progress.clamp(0.0, 1.0) * micros).round() / micros;
  }

  void _onTick() {
    if (_disposed) return;
    final progress = _sampleProgress(_controller.value);
    if (progress >= 1.0) {
      // Settle on the exact endpoint rather than waiting an extra vsync.
      cancel();
      return;
    }
    _syncEffect(progress);
    notifyListeners();
  }

  void _onStatus(AnimationStatus status) {
    if (_disposed) return;
    // A forward(from: 0) replay may emit dismissed while resetting the
    // controller. It is not a lifecycle cancellation: clearing the newly
    // staged descriptor here would erase the next accepted move's effect.
    // Explicit cancel/dispose own cleanup; completion alone settles a run.
    if (status == AnimationStatus.completed) {
      cancel();
    }
  }

  void _syncEffect(double progress) {
    _effect = BoardEffectState(
      placedCells: _placedCells,
      clearedCells: _clearedCells,
      clearedRows: _clearedRows,
      clearedColumns: _clearedColumns,
      effectColor: _effectColor,
      progress: progress.clamp(0.0, 1.0),
      reduceMotion: _reduceMotion,
      isLineClear: _isLineClear,
      particles: _frozenParticles,
      reward: _reward,
      rewardCombo: _rewardCombo,
    );
  }

  void cancel() {
    if (_disposed) return;
    _controller.stop();
    _placedCells = const [];
    _clearedCells = const [];
    _clearedRows = const [];
    _clearedColumns = const [];
    _particleBuffer.clear();
    _frozenParticles = const [];
    _isLineClear = false;
    _reward = BoardRewardKind.none;
    _rewardCombo = 0;
    _effect = BoardEffectState.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_onTick);
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    _particleBuffer.clear();
    _frozenParticles = const [];
    super.dispose();
  }
}
