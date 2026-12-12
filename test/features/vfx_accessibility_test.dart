import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/animation_director.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';
import '../ui/classic_move_durability_test.dart' as h;

const _fullScreen = ValueKey('vfx04-full-screen');
final _capture = Platform.environment['BP_VFX_ACCESS_CAPTURE'] == '1';

GameState _single({required int score, required int best}) => GameState(
  board: List<int?>.filled(64, null)..[0] = 1,
  tray: ['single','double_h','triple_v'].map(PieceCatalog.byId).toList(),
  score: score, bestScore: best, combo: 0, rngState: 12, turnId: 9,
);

Future<void> _mount(WidgetTester t, h.Harness game,
    ValueNotifier<bool> os, ValueNotifier<AppSettings> settings,
    {double scale = 1}) async {
  await t.pumpWidget(MaterialApp(
    builder: (context, child) => ValueListenableBuilder<bool>(
      valueListenable: os,
      builder: (context, reduce, _) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
        child: RepaintBoundary(key: _fullScreen, child: child!),
      ),
    ),
    home: ClassicScreen(repository: game.repo,
      settingsRepository: StartupSettingsFixture(settings.value),
      statsRepository: game.stats, feedbackService: game.feedback,
      initialSettings: settings.value, settingsListenable: settings),
  ));
  await t.pumpAndSettle();
}

Future<void> _frame(WidgetTester t, String name) async {
  if (!_capture) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_fullScreen));
  expect(boundary.debugNeedsPaint, isFalse);
  final image = boundary.toImageSync(pixelRatio: 1);
  try {
    await t.runAsync(() async {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      Directory('vfx-access-frames').createSync(recursive: true);
      File('vfx-access-frames/$name.png').writeAsBytesSync(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
    });
  } finally {
    image.dispose();
  }
}

