import 'dart:async';

import '../support/startup_fixtures.dart';
import '../support/compact_route_test_support.dart';

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/design/neon_board_painter.dart';
import 'package:block_plasma_neon_grid/design/tokens.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryGameRepository implements GameRepository {
  _MemoryGameRepository(this.initial);
  final GameState initial;
  final saved = <GameState>[];
  @override
  Future<LoadResult> load() async => LoadResult(LoadStatus.loaded, initial);
  @override
  Future<void> save(GameState snapshot) async => saved.add(snapshot);
  @override
  Future<void> clear() async {}
}

GameState _fixture({bool over = false, bool lastSlot = false}) => GameState(
  board: over
      ? List<int?>.filled(64, 1)
      : (List<int?>.filled(64, null)..[0] = 1),
  tray: lastSlot
      ? [PieceCatalog.byId('single'), null, null]
      : [PieceCatalog.byId('single'),
          PieceCatalog.byId('double_h'), PieceCatalog.byId('triple_v')],
  score: 73,
  bestScore: 100,
  combo: 0,
  rngState: 314159265,
  turnId: 9,
  gameOver: over,
);

void _screen(WidgetTester tester, double width, double height) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _buildClassic(WidgetTester tester,
    _MemoryGameRepository repository, {double scale = 1}) async {
  await tester.pumpWidget(MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
    child: MaterialApp(home: ClassicScreen(repository: repository,
      settingsRepository: StartupSettingsFixture(),
      statsRepository: StartupStatsFixture())),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final dims in <(double, double)>[
    (320, 640), (360, 800), (393, 873), (412, 915), (600, 960),
  ]) {
    testWidgets('UI-QA responsive Classic ${dims.$1}x${dims.$2} no overflow',
        (tester) async {
      _screen(tester, dims.$1, dims.$2);
      await _buildClassic(tester, _MemoryGameRepository(_fixture()));
      expect(tester.takeException(), isNull);
      expect(find.byType(DragTarget<int>), findsNWidgets(64));
      expect(find.byType(LongPressDraggable<int>), findsNWidgets(3));
      final board = tester.getSize(find.byType(GridView));
      expect(board.width, lessThanOrEqualTo(dims.$1 - 30));
      expect(board.height, closeTo(board.width, 0.1));
    });
  }

  for (final scale in [1.3, 2.0]) {
    testWidgets('UI-QA text scaling ${scale}x on 320x640 scrolls without overflow',
        (tester) async {
      _screen(tester, 320, 640);
      await _buildClassic(tester, _MemoryGameRepository(_fixture()), scale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('SCORE 73'), findsOneWidget);
      expect(find.byType(DragTarget<int>), findsNWidgets(64));
      expect(find.byType(LongPressDraggable<int>), findsNWidgets(3));
    });
    testWidgets('UI-QA Home at ${scale}x and 320x640 has accessible PLAY CTA',
        (tester) async {
      _screen(tester, 320, 640);
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: const MaterialApp(home: HomeScreen()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('PLAY'), findsOneWidget);
      expect(tester.getSize(find.widgetWithText(FilledButton, 'PLAY')).height,
          greaterThanOrEqualTo(48));
    });
  }

  testWidgets('UI-QA rapid repeated pause does not stack dialogs', (tester) async {
    await _buildClassic(tester, _MemoryGameRepository(_fixture()));
    await tester.tap(find.byTooltip('Pause'));
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSED'), findsOneWidget);
    expect(find.text('CONTINUE'), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSED'), findsNothing);
  });

  testWidgets('UI-QA restart is confirmed; cancel keeps score and turn', (tester) async {
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RESTART'));
    await tester.pumpAndSettle();
    expect(find.text('CONFIRM RESTART'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(find.text('SCORE 73'), findsOneWidget);
    // Pause deliberately persists a verified snapshot. Cancelling restart
    // must not alter the saved gameplay turn or score.
    expect(repo.saved, isNotEmpty);
    expect(repo.saved.every((s) => s.turnId == 9 && s.score == 73), isTrue);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RESTART'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RESTART GAME'));
    await tester.pumpAndSettle();
    expect(find.text('SCORE 0'), findsOneWidget);
    expect(find.text('BEST 100'), findsOneWidget);
    expect(repo.saved.last.score, 0);
    expect(repo.saved.last.bestScore, 100);
  });

  testWidgets('UI-QA game-over exposes retry and home without overlay overflow',
      (tester) async {
    _screen(tester, 320, 640);
    final repo = _MemoryGameRepository(_fixture(over: true));
    final original = repo.initial.toJson();
    await tester.pumpWidget(MaterialApp(home: HomeScreen(repository: repo,
      settingsRepository: StartupSettingsFixture(),
      statsRepository: StartupStatsFixture())));
    await tester.pumpAndSettle();
    final play = find.byKey(const ValueKey('home-play-button'));
    expectCompactScale(tester, play, 1);
    await revealCompactTarget(tester, play);
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    expect(find.byType(ClassicScreen), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(ClassicScreen)))!.isCurrent, isTrue);
    expect(tester.takeException(), isNull);
    expect(find.text('PLASMA OVERLOAD'), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
    expect(find.text('HOME'), findsOneWidget);
    expectCompactScale(tester, find.text('HOME'), 1);
    await revealCompactTarget(tester, find.text('RETRY'));
    await revealCompactTarget(tester, find.text('HOME'));
    await tester.tap(find.text('HOME'));
    await tester.pumpAndSettle();
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.byType(ClassicScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(HomeScreen)))!.isCurrent, isTrue);
    await revealCompactTarget(tester, play);
    expectCompactScale(tester, play, 1);
    expect(repo.initial.toJson(), original);
    expect(repo.saved.every((snapshot) => snapshot.turnId == 9 && snapshot.score == 73), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UI-QA invalid occupied drop leaves state and disk untouched',
      (tester) async {
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<int>).first));
    await tester.pump(const Duration(milliseconds: 850));
    await finger.moveTo(tester.getCenter(find.byType(DragTarget<int>).first));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('SCORE 73'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });

  testWidgets('UI-QA valid long-press drag commits exactly one turn',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<int>).first));
    await tester.pump(const Duration(milliseconds: 850));
    await finger.moveTo(tester.getCenter(find.byType(DragTarget<int>).last));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('SCORE 78'), findsOneWidget);
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.turnId, 10);
    expect(repo.saved.single.board[63], 1);
  });


  testWidgets('UI-QA Android swipe without long-press commits one legal move',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<int>).first));
    // This intentionally moves before the recognizer's long-press deadline:
    // the raw-pointer recovery must not depend on onDragStarted/onDragEnd.
    await tester.pump(const Duration(milliseconds: 50));
    await finger.moveTo(tester.getCenter(find.byType(DragTarget<int>).last));
    await tester.pump(const Duration(milliseconds: 50));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('SCORE 78'), findsOneWidget);
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.turnId, 10);
    expect(repo.saved.single.board[63], 1);
  });

  testWidgets('UI-QA raw pointer fallback rejects outside-board release',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<int>).first));
    await tester.pump(const Duration(milliseconds: 40));
    await finger.moveTo(const Offset(2, 2));
    await tester.pump(const Duration(milliseconds: 40));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('SCORE 73'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });

  testWidgets('UI-QA drag cannot double commit after 3-slot refill',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture(lastSlot: true));
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<int>).first));
    await tester.pump(const Duration(milliseconds: 850));
    await finger.moveTo(tester.getCenter(find.byType(DragTarget<int>).last));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('SCORE 78'), findsOneWidget);
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.turnId, 10);
    expect(repo.saved.single.board[63], 1);
    expect(repo.saved.single.tray.whereType<Piece>(), hasLength(3));
  });

  testWidgets('UI-QA selecting a tray slot then tapping a legal cell commits',
      (tester) async {
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    expect(repo.saved.last.score, 78);
    expect(repo.saved.last.turnId, 10);
    expect(find.text('SCORE 78'), findsOneWidget);
  });


  testWidgets('I003 board canvas keeps all 64 legal drop targets',
      (tester) async {
    _screen(tester, 320, 640);
    final repository = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repository);
    final canvas = find.byKey(const ValueKey('plasma-board-canvas'));
    expect(canvas, findsOneWidget);
    expect(find.byType(DragTarget<int>), findsNWidgets(64));
    expect(find.byKey(const ValueKey('board-tap-63')), findsOneWidget);
    final boardSize = tester.getSize(find.byType(GridView));
    expect(tester.getSize(canvas), boardSize);
    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    expect(repository.saved, hasLength(1));
    expect(repository.saved.single.board[63], 1);
    expect(repository.saved.single.score, 78);
  });

  testWidgets('I003 canvas repaints only when immutable board changes',
      (tester) async {
    _screen(tester, 393, 873);
    final repository = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repository);
    final key = find.byKey(const ValueKey('plasma-board-canvas'));
    final before = tester.widget<CustomPaint>(key).painter;
    expect(before, isNotNull);
    // Tap a legal cell; this must replace the immutable board snapshot.
    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    final after = tester.widget<CustomPaint>(key).painter;
    expect(identical(before, after), isFalse);
    expect(repository.saved.single.turnId, 10);
  });

  testWidgets('UI-QA drag preview is above pointer by 44dp', (tester) async {
    await _buildClassic(tester, _MemoryGameRepository(_fixture()));
    final drag = tester.widget<LongPressDraggable<int>>(
        find.byType(LongPressDraggable<int>).first);
    expect(drag.feedback, isA<Transform>());
    expect(drag.dragAnchorStrategy, same(pointerDragAnchorStrategy));
    expect(drag.feedbackOffset, Offset.zero);
    final transform = drag.feedback as Transform;
    final point = MatrixUtils.transformPoint(transform.transform, Offset.zero);
    expect(point.dy, -44);
  });

  testWidgets('I003-R003 simultaneous second tray pointer does not corrupt active drag',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger1 = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tray-select-0'))));
    await tester.pump(const Duration(milliseconds: 50));
    final finger2 = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tray-select-1'))));
    await tester.pump(const Duration(milliseconds: 30));
    await finger1.moveTo(tester.getCenter(find.byKey(const ValueKey('board-tap-63'))));
    await tester.pump(const Duration(milliseconds: 30));
    await finger2.up();
    await tester.pump(const Duration(milliseconds: 20));
    await finger1.up();
    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.board[63], 1);
    expect(repo.saved.single.tray[0], isNull);
    expect(repo.saved.single.tray[1], isNotNull);
  });

  testWidgets('I003-R003 long-press release without drag does not toggle tap selection',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final finger = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tray-select-0'))));
    await tester.pump(const Duration(milliseconds: 850));
    await finger.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    expect(repo.saved, isEmpty);
  });

  testWidgets('I003-R003 tray preview color matches GameEngine settled color',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final slot1Finder = find.byKey(const ValueKey('tray-select-1'));
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(of: slot1Finder, matching: find.byType(DecoratedBox)),
    );
    final expectedColor = PlasmaColors.block(
      PieceCatalog.colorIndexForPiece(PieceCatalog.byId('double_h')),
    );
    expect(
      boxes.any((b) => b.decoration is BoxDecoration &&
          (b.decoration as BoxDecoration).color == expectedColor),
      isTrue,
    );
  });

  testWidgets('I003-R003 NeonBoardPainter shouldRepaint returns false on tray-selection rebuild',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    await _buildClassic(tester, repo);
    final key = find.byKey(const ValueKey('plasma-board-canvas'));
    final before = tester.widget<CustomPaint>(key).painter! as NeonBoardPainter;
    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    final after = tester.widget<CustomPaint>(key).painter! as NeonBoardPainter;
    expect(after.shouldRepaint(before), isFalse);
  });

  testWidgets('I003-R003 deadlocked save with gameOver=false restores into PLASMA OVERLOAD',
      (tester) async {
    _screen(tester, 393, 873);
    final deadlocked = GameState(
      board: List<int?>.filled(64, 1),
      tray: [PieceCatalog.byId('single'), null, null],
      score: 40,
      bestScore: 100,
      combo: 0,
      rngState: 1,
      turnId: 5,
      gameOver: false,
    );
    final repo = _MemoryGameRepository(deadlocked);
    await _buildClassic(tester, repo);
    expect(find.text('PLASMA OVERLOAD'), findsOneWidget);
  });

  testWidgets('I004 line-clear animation settles cleanly without duplicate move commit',
      (tester) async {
    _screen(tester, 393, 873);
    final board = List<int?>.filled(64, null);
    for (var c = 0; c < 7; c++) {
      board[c] = 1;
    }
    final almostFullRow = GameState(
      board: board,
      tray: [PieceCatalog.byId('single'), PieceCatalog.byId('double_h'), null],
      score: 10,
      bestScore: 50,
      combo: 0,
      rngState: 314159265,
      turnId: 4,
    );
    final repo = _MemoryGameRepository(almostFullRow);
    await _buildClassic(tester, repo);

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final canvas = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('plasma-board-canvas')));
    final painter = canvas.painter! as NeonBoardPainter;
    expect(painter.effect, isNotNull);
    expect(painter.effect!.clearedCells, hasLength(8));

    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.turnId, 5);
    expect(repo.saved.single.score, 10 + 5 + 80 + 20);
    expect(find.text('COMBO × 1'), findsOneWidget);
  });

  testWidgets('I004 MediaQuery disableAnimations triggers ReduceMotion zero-particle mode',
      (tester) async {
    _screen(tester, 393, 873);
    final board = List<int?>.filled(64, null);
    for (var c = 0; c < 7; c++) {
      board[c] = 1;
    }
    final almostFullRow = GameState(
      board: board,
      tray: [PieceCatalog.byId('single'), null, null],
      score: 0,
      bestScore: 0,
      combo: 0,
      rngState: 77,
      turnId: 1,
    );
    final repo = _MemoryGameRepository(almostFullRow);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: ClassicScreen(repository: repo,
        settingsRepository: StartupSettingsFixture(),
        statsRepository: StartupStatsFixture())),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final canvas = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('plasma-board-canvas')));
    final painter = canvas.painter! as NeonBoardPainter;
    expect(painter.effect?.particles ?? const [], isEmpty);

    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
  });

  testWidgets('I004-R003 animating gate blocks second move until line-clear completes',
      (tester) async {
    _screen(tester, 393, 873);
    final board = List<int?>.filled(64, null);
    for (var c = 0; c < 7; c++) {
      board[c] = 1;
    }
    final almostFullRow = GameState(
      board: board,
      tray: [PieceCatalog.byId('single'), PieceCatalog.byId('single'), null],
      score: 10,
      bestScore: 50,
      combo: 0,
      rngState: 314159265,
      turnId: 4,
    );
    final repo = _MemoryGameRepository(almostFullRow);
    await _buildClassic(tester, repo);

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-7')));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey('tray-select-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.board[63], isNull);

    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tray-select-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(2));
    expect(repo.saved.last.board[63], 1);
  });

  testWidgets('I004-R003 score and combo micro-animations preserve HUD text finders',
      (tester) async {
    _screen(tester, 393, 873);
    final board = List<int?>.filled(64, null);
    for (var c = 0; c < 7; c++) {
      board[c] = 1;
    }
    final almostFullRow = GameState(
      board: board,
      tray: [PieceCatalog.byId('single'), PieceCatalog.byId('single'), null],
      score: 10,
      bestScore: 50,
      combo: 0,
      rngState: 314159265,
      turnId: 4,
    );
    final repo = _MemoryGameRepository(almostFullRow);
    await _buildClassic(tester, repo);

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-7')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('SCORE 115'), findsOneWidget);
    expect(find.text('COMBO × 1'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('SCORE 115'), findsOneWidget);
    expect(find.text('COMBO × 1'), findsOneWidget);
  });

  testWidgets('I005 sound mute toggle persists settings and suppresses audio feedback',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    final settingsRepo = _MemorySettingsRepository(const AppSettings());
    final audio = _SpyAudioBackend();
    final haptics = _SpyHapticBackend();
    final feedback = GameFeedbackService(audio: audio, haptics: haptics);

    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: repo,
        settingsRepository: settingsRepo,
        statsRepository: StartupStatsFixture(),
        feedbackService: feedback,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('classic-sound-toggle')));
    await tester.pumpAndSettle();
    expect(settingsRepo.current.soundEnabled, isFalse);

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-63')));
    await tester.pumpAndSettle();
    expect(audio.events, isEmpty);
    expect(haptics.events, [GameFeedbackEvent.place]);
  });

  testWidgets('I005 calmEffects enables zero-particle animation mode without OS flag',
      (tester) async {
    _screen(tester, 393, 873);
    final board = List<int?>.filled(64, null);
    for (var c = 0; c < 7; c++) {
      board[c] = 1;
    }
    final almostFullRow = GameState(
      board: board,
      tray: [PieceCatalog.byId('single'), null, null],
      score: 0,
      bestScore: 0,
      combo: 0,
      rngState: 77,
      turnId: 1,
    );
    final repo = _MemoryGameRepository(almostFullRow);
    final settingsRepo = _MemorySettingsRepository(
      const AppSettings(calmEffects: true),
    );

    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: repo,
        settingsRepository: settingsRepo,
        statsRepository: StartupStatsFixture(),
        feedbackService: GameFeedbackService(
          audio: _SpyAudioBackend(),
          haptics: _SpyHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tray-select-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('board-tap-7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final canvas = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('plasma-board-canvas')));
    final painter = canvas.painter! as NeonBoardPainter;
    expect(painter.effect?.particles ?? const [], isEmpty);

    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
  });

  testWidgets('I005 pause dialog exposes sound, haptics, and calm effects toggles',
      (tester) async {
    _screen(tester, 320, 640);
    final repo = _MemoryGameRepository(_fixture());
    final settingsRepo = _MemorySettingsRepository(const AppSettings());
    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: repo,
        settingsRepository: settingsRepo,
        statsRepository: StartupStatsFixture(),
        feedbackService: GameFeedbackService(
          audio: _SpyAudioBackend(),
          haptics: _SpyHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('SOUND'), findsOneWidget);
    expect(find.text('HAPTICS'), findsOneWidget);
    expect(find.text('CALM EFFECTS'), findsOneWidget);

    await tester.tap(find.text('HAPTICS'));
    await tester.pumpAndSettle();
    expect(settingsRepo.current.hapticsEnabled, isFalse);

    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.byType(DragTarget<int>), findsNWidgets(64));
  });

  testWidgets('I005-R003 delayed settings restore does not overwrite earlier user mute toggle',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    final delayedLoad = Completer<AppSettings>();
    final settingsRepo = _DelayedSettingsRepository(delayedLoad.future);
    final audio = _SpyAudioBackend();
    final feedback = GameFeedbackService(
      audio: audio,
      haptics: _SpyHapticBackend(),
    );

    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: repo,
        settingsRepository: settingsRepo,
        statsRepository: StartupStatsFixture(),
        feedbackService: feedback,
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('classic-sound-toggle')));
    await tester.pump();
    expect(feedback.settings.soundEnabled, isFalse);

    delayedLoad.complete(const AppSettings(soundEnabled: true));
    await tester.pumpAndSettle();
    expect(feedback.settings.soundEnabled, isFalse);
    expect(settingsRepo.lastSaved?.soundEnabled, isFalse);
  });
  testWidgets('I006 HomeScreen shows saved run summary and lets user start a fresh game',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _FreshRunRepository(_fixture());
    final original = repo.initial.toJson();
    await tester.pumpWidget(BlockPlasmaApp(
      repository: repo,
      settingsRepository: _MemorySettingsRepository(const AppSettings()),
      statsRepository: StartupStatsFixture(),
      feedbackService: GameFeedbackService(
        audio: _SpyAudioBackend(),
        haptics: _SpyHapticBackend(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-continue-card')), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-new-game-button')), findsOneWidget);

    expect(repo.initial.score, 73);
    expect(repo.initial.bestScore, 100);
    expect(repo.initial.turnId, 9);
    expect(repo.initial.board[0], 1);
    expect(repo.loaded, isNotEmpty);
    expect(repo.loaded.last.state!.toJson(), original);
    expect(repo.saved, isEmpty);
    expect(find.byKey(const ValueKey('home-new-game-button')).hitTestable(),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-new-game-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-confirm-new-game')), findsOneWidget);

    expect(repo.saved, isEmpty);
    expect(repo.current!.toJson(), original);
    expect(find.byKey(const ValueKey('home-confirm-new-game')).hitTestable(),
        findsOneWidget);
    final eventBoundary = repo.events.length;
    final loadBoundary = repo.loaded.length;
    await tester.tap(find.byKey(const ValueKey('home-confirm-new-game')));
    await tester.pumpAndSettle();
    expect(find.text('SCORE 0'), findsOneWidget);
    expect(find.text('BEST 100'), findsOneWidget);
    expect(find.text('SCORE 73'), findsNothing);
    expect(find.byType(ClassicScreen), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(ClassicScreen)))!.isCurrent,
        isTrue);
    expect(repo.saved, hasLength(1));
    final fresh = repo.saved.single;
    expect(fresh.score, 0);
    expect(fresh.bestScore, 100);
    expect(fresh.turnId, 0);
    expect(fresh.combo, 0);
    expect(fresh.board, List<int?>.filled(64, null));
    expect(fresh.tray, hasLength(3));
    expect(fresh.tray.whereType<Piece>(), hasLength(3));
    expect(fresh.tray.every((piece) => piece != null &&
        piece.isValid && PieceCatalog.all.any((p) => p.id == piece.id)), isTrue);
    expect(fresh.gameOver, isFalse);
    expect(GameEngine.hasLegalMove(fresh), isTrue);
    expect(fresh.rngState, inInclusiveRange(0, 0xffffffff));
    expect(repo.events.skip(eventBoundary), ['save', 'load']);
    final actualLoads = repo.loaded.skip(loadBoundary).toList();
    expect(actualLoads, hasLength(1));
    expect(actualLoads.single.status, LoadStatus.loaded);
    expect(actualLoads.single.state!.toJson(), fresh.toJson());
    expect(repo.current!.toJson(), fresh.toJson());
    expect(repo.initial.toJson(), original);
    expect(tester.takeException(), isNull);
  });

  testWidgets('I006 BlockPlasmaApp switching language to TR updates Home and Classic screens',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    final settingsRepo = _MemorySettingsRepository(const AppSettings());
    await tester.pumpWidget(BlockPlasmaApp(
      repository: repo,
      settingsRepository: settingsRepo,
      feedbackService: GameFeedbackService(
        audio: _SpyAudioBackend(),
        haptics: _SpyHapticBackend(),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('lang-tr')));
    await tester.pumpAndSettle();
    expect(settingsRepo.current.localeCode, 'tr');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('OYNA'), findsOneWidget);
    expect(find.text('AYARLAR'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();
    expect(find.text('SKOR 73'), findsOneWidget);
    expect(find.text('EN İYİ 100'), findsOneWidget);
  });

  testWidgets('I006 HomeScreen responsive layout with active saved run on 320x640 2.0x text',
      (tester) async {
    _screen(tester, 320, 640);
    final repo = _MemoryGameRepository(_fixture());
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: BlockPlasmaApp(
        repository: repo,
        settingsRepository: _MemorySettingsRepository(const AppSettings()),
        feedbackService: GameFeedbackService(
          audio: _SpyAudioBackend(),
          haptics: _SpyHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-settings-button')), findsOneWidget);
  });

  testWidgets('I006-R003 single settings save & early PLAY sync from BlockPlasmaApp',
      (tester) async {
    _screen(tester, 393, 873);
    final repo = _MemoryGameRepository(_fixture());
    final delayedLoad = Completer<AppSettings>();
    final countingRepo = _DelayedSettingsRepository(delayedLoad.future);
    await tester.pumpWidget(BlockPlasmaApp(
      repository: repo,
      settingsRepository: countingRepo,
      feedbackService: GameFeedbackService(
        audio: _SpyAudioBackend(),
        haptics: _SpyHapticBackend(),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();
    expect(find.text('SCORE 73'), findsOneWidget);

    delayedLoad.complete(const AppSettings(localeCode: 'tr', soundEnabled: true));
    await tester.pumpAndSettle();
    expect(find.text('SKOR 73'), findsOneWidget);
    expect(find.text('EN İYİ 100'), findsOneWidget);

    await tester.tap(find.byTooltip('Duraklat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pause-language-toggle')));
    await tester.pumpAndSettle();
    expect(countingRepo.saveCalls, 1);

    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('classic-sound-toggle')));
    await tester.pumpAndSettle();
    expect(countingRepo.saveCalls, 2);
  });

  testWidgets('I006-R003 Home HOW TO PLAY dialog renders close action cleanly',
      (tester) async {
    _screen(tester, 393, 873);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-how-to-play-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-how-to-play-close')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-how-to-play-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-how-to-play-close')), findsNothing);
  });

  testWidgets('I006-R003 TR Confirm Restart dialog scrollable without overflow at 320x640 2.0x',
      (tester) async {
    _screen(tester, 320, 640);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: MaterialApp(
        home: ClassicScreen(
          repository: _MemoryGameRepository(_fixture()),
          initialSettings: const AppSettings(localeCode: 'tr'),
          settingsRepository: StartupSettingsFixture(),
          statsRepository: StartupStatsFixture(),
          feedbackService: GameFeedbackService(
            audio: _SpyAudioBackend(),
            haptics: _SpyHapticBackend(),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Duraklat'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final restartBtn = find.text('YENİDEN BAŞLAT');
    await tester.ensureVisible(restartBtn);
    await tester.tap(restartBtn);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('YENİDEN BAŞLATILSIN MI?'), findsOneWidget);

    await tester.tap(find.text('İPTAL'));
    await tester.pumpAndSettle();
    expect(find.text('SKOR 73'), findsOneWidget);
  });

  testWidgets('I006-R003 TR Home saved run at 320x640 2.0x and reactive storageNotice',
      (tester) async {
    _screen(tester, 320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = _RecordingRecoveryRepository(_fixture());
    final original = repo.initial.toJson();
    await tester.pumpWidget(BlockPlasmaApp(
      repository: repo,
      settingsRepository: _MemorySettingsRepository(const AppSettings(localeCode: 'tr')),
      feedbackService: GameFeedbackService(
        audio: _SpyAudioBackend(),
        haptics: _SpyHapticBackend(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('home-continue-card')), findsOneWidget);
    expect(find.text('OYNA'), findsOneWidget);
    expect(find.text('YENİ OYUN'), findsOneWidget);

    final play = find.byKey(const ValueKey('home-play-button'));
    expectCompactScale(tester, play, 2);
    await revealCompactTarget(tester, play);
    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();
    expect(find.byType(ClassicScreen), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(ClassicScreen)))!.isCurrent, isTrue);
    expect(tester.takeException(), isNull);
    expect(find.text('Önceki oyun yedekten kurtarıldı'), findsOneWidget);
    final trNotice = find.text('Önceki oyun yedekten kurtarıldı');
    expectCompactScale(tester, trNotice, 2);
    await revealCompactTarget(tester, trNotice);
    expect(find.text('SKOR 73'), findsOneWidget);
    expect(find.text('EN İYİ 100'), findsOneWidget);

    expect(find.byTooltip('Duraklat').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Duraklat'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('pause-language-toggle'));
    expectCompactScale(tester, toggle, 2);
    await revealCompactTarget(tester, toggle);
    await tester.tap(find.byKey(const ValueKey('pause-language-toggle')));
    await tester.pumpAndSettle();
    final resume = find.text('CONTINUE');
    expectCompactScale(tester, resume, 2);
    await revealCompactTarget(tester, resume);
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.text('Previous game recovered from backup'), findsOneWidget);
    final enNotice = find.text('Previous game recovered from backup');
    expectCompactScale(tester, enNotice, 2);
    await revealCompactTarget(tester, enNotice);
    expect(find.text('SCORE 73'), findsOneWidget);
    expect(find.text('BEST 100'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(ClassicScreen), findsOneWidget);
    expect(find.byTooltip('Pause').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    await revealCompactTarget(tester, find.text('CONTINUE'));
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(repo.saved.length, greaterThanOrEqualTo(2));
    for (final saved in repo.saved) {
      expect(saved.toJson(), original);
    }
    expect(repo.initial.toJson(), original);
    expect(find.text('Previous game recovered from backup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

// F044 only: a successful save is observable on the next actual app load.
class _FreshRunRepository implements GameRepository {
  _FreshRunRepository(this.initial) : current = initial;

  final GameState initial;
  GameState? current;
  final saved = <GameState>[];
  final loaded = <LoadResult>[];
  final events = <String>[];

  @override
  Future<LoadResult> load() async {
    final snapshot = current;
    final result = snapshot == null
        ? const LoadResult(LoadStatus.empty)
        : LoadResult(LoadStatus.loaded, snapshot);
    loaded.add(result);
    events.add('load');
    return result;
  }

  @override
  Future<void> save(GameState snapshot) async {
    current = snapshot;
    saved.add(snapshot);
    events.add('save');
  }

  @override
  Future<void> clear() async {
    current = null;
    events.add('clear');
  }
}

class _RecordingRecoveryRepository extends _StatusGameRepository {
  _RecordingRecoveryRepository(GameState initial)
      : super(LoadStatus.recovered, initial);
  final saved = <GameState>[];
  @override
  Future<void> save(GameState snapshot) async => saved.add(snapshot);
}

class _StatusGameRepository implements GameRepository {
  _StatusGameRepository(this.status, this.initial);
  final LoadStatus status;
  final GameState initial;
  @override
  Future<LoadResult> load() async => LoadResult(status, initial);
  @override
  Future<void> save(GameState snapshot) async {}
  @override
  Future<void> clear() async {}
}


class _MemorySettingsRepository implements SettingsRepository {
  _MemorySettingsRepository(this.current);
  AppSettings current;

  @override
  Future<AppSettings> load() async => current;

  @override
  Future<void> save(AppSettings settings) async {
    current = settings;
  }

  @override
  Future<void> clear() async {
    current = const AppSettings();
  }
}

class _DelayedSettingsRepository implements SettingsRepository {
  _DelayedSettingsRepository(this.futureLoad);
  final Future<AppSettings> futureLoad;
  AppSettings? lastSaved;
  int saveCalls = 0;

  @override
  Future<AppSettings> load() => futureLoad;

  @override
  Future<void> save(AppSettings settings) async {
    saveCalls++;
    lastSaved = settings;
  }

  @override
  Future<void> clear() async {}
}

class _SpyAudioBackend implements AudioOutputBackend {
  final events = <(GameFeedbackEvent, int)>[];

  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {
    events.add((event, combo));
  }
}

class _SpyHapticBackend implements HapticOutputBackend {
  final events = <GameFeedbackEvent>[];

  @override
  Future<void> trigger(GameFeedbackEvent event) async {
    events.add(event);
  }
}
