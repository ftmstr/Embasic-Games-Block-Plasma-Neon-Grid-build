import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/animation_director.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';
import '../ui/classic_move_durability_test.dart' as h;

const _storage = MethodChannel('com.embasicgames.block_plasma_neon_grid/storage');

class _Audio implements AudioOutputBackend {
  final events = <GameFeedbackEvent>[];
  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {
    events.add(event);
  }
}
class _Haptics implements HapticOutputBackend {
  final events = <GameFeedbackEvent>[];
  @override
  Future<void> trigger(GameFeedbackEvent event) async { events.add(event); }
}
class _Volatile {
  _Volatile(this.mode, this.settings) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_storage, (call) async {
      expect(call.method, 'appFilesDir');
      calls++;
      if (mode == 'exception') throw PlatformException(code: 'isolated-test-unavailable');
      if (mode == 'missing') throw MissingPluginException('isolated test');
      return mode == 'empty' ? '' : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_storage, null));
    feedback = GameFeedbackService(audio: audio, haptics: haptics);
  }
  final String mode;
  final AppSettings settings;
  int calls = 0;
  final audio = _Audio();
  final haptics = _Haptics();
  late final GameFeedbackService feedback;
  late final StartupSettingsFixture settingsRepo = StartupSettingsFixture(settings);
  final statsRepo = StartupStatsFixture();

  // Game repository deliberately omitted: actual AppGameStorage.open() must
  // receive the mocked platform failure. Auxiliary stores are in memory only.
  Future<void> mount(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(home: ClassicScreen(
      settingsRepository: settingsRepo, statsRepository: statsRepo,
      feedbackService: feedback, initialSettings: settings,
    )));
    await t.pumpAndSettle();
  }
  GameState current(WidgetTester t) =>
      (t.state(find.byType(ClassicScreen)) as dynamic).state as GameState;

  void notice(WidgetTester t) {
    final strings = AppStrings.of(settings.localeCode);
    expect(find.text(strings.unavailableNotice), findsOneWidget);
    expect(find.text(strings.recoveredNotice), findsNothing);
    expect(find.text(strings.saveFailedNotice), findsNothing);
    expect(find.byKey(h.pendingKey), findsNothing);
    expect(find.byKey(h.failureKey), findsNothing);
    expect(find.byKey(h.retryKey), findsNothing);
  }
  // Stage only the in-memory scenario after the real failed platform open.
  // No disk/repository fake can accidentally turn this into durable play.
  // Rebuild the same mounted screen with its existing public state member;
  // this is a scenario setup, not a claim of natural gameplay or restoration.
  Future<void> stage(WidgetTester t, GameState fixture) async {
    final mounted = t.state(find.byType(ClassicScreen));
    (mounted as dynamic).state = fixture;
    await mount(t);
    expect(identical(t.state(find.byType(ClassicScreen)), mounted), isTrue);
    h.ui(t, fixture, locale: settings.localeCode);
    expect(calls, 1);
    notice(t);
  }

  Future<void> move(WidgetTester t, int cell, {int slot = 0,
      required BoardEffectKind kind, required GameFeedbackEvent cue,
      BoardRewardKind? durableCounterfactual}) async {
    final before = current(t);
    final expected = GameEngine.applyMove(before, MoveAction(
        trayIndex: slot, row: cell ~/ 8, col: cell % 8,
        expectedTurnId: before.turnId));
    expect(expected.accepted, isTrue);
    if (durableCounterfactual != null) {
      expect(classifyBoardReward(before, expected,
          durable: true, recordShown: false), durableCounterfactual);
    }
    final oldStats = statsRepo.current;
    final blocks = expected.placedCellIndices.length;
    final lines = expected.clearedRows + expected.clearedColumns;
    var stats = oldStats.recordMove(placedCells: blocks, clearedLines: lines,
        combo: expected.state.combo, score: expected.state.score);
    if (expected.state.gameOver) {
      stats = stats.recordGameOver(score: expected.state.score);
    }
    final audioCount = audio.events.length, hapticCount = haptics.events.length;
    await h.move(t, cell, slot: slot);
    await t.pump();
    await t.pump(const Duration(milliseconds: 35));
    final effect = h.painter(t).effect!;
    expect(effect.kind, kind);
    expect(effect.reward, BoardRewardKind.none);
    expect(effect.rewardCombo, 0);
    expect(effect.particles.length, lessThanOrEqualTo(64));
    if (settings.calmEffects) expect(effect.particles, isEmpty);
    h.ui(t, expected.state, locale: settings.localeCode);
    expect(current(t).toJson(), expected.state.toJson());
    expect(current(t).turnId, before.turnId + 1);
    expect(statsRepo.current.toJson(), stats.toJson());
    expect(audio.events.skip(audioCount).toList(),
        settings.soundEnabled ? [cue] : <GameFeedbackEvent>[]);
    expect(haptics.events.skip(hapticCount).toList(),
        settings.hapticsEnabled ? [cue] : <GameFeedbackEvent>[]);
    notice(t);
    expect(calls, 1);
    debugPrint('VFX04-P06 $mode score=${before.score}->${expected.state.score} '
        'turn=${before.turnId}->${expected.state.turnId} kind=${effect.kind.name} '
        'reward=${effect.reward.name} cue=${cue.name} particles=${effect.particles.length}');
    await t.pumpAndSettle();
    expect(h.painter(t).effect!.isIdle, isTrue);
    expect(current(t).toJson(), expected.state.toJson());
    expect(statsRepo.current.toJson(), stats.toJson());
    expect(calls, 1);
    expect(t.takeException(), isNull);
  }

  Future<void> reopen(WidgetTester t) async {
    final audioCount = audio.events.length, hapticCount = haptics.events.length;
    await h.unmount(t);
    await mount(t);
    expect(calls, 2);
    final fresh = current(t);
    expect(fresh.score, 0);
    expect(fresh.bestScore, 0);
    expect(fresh.turnId, 0);
    expect(fresh.board.every((v) => v == null), isTrue);
    expect(fresh.tray.every((v) => v != null), isTrue);
    h.ui(t, fresh, locale: settings.localeCode);
    notice(t);
    expect(h.painter(t).effect!.isIdle, isTrue);
    expect(audio.events, hasLength(audioCount));
    expect(haptics.events, hasLength(hapticCount));
    debugPrint('VFX04-P06 $mode reopen score=0 best=0 turn=0 reward=idle calls=$calls');
    await h.unmount(t);
  }
}
void main() {
  for (final mode in ['null','empty','exception','missing']) {
    testWidgets('VFX04 P06 $mode natural open snap and reopen without save', (t) async {
      h.screen(t);
      final v = _Volatile(mode, AppSettings(
        localeCode: mode == 'empty' ? 'tr' : 'en',
        soundEnabled: mode != 'exception', hapticsEnabled: mode != 'missing',
        calmEffects: mode == 'empty',
      ));
      await v.mount(t);
      expect(v.calls, 1);
      final fresh = v.current(t);
      expect(fresh.score, 0);
      expect(fresh.turnId, 0);
      expect(fresh.board.every((cell) => cell == null), isTrue);
      v.notice(t);
      // Any initial catalog piece fits an empty board at 0,0.
      await v.move(t, 0, kind: BoardEffectKind.plasmaSnap, cue: GameFeedbackEvent.place);
      await v.reopen(t);
    });
  }
  testWidgets('VFX04 P06 real unavailable path suppresses record reward', (t) async {
    h.screen(t);
    final v = _Volatile('null', const AppSettings());
    await v.mount(t);
    await v.stage(t, h.lineClear());
    await v.move(t, 7, kind: BoardEffectKind.neonSweep,
        cue: GameFeedbackEvent.lineClear, durableCounterfactual: BoardRewardKind.record);
    await v.reopen(t);
  });
  testWidgets('VFX04 P06 real unavailable path suppresses combo reward', (t) async {
    h.screen(t);
    final v = _Volatile('null', const AppSettings(calmEffects: true));
    await v.mount(t);
    final row = h.lineClear();
    await v.stage(t, GameState(board: row.board, tray: row.tray,
      score: 73, bestScore: 3000, combo: 1, rngState: 9, turnId: 4));
    await v.move(t, 7, kind: BoardEffectKind.neonSweep,
        cue: GameFeedbackEvent.combo, durableCounterfactual: BoardRewardKind.combo);
    await v.reopen(t);
  });
  testWidgets('VFX04 P06 real unavailable path suppresses terminal reward', (t) async {
    h.screen(t);
    final v = _Volatile('null', const AppSettings());
    await v.mount(t);
    await v.stage(t, h.terminal());
    await v.move(t, 63, kind: BoardEffectKind.plasmaSnap,
        cue: GameFeedbackEvent.gameOver, durableCounterfactual: BoardRewardKind.overload);
    await v.reopen(t);
  });
}
