import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/animation_director.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('I004 particle pool enforces <= 64 budget and deterministic completion',
      (tester) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);

    final crossClear = MoveResult(
      state: GameEngine.newGame(seed: 1),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 200,
      clearedRows: 2,
      clearedColumns: 2,
      clearedCells: 28,
      placedCellIndices: const [0, 1, 8, 9],
      clearedCellIndices: List<int>.generate(28, (i) => i),
      clearedRowIndices: const [0, 1],
      clearedColumnIndices: const [0, 1],
      placedColorIndex: 1,
    );

    director.trigger(crossClear, reduceMotion: false);
    expect(director.isAnimating, isTrue);
    expect(director.effect.particles.length, greaterThan(0));
    expect(director.effect.particles.length,
        lessThanOrEqualTo(BoardAnimationDirector.maxParticles));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(director.isAnimating, isFalse);
  });

  testWidgets('I004 ReduceMotion emits zero particles and completes within 90ms',
      (tester) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);

    final rowClear = MoveResult(
      state: GameEngine.newGame(seed: 2),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 105,
      clearedRows: 1,
      clearedColumns: 0,
      clearedCells: 8,
      placedCellIndices: const [7],
      clearedCellIndices: List<int>.generate(8, (i) => i),
      clearedRowIndices: const [0],
      clearedColumnIndices: const [],
      placedColorIndex: 3,
    );

    director.trigger(rowClear, reduceMotion: true);
    expect(director.isAnimating, isTrue);
    expect(director.effect.particles, isEmpty);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 95));
    expect(director.isAnimating, isFalse);
  });

  testWidgets('I004 lifecycle cancel stops animation immediately without state mutation',
      (tester) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);

    final move = MoveResult(
      state: GameEngine.newGame(seed: 3),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 5,
      placedCellIndices: const [0],
      placedColorIndex: 1,
    );
    director.trigger(move, reduceMotion: false);
    expect(director.isAnimating, isTrue);
    director.cancel();
    expect(director.isAnimating, isFalse);
    expect(director.effect.isIdle, isTrue);
  });

  testWidgets('I004-R003 particle list is frozen across ticks and BoardEffectState equality matches idle',
      (tester) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);

    expect(const BoardEffectState(), equals(BoardEffectState.idle));

    final crossClear = MoveResult(
      state: GameEngine.newGame(seed: 5),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 200,
      clearedRows: 1,
      clearedColumns: 1,
      clearedCells: 15,
      placedCellIndices: const [0],
      clearedCellIndices: List<int>.generate(15, (i) => i),
      clearedRowIndices: const [0],
      clearedColumnIndices: const [0],
      placedColorIndex: 2,
    );

    director.trigger(crossClear, reduceMotion: false);
    await tester.pump(const Duration(milliseconds: 50));
    final firstEffect = director.effect;
    final firstParticles = firstEffect.particles;
    expect(firstParticles, isNotEmpty);

    await tester.pump(const Duration(milliseconds: 50));
    final secondEffect = director.effect;
    expect(identical(firstParticles, secondEffect.particles), isTrue);
    expect(firstEffect == secondEffect, isFalse);

    director.cancel();
    expect(director.effect, equals(BoardEffectState.idle));
  });
}
