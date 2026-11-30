import 'dart:async';

import '../support/startup_fixtures.dart';
import '../support/compact_route_test_support.dart';

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/data/player_stats.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/features/settings/settings_screen.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _screen(WidgetTester tester, double width, double height) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

GameState _nearClearState() {
  final board = List<int?>.filled(64, null);
  for (var col = 0; col < 7; col++) {
    board[col] = 1;
  }
  return GameState(
    board: board,
    tray: [
      PieceCatalog.byId('single'),
      PieceCatalog.byId('single'),
      PieceCatalog.byId('single'),
    ],
    score: 73,
    bestScore: 95,
    combo: 0,
    rngState: 9,
    turnId: 4,
    gameOver: false,
  );
}

GameState _gameOverNextMoveState() {
  // Keep one antidiagonal gap in every row and column, plus the target.
  // The last single at (7, 7) clears no lines; neither square2 can fit.
  final board = List<int?>.filled(64, 2);
  for (final index in [7, 14, 21, 28, 35, 42, 49, 56, 63]) {
    board[index] = null;
  }
  return GameState(
    board: board,
    tray: [
      PieceCatalog.byId('single'),
      PieceCatalog.byId('square2'),
      PieceCatalog.byId('square2'),
    ],
    score: 99,
    bestScore: 99,
    combo: 2,
    rngState: 12,
    turnId: 10,
    gameOver: false,
  );
}

