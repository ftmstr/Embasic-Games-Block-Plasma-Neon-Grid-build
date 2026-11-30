import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAudioBackend implements AudioOutputBackend {
  final events = <(GameFeedbackEvent, int)>[];

  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {
    events.add((event, combo));
  }
}

class _FakeHapticBackend implements HapticOutputBackend {
  final events = <GameFeedbackEvent>[];

  @override
  Future<void> trigger(GameFeedbackEvent event) async {
    events.add(event);
  }
}

void main() {
  test('GameFeedbackService routes place, lineClear, combo, invalid, and gameOver', () async {
    final audio = _FakeAudioBackend();
    final haptics = _FakeHapticBackend();
    final service = GameFeedbackService(audio: audio, haptics: haptics);

    final base = GameEngine.newGame(seed: 1);
    await service.notifyMove(MoveResult(
      state: base,
      accepted: true,
      error: MoveError.none,
      scoreDelta: 5,
    ));
    await service.notifyMove(MoveResult(
      state: GameState(
        board: base.board,
        tray: base.tray,
        score: 100,
        bestScore: 100,
        combo: 1,
        rngState: base.rngState,
        turnId: 2,
      ),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 100,
      clearedRows: 1,
    ));
    await service.notifyMove(MoveResult(
      state: GameState(
        board: base.board,
        tray: base.tray,
        score: 220,
        bestScore: 220,
        combo: 2,
        rngState: base.rngState,
        turnId: 3,
      ),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 120,
      clearedColumns: 1,
    ));
    await service.notifyMove(MoveResult(
      state: base,
      accepted: false,
      error: MoveError.overlap,
    ));
    await service.notifyMove(MoveResult(
      state: GameState(
        board: base.board,
        tray: base.tray,
        score: 220,
        bestScore: 220,
        combo: 0,
        rngState: base.rngState,
        turnId: 4,
        gameOver: true,
      ),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 5,
    ));

    expect(audio.events, [
      (GameFeedbackEvent.place, 0),
      (GameFeedbackEvent.lineClear, 1),
      (GameFeedbackEvent.combo, 2),
      (GameFeedbackEvent.invalid, 0),
      (GameFeedbackEvent.gameOver, 0),
    ]);
    expect(haptics.events, [
      GameFeedbackEvent.place,
      GameFeedbackEvent.lineClear,
      GameFeedbackEvent.combo,
      GameFeedbackEvent.invalid,
      GameFeedbackEvent.gameOver,
    ]);
  });

  test('GameFeedbackService respects soundEnabled and hapticsEnabled toggles independently', () async {
    final audio = _FakeAudioBackend();
    final haptics = _FakeHapticBackend();
    final service = GameFeedbackService(
      audio: audio,
      haptics: haptics,
      settings: const AppSettings(soundEnabled: false, hapticsEnabled: true),
    );

    final move = MoveResult(
      state: GameEngine.newGame(seed: 2),
      accepted: true,
      error: MoveError.none,
      scoreDelta: 5,
    );
    await service.notifyMove(move);
    expect(audio.events, isEmpty);
    expect(haptics.events, [GameFeedbackEvent.place]);

    service.updateSettings(const AppSettings(soundEnabled: true, hapticsEnabled: false));
    await service.notifyMove(move);
    expect(audio.events, [(GameFeedbackEvent.place, 0)]);
    expect(haptics.events, [GameFeedbackEvent.place]);
  });
}
