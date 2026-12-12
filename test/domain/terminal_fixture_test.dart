import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:flutter_test/flutter_test.dart';

GameState _snapshot(List<int> holes) {
  final board = List<int?>.filled(64, 2);
  for (final index in holes) {
    board[index] = null;
  }
  return GameState(
    board: board,
    tray: [PieceCatalog.byId('single'), PieceCatalog.byId('square2'),
      PieceCatalog.byId('square2')],
    score: 99, bestScore: 99, combo: 2, rngState: 12, turnId: 10,
  );
}

int _legalAnchors(GameState state, Piece piece, int side) {
  var count = 0;
  for (var row = 0; row < side; row++) {
    for (var col = 0; col < side; col++) {
      if (GameEngine.canPlace(state, piece, row, col)) count++;
    }
  }
  return count;
}

List<int> _holes(GameState state) => [
  for (var i = 0; i < 64; i++)
    if (state.board[i] == null) i,
];

const _move = MoveAction(trayIndex: 0, row: 7, col: 7, expectedTurnId: 10);

void main() {
  test('I010-D004a-N legacy fixture clears 60 cells and is not terminal', () {
    final state = _snapshot([7, 56, 63]);
    final original = state.toJson();
    final result = GameEngine.applyMove(state, _move);
    expect(result.accepted, isTrue);
    expect(result.error, MoveError.none);
    expect(result.clearedRows, 6);
    expect(result.clearedColumns, 6);
    expect(result.clearedRowIndices, [1, 2, 3, 4, 5, 6]);
    expect(result.clearedColumnIndices, [1, 2, 3, 4, 5, 6]);
    expect(result.clearedCells, 60);
    expect(result.clearedCellIndices.toSet(), hasLength(60));
    expect(result.placedCellIndices, [63]);
    expect(result.scoreDelta, 940);
    expect(result.state.score, 1039);
    expect(result.state.bestScore, 1039);
    expect(result.state.combo, 3);
    expect(result.state.turnId, 11);
    expect(result.state.rngState, 12);
    expect(result.state.tray.map((p) => p?.id), [null, 'square2', 'square2']);
    expect(result.state.board.where((c) => c != null), hasLength(2));
    expect(_legalAnchors(result.state, PieceCatalog.byId('square2'), 7), 47);
    expect(GameEngine.hasLegalMove(result.state), isTrue);
    expect(result.state.gameOver, isFalse);
    expect(state.toJson(), original);
  });

  test('I010-D004a-T antidiagonal fixture reaches a genuine terminal state', () {
    const holes = [7, 14, 21, 28, 35, 42, 49, 56, 63];
    final state = _snapshot(holes);
    final original = state.toJson();
    final square = PieceCatalog.byId('square2');
    expect(_holes(state), holes);
    expect(state.board.where((c) => c != null), hasLength(55));
    for (var n = 0; n < 8; n++) {
      expect(state.board.skip(n * 8).take(8), contains(null));
      expect(List.generate(8, (r) => state.board[r * 8 + n]), contains(null));
    }
    expect(_legalAnchors(state, PieceCatalog.byId('single'), 8), 9);
    expect(_legalAnchors(state, square, 7), 0);
    expect(GameEngine.hasLegalMove(state), isTrue);
    expect(state.gameOver, isFalse);

    final result = GameEngine.applyMove(state, _move);
    final next = result.state;
    expect(result.accepted, isTrue);
    expect(result.error, MoveError.none);
    expect(result.placedCellIndices, [63]);
    expect(result.placedColorIndex, 1);
    expect(result.clearedRows, 0);
    expect(result.clearedColumns, 0);
    expect(result.clearedCells, 0);
    expect(result.clearedRowIndices, isEmpty);
    expect(result.clearedColumnIndices, isEmpty);
    expect(result.clearedCellIndices, isEmpty);
    expect(result.scoreDelta, 5);
    expect(next.score, 104);
    expect(next.bestScore, 104);
    expect(next.combo, 0);
    expect(next.turnId, 11);
    expect(next.rngState, 12);
    expect(next.tray.map((p) => p?.id), [null, 'square2', 'square2']);
    expect(_holes(next), holes.take(8));
    expect(next.board.where((c) => c != null), hasLength(56));
    final expectedBoard = List<int?>.of(state.board)..[63] = 1;
    expect(next.board, expectedBoard);
    for (var n = 0; n < 8; n++) {
      expect(next.board.skip(n * 8).take(8).where((c) => c == null), hasLength(1));
      expect(List.generate(8, (r) => next.board[r * 8 + n])
          .where((c) => c == null), hasLength(1));
    }
    expect(_legalAnchors(next, square, 7), 0);
    expect(GameEngine.hasLegalMove(next), isFalse);
    expect(next.gameOver, isTrue);
    expect(state.toJson(), original);
    expect(GameEngine.applyMove(state, _move).state.toJson(), next.toJson());
    final rejected = GameEngine.applyMove(next, const MoveAction(
      trayIndex: 1, row: 0, col: 0, expectedTurnId: 11,
    ));
    expect(rejected.accepted, isFalse);
    expect(rejected.error, MoveError.gameOver);
    expect(identical(rejected.state, next), isTrue);
  });
}
