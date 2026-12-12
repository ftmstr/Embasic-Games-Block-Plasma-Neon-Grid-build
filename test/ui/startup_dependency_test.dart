import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/data/player_stats.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _GameFixture implements GameRepository {
  final GameState snapshot = GameState(
    board: List<int?>.filled(64, null)..[0] = 1,
    tray: [PieceCatalog.byId('single'), PieceCatalog.byId('double_h'),
      PieceCatalog.byId('triple_v')],
    score: 73, bestScore: 100, combo: 0, rngState: 314159265, turnId: 9,
  );
  int loads = 0;
  int saves = 0;
  @override
  Future<LoadResult> load() async {
    loads++;
    return LoadResult(LoadStatus.loaded, snapshot);
  }
  @override
  Future<void> save(GameState state) async { saves++; }
  @override
  Future<void> clear() async {}
}

class _SettingsFixture implements SettingsRepository {
  _SettingsFixture({this.fail = false});
  final bool fail;
  int loads = 0;
  @override
  Future<AppSettings> load() async {
    loads++;
    if (fail) throw StateError('settings unavailable');
    return const AppSettings();
  }
  @override
  Future<void> save(AppSettings settings) async {}
  @override
  Future<void> clear() async {}
}

class _StatsFixture implements StatsRepository {
  _StatsFixture({this.fail = false});
  final bool fail;
  int loads = 0;
  @override
  Future<PlayerStats> load() async {
    loads++;
    if (fail) throw StateError('stats unavailable');
    return const PlayerStats();
  }
  @override
  Future<void> save(PlayerStats stats) async {}
  @override
  Future<void> clear() async {}
}

void _assertRestored(WidgetTester tester, _GameFixture game) {
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.text('SCORE 73'), findsOneWidget);
  expect(find.text('BEST 100'), findsOneWidget);
  expect(find.byType(DragTarget<int>), findsNWidgets(64));
  expect(find.byType(LongPressDraggable<int>), findsNWidgets(3));
  expect(game.loads, 1);
  expect(game.saves, 0);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('I010-D001 standalone game restore survives settings load error',
      (tester) async {
    final game = _GameFixture();
    final settings = _SettingsFixture(fail: true);
    final stats = _StatsFixture();
    await tester.pumpWidget(MaterialApp(home: ClassicScreen(
      repository: game, settingsRepository: settings, statsRepository: stats,
    )));
    await tester.pumpAndSettle();
    _assertRestored(tester, game);
    expect(settings.loads, 1);
    expect(stats.loads, 1);
  });

  testWidgets('I010-D001 standalone game restore survives stats load error',
      (tester) async {
    final game = _GameFixture();
    final settings = _SettingsFixture();
    final stats = _StatsFixture(fail: true);
    await tester.pumpWidget(MaterialApp(home: ClassicScreen(
      repository: game, settingsRepository: settings, statsRepository: stats,
    )));
    await tester.pumpAndSettle();
    _assertRestored(tester, game);
    expect(settings.loads, 1);
    expect(stats.loads, 1);
  });

  testWidgets('I010-D001 unavailable platform directory returns to playable restore',
      (tester) async {
    const channel = MethodChannel('com.embasicgames.block_plasma_neon_grid/storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'appFilesDir');
      calls++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final game = _GameFixture();
    await tester.pumpWidget(MaterialApp(home: ClassicScreen(repository: game)));
    await tester.pumpAndSettle();
    _assertRestored(tester, game);
    expect(calls, 2);
  });
}