void main() {
  for (final channel in ['os','calm']) {
    testWidgets('VFX04 T16 $channel enabled mid-effect stops motion next frame', (t) async {
      h.screen(t);
      final game = h.Harness(h.lineClear());
      final os = ValueNotifier(false);
      final settings = ValueNotifier(const AppSettings());
      await _mount(t, game, os, settings);
      await h.move(t, 7);
      await t.pump();
      await t.pump(const Duration(milliseconds: 110));
      final before = h.painter(t).effect!;
      expect(before.isIdle, isFalse);
      expect(before.reduceMotion, isFalse);
      expect(before.particles, isNotEmpty);
      await _frame(t, '$channel-before-110ms');
      if (channel == 'os') {
        os.value = true;
      } else {
        settings.value = settings.value.copyWith(calmEffects: true);
      }
      await t.pump();
      final next = h.painter(t).effect!;
      expect(next.particles, isEmpty, reason: 'no moving particles after enabling reduced motion');
      expect(next.isIdle || next.reduceMotion, isTrue);
      await _frame(t, '$channel-reduced-next-frame');
      // Turning reduction off cannot restart a canceled event.
      os.value = false;
      settings.value = settings.value.copyWith(calmEffects: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      expect(h.painter(t).effect!.isIdle, isTrue);
      await _frame(t, '$channel-settled');
      h.committed(t, game, game.candidate(7), cue: GameFeedbackEvent.lineClear);
      await h.unmount(t);
      os.dispose();
      settings.dispose();
    });
  }

  for (final channel in ['os','calm','captured']) {
    testWidgets('VFX04 T07 ACK preserves reduction $channel', (t) async {
      h.screen(t);
      final game = h.Harness(h.lineClear());
      game.repo.fault = h.Fault.delayed;
      game.repo.gate = Completer<void>();
      final os = ValueNotifier(channel == 'captured');
      final settings = ValueNotifier(const AppSettings());
      await _mount(t, game, os, settings);
      await h.move(t, 7);
      h.uncommitted(t, game);
      if (channel == 'calm') {
        settings.value = settings.value.copyWith(calmEffects: true);
      } else {
        os.value = channel == 'os';
      }
      await t.pump();
      h.uncommitted(t, game);
      game.repo.gate!.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 45));
      final effect = h.painter(t).effect!;
      expect(effect.isIdle, isFalse);
      expect(effect.reduceMotion, isTrue);
      expect(effect.particles, isEmpty);
      expect(effect.reward, BoardRewardKind.record);
      await t.pump(const Duration(milliseconds: 45));
      expect(h.painter(t).effect!.isIdle, isTrue);
      h.committed(t, game, game.candidate(7), cue: GameFeedbackEvent.lineClear);
      await h.unmount(t);
      os.dispose();
      settings.dispose();
    });
  }

  test('VFX04 volatile classifier never emits any special reward', () {
    final fixtures = [
      (h.lineClear(), 7),
      (h.terminal(), 63),
      (GameState(board: h.lineClear().board, tray: h.lineClear().tray,
        score: 73, bestScore: 3000, combo: 1, rngState: 9, turnId: 4), 7),
    ];
    for (final (s, cell) in fixtures) {
      final result = GameEngine.applyMove(s, MoveAction(trayIndex: 0,
          row: cell ~/ 8, col: cell % 8, expectedTurnId: s.turnId));
      expect(result.accepted, isTrue);
      expect(classifyBoardReward(s, result, durable: false, recordShown: false),
          BoardRewardKind.none);
      expect(classifyBoardReward(s, result, durable: true, recordShown: false),
          isNot(BoardRewardKind.none));
    }
  });

  test('VFX04 actual record threshold boundaries and route latch', () {
    for (final (score,best,expected) in [
      (94,98,BoardRewardKind.none), // 99 below minimum
      (95,99,BoardRewardKind.record), // 100 crosses BEST
      (95,100,BoardRewardKind.none), // tie
      (95,101,BoardRewardKind.none), // below BEST
      (100,100,BoardRewardKind.record), // 105 crosses BEST
    ]) {
      final s = _single(score: score, best: best);
      final result = GameEngine.applyMove(s, MoveAction(trayIndex: 0,
          row: 7,col: 7,expectedTurnId: s.turnId));
      expect(result.accepted, isTrue);
      expect(result.state.score, score + 5);
      expect(classifyBoardReward(s, result, durable: true, recordShown: false),
          expected);
      expect(classifyBoardReward(s, result, durable: true, recordShown: true),
          BoardRewardKind.none);
    }
    // A valid zero-BEST snapshot must also have score zero. A real line
    // clear crosses 100 but is not a prior-record celebration.
    final zero = GameState(board: h.lineClear().board,
        tray: h.lineClear().tray, score: 0, bestScore: 0, combo: 0,
        rngState: 9, turnId: 4);
    final first = GameEngine.applyMove(zero, const MoveAction(
        trayIndex: 0, row: 0, col: 7, expectedTurnId: 4));
    expect(first.accepted, isTrue);
    expect(first.state.score, 105);
    expect(first.state.bestScore, 105);
    expect(classifyBoardReward(zero, first, durable: true, recordShown: false),
        BoardRewardKind.none);
    expect(classifyBoardReward(zero, first, durable: true, recordShown: true),
        BoardRewardKind.none);
    final s = _single(score: 95, best: 99);
    final rejected = GameEngine.applyMove(s, MoveAction(trayIndex: 0,
        row: 0,col: 0,expectedTurnId: s.turnId));
    expect(rejected.accepted, isFalse);
    expect(classifyBoardReward(s, rejected, durable: true, recordShown: false),
        BoardRewardKind.none);
  });

  testWidgets('VFX04 T12 lifecycle cancels active reward without replay', (t) async {
    h.screen(t);
    final game = h.Harness(h.lineClear());
    await h.mount(t, game);
    await h.move(t, 7);
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    expect(h.painter(t).effect!.reward, BoardRewardKind.record);
    final saved = game.disk.toJson();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(h.painter(t).effect!.isIdle, isTrue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(h.painter(t).effect!.isIdle, isTrue);
    expect(game.disk.toJson(), saved);
    expect(game.audio, [GameFeedbackEvent.lineClear]);
    expect(game.haptics, game.audio);
    await h.unmount(t);
  });

  testWidgets('VFX04 T21 fixed reward timeline immutable and repeatable', (t) async {
    final s = h.lineClear();
    final r = GameEngine.applyMove(s, const MoveAction(trayIndex: 0,
        row: 0,col: 7,expectedTurnId: 4));
    final d = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(d.dispose);
    final before = s.toJson(), after = r.state.toJson();
    for (var i = 0; i < 3; i++) {
      d.trigger(r, reduceMotion: false,reward: BoardRewardKind.record);
      final particles = d.effect.particles;
      await t.pump();
      await t.pump(const Duration(milliseconds: 165));
      expect(d.effect.progress, closeTo(.5,.0001));
      expect(d.effect.reward, BoardRewardKind.record);
      expect(identical(d.effect.particles, particles), isTrue);
      expect(particles.length, lessThanOrEqualTo(64));
      await t.pump(const Duration(milliseconds: 165));
      expect(d.effect, BoardEffectState.idle);
    }
    expect(s.toJson(), before);
    expect(r.state.toJson(), after);
  });

  for (final locale in ['en','tr']) {
    for (final (width,height) in [(320,640),(360,800),(393,873),(412,915)]) {
      for (final scale in [1.0,1.3,2.0]) {
        testWidgets('VFX04 T19 $locale ${width}x$height font$scale', (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = Size(width.toDouble(),height.toDouble());
          addTearDown(t.view.resetDevicePixelRatio);
          addTearDown(t.view.resetPhysicalSize);
          final game = h.Harness(h.lineClear());
          final os = ValueNotifier(false);
          final settings = ValueNotifier(AppSettings(localeCode:locale,calmEffects:true));
          await _mount(t,game,os,settings,scale:scale);
          final strings = AppStrings.of(locale);
          final score = find.text(strings.scoreLabel(73));
          expect(score, findsOneWidget);
          expect(MediaQuery.textScalerOf(t.element(score)).scale(10),closeTo(10*scale,.01));
          expect(find.byType(DragTarget<int>),findsNWidgets(64));
          final board = t.getSize(find.byType(GridView));
          expect(board.width,lessThanOrEqualTo(width-32));
          expect(board.height,closeTo(board.width,.1));
          expect(t.getSize(find.byKey(const ValueKey('classic-sound-toggle'))).height,
              greaterThanOrEqualTo(48));
          expect(t.takeException(),isNull);
          await h.move(t,7);
          await t.pump();
          await t.pump(const Duration(milliseconds:45));
          expect(h.painter(t).effect!.reduceMotion,isTrue);
          expect(h.painter(t).effect!.particles,isEmpty);
          expect(find.text(strings.scoreLabel(178)),findsOneWidget);
          if (scale == 2.0) await _frame(t,'$locale-${width}x$height-font2-045ms');
          await t.pumpAndSettle();
          expect(h.painter(t).effect!.isIdle,isTrue);
          h.ui(t,game.candidate(7).state,locale:locale);
          expect(game.repo.commits,hasLength(1));
          expect(t.takeException(),isNull);
          await h.unmount(t);
          os.dispose();
          settings.dispose();
        });
      }
    }
  }
}