void main() {
  testWidgets('HomeScreen opens Stats & Badges dialog without overflow at 320x640 2.0x in EN and TR',
      (tester) async {
    _screen(tester, 320, 640);
    final statsRepo = _MemoryStatsRepository(const PlayerStats(
      gamesPlayed: 5,
      totalLinesCleared: 14,
      totalBlocksPlaced: 62,
      highestCombo: 3,
      bestScore: 240,
      unlockedBadges: ['first_clear', 'combo_streak_3', 'century_100'],
    ));
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: BlockPlasmaApp(
        repository: _MemoryGameRepository(_nearClearState()),
        settingsRepository: _MemorySettingsRepository(const AppSettings(localeCode: 'tr')),
        statsRepository: statsRepo,
        feedbackService: GameFeedbackService(
          audio: _NoopAudioBackend(),
          haptics: _NoopHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('home-stats-button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(AppStrings.of('tr').statsTitle), findsOneWidget);
    expect(find.text('240'), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-first_clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-neon_500')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stats-dialog-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-dialog-close')), findsNothing);
  });

  testWidgets('ClassicScreen updates StatsRepository on accepted moves and records game over once',
      (tester) async {
    _screen(tester, 393, 873);
    final gameRepo = _MemoryGameRepository(_nearClearState());
    final statsRepo = _MemoryStatsRepository(const PlayerStats());
    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: gameRepo,
        settingsRepository: StartupSettingsFixture(),
        statsRepository: statsRepo,
        feedbackService: GameFeedbackService(
          audio: _NoopAudioBackend(),
          haptics: _NoopHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Tray slot 1'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Drop cell row 1 column 8'));
    await tester.pumpAndSettle();

    expect(statsRepo.current.totalBlocksPlaced, 1);
    expect(statsRepo.current.totalLinesCleared, 1);
    expect(statsRepo.current.highestCombo, 1);
    expect(statsRepo.current.unlockedBadges, contains('first_clear'));
    expect(statsRepo.current.gamesPlayed, 0);

    final firstState = tester.state<State<ClassicScreen>>(find.byType(ClassicScreen));
    final firstSnapshot = gameRepo.state!.toJson();
    final firstStats = statsRepo.current.toJson();
    final firstLoads = gameRepo.loadCalls;
    final firstSaves = gameRepo.saveCalls;
    final firstStatsSaves = statsRepo.saveCalls;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(firstState.mounted, isFalse);
    expect(find.byType(ClassicScreen), findsNothing);
    expect(find.byType(Navigator), findsNothing);

    final endRepo = _MemoryGameRepository(_gameOverNextMoveState());
    final endStatsRepo = _MemoryStatsRepository(const PlayerStats());
    expect(endRepo.loadCalls, 0);
    expect(endStatsRepo.loadCalls, 0);
    await tester.pumpWidget(MaterialApp(
      home: ClassicScreen(
        repository: endRepo,
        settingsRepository: StartupSettingsFixture(),
        statsRepository: endStatsRepo,
        feedbackService: GameFeedbackService(
          audio: _NoopAudioBackend(),
          haptics: _NoopHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final endState = tester.state<State<ClassicScreen>>(find.byType(ClassicScreen));
    expect(identical(firstState, endState), isFalse);
    expect(endState.mounted, isTrue);
    expect(endRepo.loadCalls, 1);
    expect(endStatsRepo.loadCalls, 1);
    expect(endRepo.saveCalls, 0);
    expect(endRepo.state!.turnId, 10);
    expect(endRepo.state!.rngState, 12);
    expect(find.text('SCORE 99'), findsOneWidget);
    expect(find.text('BEST 99'), findsOneWidget);
    expect(find.bySemanticsLabel('Tray slot 1').hitTestable(), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Tray slot 1'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Drop cell row 8 column 8'));
    await tester.pumpAndSettle();

    expect(endRepo.state!.score, 104);
    expect(endRepo.state!.turnId, 11);
    expect(endRepo.state!.rngState, 12);
    expect(endRepo.state!.gameOver, isTrue);
    expect(endRepo.saveCalls, 1);
    expect(find.text('SCORE 104'), findsOneWidget);
    expect(endStatsRepo.current.totalBlocksPlaced, 1);
    expect(endStatsRepo.current.totalLinesCleared, 0);
    expect(endStatsRepo.current.gamesPlayed, 1);
    expect(endStatsRepo.current.bestScore, greaterThanOrEqualTo(100));
    expect(endStatsRepo.current.unlockedBadges, contains('century_100'));
    expect(find.text(AppStrings.of('en').gameOverTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('gameover-badges-summary')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(endStatsRepo.current.gamesPlayed, 1);
    expect(endStatsRepo.saveCalls, 1);
    expect(gameRepo.state!.toJson(), firstSnapshot);
    expect(statsRepo.current.toJson(), firstStats);
    expect(gameRepo.loadCalls, firstLoads);
    expect(gameRepo.saveCalls, firstSaves);
    expect(statsRepo.saveCalls, firstStatsSaves);
  });

  testWidgets('SettingsScreen Clear Local Data confirms and resets game, stats, and settings',
      (tester) async {
    _screen(tester, 320, 640);
    final gameRepo = _MemoryGameRepository(_nearClearState());
    final settingsRepo = _MemorySettingsRepository(
      const AppSettings(localeCode: 'tr', soundEnabled: false, calmEffects: true),
    );
    final statsRepo = _MemoryStatsRepository(const PlayerStats(
      gamesPlayed: 3,
      totalLinesCleared: 10,
      bestScore: 250,
      unlockedBadges: ['first_clear', 'century_100'],
    ));

    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: BlockPlasmaApp(
        repository: gameRepo,
        settingsRepository: settingsRepo,
        statsRepository: statsRepo,
        feedbackService: GameFeedbackService(
          audio: _NoopAudioBackend(),
          haptics: _NoopHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-continue-card')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();

    final clearTile = find.byKey(const ValueKey('settings-clear-data'));
    final settingsList = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(ListView),
    );
    final scrollable = find.descendant(
      of: settingsList,
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    await tester.scrollUntilVisible(
      clearTile, 160, scrollable: scrollable, maxScrolls: 20,
    );
    await tester.pumpAndSettle();
    expect(clearTile.hitTestable(), findsOneWidget);
    await tester.tap(clearTile);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(gameRepo.clearCalls, 0);
    expect(find.byKey(const ValueKey('settings-confirm-clear-data')).hitTestable(),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-confirm-clear-data')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);

    expect(gameRepo.clearCalls, 1);
    expect(statsRepo.current, const PlayerStats());
    expect(settingsRepo.current, const AppSettings());
    expect(find.text(AppStrings.of('en').settingsTitle), findsOneWidget);
    expect(find.text(AppStrings.of('en').dataClearedNotice), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-continue-card')), findsNothing);
  });

  testWidgets('SettingsScreen shows error notice when Clear Local Data fails',
      (tester) async {
    _screen(tester, 393, 873);
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(
        settings: const AppSettings(),
        onSettingsChanged: (_) {},
        onClearAllData: () async => false,
      ),
    ));
    await tester.pumpAndSettle();

    final clearTile = find.byKey(const ValueKey('settings-clear-data'));
    await tester.ensureVisible(clearTile);
    await tester.tap(clearTile);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-confirm-clear-data')));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.of('en').clearDataFailedNotice), findsOneWidget);
  });

  testWidgets('SettingsScreen View Stats opens stats dialog directly',
      (tester) async {
    _screen(tester, 393, 873);
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(
        settings: const AppSettings(),
        onSettingsChanged: (_) {},
        stats: const PlayerStats(bestScore: 315, unlockedBadges: ['first_clear', 'century_100']),
      ),
    ));
    await tester.pumpAndSettle();

    final statsTile = find.byKey(const ValueKey('settings-view-stats'));
    await tester.ensureVisible(statsTile);
    await tester.tap(statsTile);
    await tester.pumpAndSettle();

    expect(find.text('315'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stats-dialog-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stats-dialog-close')), findsNothing);
  });

  testWidgets('HomeScreen STATS text button opens stats dialog and ClassicScreen restart clears run badges',
      (tester) async {
    _screen(tester, 393, 873);
    final statsRepo = _MemoryStatsRepository(const PlayerStats(bestScore: 150));
    await tester.pumpWidget(BlockPlasmaApp(
      repository: _MemoryGameRepository(_gameOverNextMoveState()),
      settingsRepository: _MemorySettingsRepository(const AppSettings()),
      statsRepository: statsRepo,
      feedbackService: GameFeedbackService(
        audio: _NoopAudioBackend(),
        haptics: _NoopHapticBackend(),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-stats-text-button')));
    await tester.pumpAndSettle();
    expect(find.text('150'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stats-dialog-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Tray slot 1'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Drop cell row 8 column 8'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('gameover-badges-summary')), findsOneWidget);
    await tester.tap(find.text(AppStrings.of('en').playAgainLabel));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gameover-badges-summary')), findsNothing);
  });

  testWidgets('I007-R003 delayed stats load merges early Classic move without losing lifetime stats',
      (tester) async {
    _screen(tester, 393, 873);
    final delayedStats = Completer<PlayerStats>();
    final statsRepo = _DelayedStatsRepository(delayedStats.future);
    await tester.pumpWidget(BlockPlasmaApp(
      repository: _MemoryGameRepository(_nearClearState()),
      settingsRepository: _MemorySettingsRepository(const AppSettings()),
      statsRepository: statsRepo,
      feedbackService: GameFeedbackService(
        audio: _NoopAudioBackend(),
        haptics: _NoopHapticBackend(),
      ),
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Tray slot 1'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Drop cell row 1 column 8'));
    await tester.pumpAndSettle();

    delayedStats.complete(const PlayerStats(
      gamesPlayed: 5,
      totalLinesCleared: 20,
      totalBlocksPlaced: 80,
      highestCombo: 2,
      bestScore: 300,
      unlockedBadges: ['first_clear', 'century_100'],
    ));
    await tester.pumpAndSettle();

    expect(statsRepo.lastSaved?.gamesPlayed, 5);
    expect(statsRepo.lastSaved?.totalLinesCleared, 21);
    expect(statsRepo.lastSaved?.totalBlocksPlaced, 81);
    expect(statsRepo.lastSaved?.bestScore, 300);
  });

  testWidgets('I007-R003 startup clear prevents delayed loads from resurrecting deleted files and syncs partial clear',
      (tester) async {
    _screen(tester, 393, 873);
    final delayedSettings = Completer<AppSettings>();
    final delayedStats = Completer<PlayerStats>();
    final gameRepo = _MemoryGameRepository(_nearClearState());
    final settingsRepo = _DelayedSettingsRepository(delayedSettings.future);
    final statsRepo = _DelayedStatsRepository(delayedStats.future);

    await tester.pumpWidget(BlockPlasmaApp(
      repository: gameRepo,
      settingsRepository: settingsRepo,
      statsRepository: statsRepo,
      feedbackService: GameFeedbackService(
        audio: _NoopAudioBackend(),
        haptics: _NoopHapticBackend(),
      ),
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();
    final clearTile = find.byKey(const ValueKey('settings-clear-data'));
    await tester.ensureVisible(clearTile);
    await tester.tap(clearTile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-confirm-clear-data')));
    await tester.pumpAndSettle();

    // Complete delayed initial loads AFTER clearing: must not call save() back to disk.
    delayedSettings.complete(const AppSettings(localeCode: 'tr'));
    delayedStats.complete(const PlayerStats(gamesPlayed: 9, bestScore: 400));
    await tester.pumpAndSettle();

    expect(settingsRepo.saveCalls, 0);
    expect(statsRepo.saveCalls, 0);

    expect(gameRepo.state, isNull);
    expect(gameRepo.clearCalls, 1);
    expect(statsRepo.lastSaved, const PlayerStats());
    final firstApp = tester.state<State<BlockPlasmaApp>>(find.byType(BlockPlasmaApp));
    final firstNavigator = tester.state<NavigatorState>(find.byType(Navigator));
    final firstLoads = gameRepo.loadCalls;
    final firstSaves = gameRepo.saveCalls;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(firstApp.mounted, isFalse);
    expect(firstNavigator.mounted, isFalse);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(Navigator), findsNothing);

    // Partial failure sync check: stats/game clear succeeds while settings.clear throws.
    final partialGame = _MemoryGameRepository(_nearClearState());
    final partialSettings = _FailingClearSettingsRepository(const AppSettings(localeCode: 'tr'));
    final partialStats = _MemoryStatsRepository(const PlayerStats(bestScore: 220));
    await tester.pumpWidget(BlockPlasmaApp(
      repository: partialGame,
      settingsRepository: partialSettings,
      statsRepository: partialStats,
      feedbackService: GameFeedbackService(
        audio: _NoopAudioBackend(),
        haptics: _NoopHapticBackend(),
      ),
    ));
    await tester.pumpAndSettle();
    final secondApp = tester.state<State<BlockPlasmaApp>>(find.byType(BlockPlasmaApp));
    final secondNavigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(identical(firstApp, secondApp), isFalse);
    expect(identical(firstNavigator, secondNavigator), isFalse);
    expect(secondApp.mounted, isTrue);
    expect(partialGame.loadCalls, greaterThanOrEqualTo(1));
    expect(partialSettings.loadCalls, 1);
    expect(partialStats.loadCalls, 1);
    expect(partialStats.current.bestScore, 220);
    expect(find.text('OYNA'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-continue-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-settings-button')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();
    final clearTile2 = find.byKey(const ValueKey('settings-clear-data'));
    final settingsList = find.descendant(
      of: find.byType(SettingsScreen), matching: find.byType(ListView),
    );
    final scrollable = find.descendant(
      of: settingsList, matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    await tester.scrollUntilVisible(clearTile2, 160, scrollable: scrollable, maxScrolls: 20);
    await tester.pumpAndSettle();
    expect(clearTile2.hitTestable(), findsOneWidget);
    await tester.tap(clearTile2);
    await tester.pumpAndSettle();
    expect(partialGame.clearCalls, 0);
    expect(partialSettings.clearCalls, 0);
    expect(partialStats.clearCalls, 0);
    expect(find.byKey(const ValueKey('settings-confirm-clear-data')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-confirm-clear-data')));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.of('tr').clearDataFailedNotice), findsOneWidget);
    expect(partialSettings.clearCalls, 1);
    expect(partialGame.clearCalls, 1);
    expect(partialGame.state, isNull);
    expect(partialStats.clearCalls, 1);
    expect(partialStats.current, const PlayerStats());
    expect(partialSettings.current.localeCode, 'tr');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-continue-card')), findsNothing);
    expect(find.text('OYNA'), findsOneWidget);
    expect(gameRepo.state, isNull);
    expect(gameRepo.clearCalls, 1);
    expect(gameRepo.loadCalls, firstLoads);
    expect(gameRepo.saveCalls, firstSaves);
    expect(settingsRepo.saveCalls, 0);
    expect(statsRepo.saveCalls, 0);
    expect(statsRepo.lastSaved, const PlayerStats());
  });

  testWidgets('I007-R003 Turkish GameOver with unlocked badges renders without overflow at 320x640 2.0x',
      (tester) async {
    _screen(tester, 320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final gameRepo = _MemoryGameRepository(_gameOverNextMoveState());
    final statsRepo = _MemoryStatsRepository(const PlayerStats());
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: BlockPlasmaApp(
        repository: gameRepo,
        settingsRepository: _MemorySettingsRepository(const AppSettings(localeCode: 'tr')),
        statsRepository: statsRepo,
        feedbackService: GameFeedbackService(
          audio: _NoopAudioBackend(),
          haptics: _NoopHapticBackend(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final play = find.byKey(const ValueKey('home-play-button'));
    expectCompactScale(tester, play, 2);
    await revealCompactTarget(tester, play);
    await tester.tap(find.byKey(const ValueKey('home-play-button')));
    await tester.pumpAndSettle();
    expect(find.byType(ClassicScreen), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(ClassicScreen)))!.isCurrent, isTrue);
    expect(find.text('SKOR 99'), findsOneWidget);
    expect(gameRepo.state!.turnId, 10);
    expect(gameRepo.state!.rngState, 12);
    final initial = gameRepo.state!.toJson();
    final tray = find.byKey(const ValueKey('tray-select-0'));
    expectCompactScale(tester, tray, 2);
    await revealCompactTarget(tester, tray);
    expect(find.bySemanticsLabel('Tray slot 1'), findsOneWidget);
    expect(gameRepo.state!.toJson(), initial);
    await tester.tap(tray);
    await tester.pump();
    final cell = find.byKey(const ValueKey('board-tap-63'));
    await revealCompactTarget(tester, cell);
    expect(find.bySemanticsLabel('Drop cell row 8 column 8'), findsOneWidget);
    expect(gameRepo.state!.toJson(), initial);
    await tester.tap(cell);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(AppStrings.of('tr').gameOverTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('gameover-badges-summary')), findsOneWidget);
    expect(gameRepo.state!.score, 104);
    expect(gameRepo.state!.turnId, 11);
    expect(gameRepo.state!.rngState, 12);
    expect(gameRepo.state!.gameOver, isTrue);
    expect(statsRepo.current.gamesPlayed, 1);
    expect(statsRepo.current.totalBlocksPlaced, 1);
    expect(statsRepo.current.totalLinesCleared, 0);
    expect(statsRepo.current.unlockedBadges, contains('century_100'));
    expect(find.text('SKOR 104'), findsOneWidget);
    final badges = find.byKey(const ValueKey('gameover-badges-summary'));
    expectCompactScale(tester, badges, 2);
    await revealCompactTarget(tester, badges);
    expect(tester.takeException(), isNull);
  });
}

class _MemoryGameRepository implements GameRepository {
  _MemoryGameRepository(this.state);
  GameState? state;
  int clearCalls = 0;
  int loadCalls = 0;
  int saveCalls = 0;

  @override
  Future<LoadResult> load() async {
    loadCalls++;
    return state == null
        ? const LoadResult(LoadStatus.empty)
        : LoadResult(LoadStatus.loaded, state);
  }

  @override
  Future<void> save(GameState snapshot) async {
    saveCalls++;
    state = snapshot;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    state = null;
  }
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
  int saveCalls = 0;

  @override
  Future<AppSettings> load() => futureLoad;

  @override
  Future<void> save(AppSettings settings) async {
    saveCalls++;
  }

  @override
  Future<void> clear() async {}
}

class _FailingClearSettingsRepository implements SettingsRepository {
  _FailingClearSettingsRepository(this.current);
  final AppSettings current;
  int loadCalls = 0;
  int clearCalls = 0;

  @override
  Future<AppSettings> load() async {
    loadCalls++;
    return current;
  }

  @override
  Future<void> save(AppSettings settings) async {}

  @override
  Future<void> clear() async {
    clearCalls++;
    throw StateError('Disk error');
  }
}

class _MemoryStatsRepository implements StatsRepository {
  _MemoryStatsRepository(this.current);
  PlayerStats current;
  int loadCalls = 0;
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<PlayerStats> load() async {
    loadCalls++;
    return current;
  }

  @override
  Future<void> save(PlayerStats stats) async {
    saveCalls++;
    current = stats;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    current = const PlayerStats();
  }
}

class _DelayedStatsRepository implements StatsRepository {
  _DelayedStatsRepository(this.futureLoad);
  final Future<PlayerStats> futureLoad;
  PlayerStats? lastSaved;
  int saveCalls = 0;

  @override
  Future<PlayerStats> load() => futureLoad;

  @override
  Future<void> save(PlayerStats stats) async {
    saveCalls++;
    lastSaved = stats;
  }

  @override
  Future<void> clear() async {
    lastSaved = const PlayerStats();
  }
}

class _NoopAudioBackend implements AudioOutputBackend {
  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {}
}

class _NoopHapticBackend implements HapticOutputBackend {
  @override
  Future<void> trigger(GameFeedbackEvent event) async {}
}
