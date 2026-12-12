import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/data/player_stats.dart';
import 'package:block_plasma_neon_grid/design/neon_board_painter.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';

const retryKey = ValueKey('classic-retry-move-save');
const cancelKey = ValueKey('classic-cancel-move-save');
const pendingKey = ValueKey('classic-move-save-pending');
const failureKey = ValueKey('classic-move-save-error');

GameState normal() => GameState(
  board: List<int?>.filled(64, null)..[0] = 1,
  tray: ['single', 'double_h', 'triple_v'].map(PieceCatalog.byId).toList(),
  score: 73, bestScore: 100, combo: 0, rngState: 314159265, turnId: 9,
);
GameState lineClear() => GameState(
  board: List<int?>.generate(64, (i) => i < 7 ? 1 : null),
  tray: List<Piece?>.filled(3, PieceCatalog.byId('single')),
  score: 73, bestScore: 95, combo: 0, rngState: 9, turnId: 4,
);
GameState terminal() => GameState(
  board: List<int?>.generate(64,
      (i) => const [7,14,21,28,35,42,49,56,63].contains(i) ? null : 2),
  tray: ['single', 'square2', 'square2'].map(PieceCatalog.byId).toList(),
  score: 99, bestScore: 99, combo: 2, rngState: 12, turnId: 10,
);
const lifetime = PlayerStats(gamesPlayed: 5, totalLinesCleared: 20,
    totalBlocksPlaced: 80, highestCombo: 2, bestScore: 300,
    unlockedBadges: ['first_clear', 'century_100']);

enum Fault { none, asyncThrow, syncThrow, delayed }

class Harness {
  Harness(this.original, {this.initialStats = lifetime}) {
    dir = Directory.systemTemp.createTempSync('bp-fi08-');
    gameFile.writeAsStringSync(jsonEncode(original.toJson()), flush: true);
    backup.writeAsStringSync(jsonEncode(GameEngine.newGame(seed: 27).toJson()), flush: true);
    statsFile.writeAsStringSync(jsonEncode(initialStats.toJson()), flush: true);
    originalGame = gameFile.readAsBytesSync();
    originalBackup = backup.readAsBytesSync();
    originalStats = statsFile.readAsBytesSync();
    repo = DiskGame(this);
    stats = DiskStats(this);
    addTearDown(() => dir.deleteSync(recursive: true));
  }
  final GameState original;
  final PlayerStats initialStats;
  late final Directory dir;
  File get gameFile => File('${dir.path}/game-state.json');
  File get backup => File('${dir.path}/game-state.backup.json');
  File get statsFile => File('${dir.path}/player-stats.json');
  late final List<int> originalGame, originalBackup, originalStats;
  late final DiskGame repo;
  late final DiskStats stats;
  final events = <String>[];
  final audio = <GameFeedbackEvent>[];
  final haptics = <GameFeedbackEvent>[];
  GameState get disk => GameState.fromJson(jsonDecode(gameFile.readAsStringSync()) as Map<String, dynamic>);
  PlayerStats get diskStats => PlayerStats.fromJson(jsonDecode(statsFile.readAsStringSync()) as Map<String, dynamic>);
  GameFeedbackService get feedback => GameFeedbackService(audio: AudioSpy(this), haptics: HapticSpy(this));
  MoveResult candidate(int cell, {int slot = 0}) => GameEngine.applyMove(original,
      MoveAction(trayIndex: slot, row: cell ~/ 8, col: cell % 8, expectedTurnId: original.turnId));
  void oldBytes() {
    expect(gameFile.readAsBytesSync(), originalGame);
    expect(backup.readAsBytesSync(), originalBackup);
    expect(statsFile.readAsBytesSync(), originalStats);
    expect(disk.toJson(), original.toJson());
    expect(diskStats.toJson(), initialStats.toJson());
    expect(repo.commits, isEmpty);
    expect(stats.saves, isEmpty);
    expect(repo.clears, 0);
  }
}

class DiskGame implements GameRepository {
  DiskGame(this.h);
  final Harness h;
  Fault fault = Fault.none;
  Completer<void>? gate;
  final attempts = <GameState>[];
  final commits = <GameState>[];
  int clears = 0;
  @override
  Future<LoadResult> load() async => LoadResult(LoadStatus.loaded, h.disk);
  @override
  Future<void> save(GameState snapshot) {
    attempts.add(snapshot);
    h.events.add('attempt');
    switch (fault) {
      case Fault.syncThrow:
        throw StateError('sync before commit');
      case Fault.asyncThrow:
        return Future<void>.error(StateError('async before commit'));
      case Fault.delayed:
        return gate!.future.then((_) => commit(snapshot));
      case Fault.none:
        commit(snapshot);
        return Future<void>.value();
    }
  }
  void commit(GameState snapshot) {
    h.backup.writeAsBytesSync(h.gameFile.readAsBytesSync(), flush: true);
    h.gameFile.writeAsStringSync(jsonEncode(snapshot.toJson()), flush: true);
    commits.add(snapshot);
    h.events.add('commit');
  }
  @override
  Future<void> clear() async { clears++; throw StateError('unexpected clear'); }
}
class DiskStats implements StatsRepository {
  DiskStats(this.h);
  final Harness h;
  Completer<PlayerStats>? loadGate;
  final saves = <PlayerStats>[];
  @override
  Future<PlayerStats> load() async => loadGate == null ? h.diskStats : await loadGate!.future;
  @override
  Future<void> save(PlayerStats stats) async {
    saves.add(stats);
    h.events.add('stats');
    h.statsFile.writeAsStringSync(jsonEncode(stats.toJson()), flush: true);
  }
  @override
  Future<void> clear() async => throw StateError('unexpected stats clear');
}
class AudioSpy implements AudioOutputBackend {
  AudioSpy(this.h);
  final Harness h;
  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {
    h.audio.add(event);
    h.events.add('audio');
  }
}
class HapticSpy implements HapticOutputBackend {
  HapticSpy(this.h);
  final Harness h;
  @override
  Future<void> trigger(GameFeedbackEvent event) async {
    h.haptics.add(event);
    h.events.add('haptic');
  }
}

void screen(WidgetTester t, {bool compact = false}) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = compact ? const Size(320,640) : const Size(393,873);
  if (compact) {
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
}
Future<void> mount(WidgetTester t, Harness h,
    {bool root = false, String locale = 'en', bool calm = false}) async {
  final settings = StartupSettingsFixture(AppSettings(localeCode: locale, calmEffects: calm));
  if (root) {
    await t.pumpWidget(BlockPlasmaApp(repository: h.repo, settingsRepository: settings,
        statsRepository: h.stats, feedbackService: h.feedback));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('home-play-button')));
  } else {
    await t.pumpWidget(MaterialApp(home: ClassicScreen(repository: h.repo,
        settingsRepository: settings, statsRepository: h.stats, feedbackService: h.feedback)));
  }
  await t.pumpAndSettle();
}
Finder tray(int n) => find.byKey(ValueKey('tray-select-$n'));
Finder board(int n) => find.byKey(ValueKey('board-tap-$n'));
NeonBoardPainter painter(WidgetTester t) =>
    t.widget<CustomPaint>(find.byKey(const ValueKey('plasma-board-canvas'))).painter! as NeonBoardPainter;
Future<void> click(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
}
Future<void> move(WidgetTester t, int cell, {int slot = 0}) async {
  await click(t, tray(slot));
  await click(t, board(cell));
}
Future<void> drag(WidgetTester t, int slot, int cell, {bool long = false}) async {
  final g = await t.startGesture(t.getCenter(tray(slot)));
  await t.pump(Duration(milliseconds: long ? 850 : 50));
  await g.moveTo(t.getCenter(board(cell)));
  await t.pump(const Duration(milliseconds: 50));
  await g.up();
  await t.pump();
}
void ui(WidgetTester t, GameState s, {String locale = 'en'}) {
  final strings = AppStrings.of(locale);
  expect(find.text(strings.scoreLabel(s.score)), findsOneWidget);
  expect(find.text(strings.bestLabel(s.bestScore)), findsOneWidget);
  expect(painter(t).cells, s.board);
  for (var n = 0; n < 3; n++) {
    expect(tray(n), s.tray[n] == null ? findsNothing : findsOneWidget);
  }
  expect(find.text(strings.gameOverTitle), s.gameOver ? findsOneWidget : findsNothing);
}
void uncommitted(WidgetTester t, Harness h, {String locale = 'en'}) {
  h.oldBytes();
  ui(t,h.original,locale:locale);
  expect(h.audio,isEmpty);
  expect(h.haptics,isEmpty);
  expect(painter(t).effect?.isIdle ?? true,isTrue);
  expect(find.byKey(const ValueKey('score-pulse-0')),findsOneWidget);
  expect(t.takeException(),isNull);
}
Future<void> failed(WidgetTester t,Harness h,{String locale='en'}) async {
  await t.pumpAndSettle();
  uncommitted(t,h,locale:locale);
  expect(find.byKey(failureKey),findsOneWidget);
  expect(find.text(locale == 'tr' ? 'Hamle kaydedilemedi. Tekrar deneyin.' : 'Move could not be saved. Try again.'),findsOneWidget);
  expect(find.byKey(retryKey),findsOneWidget);
  expect(find.byKey(cancelKey),findsOneWidget);
}
PlayerStats expectedStats(Harness h, MoveResult r) {
  final s = h.initialStats.recordMove(placedCells:r.placedCellIndices.length,
      clearedLines:r.clearedRows+r.clearedColumns,combo:r.state.combo,score:r.state.score);
  return r.state.gameOver ? s.recordGameOver(score:r.state.score) : s;
}
void committed(WidgetTester t,Harness h,MoveResult r,{GameFeedbackEvent cue=GameFeedbackEvent.place}) {
  expect(r.accepted,isTrue);
  ui(t,r.state);
  expect(h.disk.toJson(),r.state.toJson());
  expect(h.repo.commits,hasLength(1));
  expect(h.backup.readAsBytesSync(),h.originalGame);
  expect(h.diskStats.toJson(),expectedStats(h,r).toJson());
  expect(h.stats.saves,hasLength(1));
  expect(h.audio,[cue]);
  expect(h.haptics,[cue]);
  expect(h.events.indexOf('commit'),lessThan(h.events.indexOf('stats')));
  expect(h.events.indexOf('commit'),lessThan(h.events.indexOf('audio')));
  expect(find.byKey(failureKey),findsNothing);
  expect(find.byKey(pendingKey),findsNothing);
  expect(h.repo.clears,0);
  expect(t.takeException(),isNull);
}
Future<void> unmount(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
}
void main() {
  for(final locale in ['en','tr']) {
    testWidgets('R019 FI08-A async precommit failure $locale',(t) async {
      screen(t,compact:locale=='tr');
      final h=Harness(normal()); h.repo.fault=Fault.asyncThrow;
      await mount(t,h,locale:locale);
      await move(t,63);
      uncommitted(t,h,locale:locale);
      await failed(t,h,locale:locale);
      expect(h.repo.attempts,hasLength(1));
      final notice=find.byKey(failureKey);
      await t.ensureVisible(notice); await t.pumpAndSettle();
      expect(notice.hitTestable(),findsOneWidget);
    });
  }
  testWidgets('R019 FI08-B synchronous throw',(t) async {
    screen(t); final h=Harness(normal()); h.repo.fault=Fault.syncThrow;
    await mount(t,h); await move(t,63); await failed(t,h);
    expect(h.repo.attempts,hasLength(1));
  });
  testWidgets('R019 FI08-C delayed ack blocks real duplicate gestures',(t) async {
    screen(t); final h=Harness(normal()); h.repo.fault=Fault.delayed; h.repo.gate=Completer<void>();
    await mount(t,h); await drag(t,0,63,long:true);
    await t.pump(const Duration(milliseconds:400)); uncommitted(t,h);
    expect(find.byKey(pendingKey),findsOneWidget);
    await move(t,16,slot:1); await drag(t,1,16); await drag(t,1,16,long:true);
    uncommitted(t,h); expect(h.repo.attempts,hasLength(1));
    h.repo.gate!.complete(); await t.pumpAndSettle(); committed(t,h,h.candidate(63));
  });
  testWidgets('R019 FI08-D delayed throw',(t) async {
    screen(t); final h=Harness(normal()); h.repo.fault=Fault.delayed; h.repo.gate=Completer<void>();
    await mount(t,h); await move(t,63); uncommitted(t,h);
    h.repo.gate!.completeError(StateError('before commit')); await failed(t,h);
    expect(h.repo.attempts,hasLength(1));
  });
  testWidgets('R019 FI08-E repeated failure exact retry and duplicate gate',(t) async {
    screen(t); final h=Harness(normal()); h.repo.fault=Fault.asyncThrow;
    await mount(t,h); await move(t,63); await failed(t,h);
    await click(t,find.byKey(retryKey)); await failed(t,h);
    h.repo.fault=Fault.delayed; h.repo.gate=Completer<void>();
    await click(t,find.byKey(retryKey));
    await move(t,16,slot:1);
    expect(h.repo.attempts,hasLength(3)); uncommitted(t,h);
    h.repo.gate!.complete(); await t.pumpAndSettle();
    committed(t,h,h.candidate(63));
    for(final a in h.repo.attempts) { expect(a.toJson(),h.candidate(63).state.toJson()); }
    expect(identical(h.repo.attempts.first,h.repo.attempts.last),isTrue);
  });
  testWidgets('R019 FI08-F discard failed candidate and different move',(t) async {
    screen(t); final h=Harness(normal()); h.repo.fault=Fault.asyncThrow;
    await mount(t,h); await move(t,63); await failed(t,h);
    await click(t,find.byKey(cancelKey)); await t.pumpAndSettle();
    uncommitted(t,h); expect(find.byKey(failureKey),findsNothing);
    h.repo.fault=Fault.none; await move(t,62); await t.pumpAndSettle();
    committed(t,h,h.candidate(62)); expect(h.repo.attempts,hasLength(2));
  });
  testWidgets('R019 FI08-G line clear failure then exact retry',(t) async {
    screen(t); final h=Harness(lineClear(),initialStats:const PlayerStats()); h.repo.fault=Fault.asyncThrow;
    await mount(t,h); await move(t,7); uncommitted(t,h); await failed(t,h);
    h.repo.fault=Fault.none; await click(t,find.byKey(retryKey)); await t.pumpAndSettle();
    final r=h.candidate(7); expect(r.state.score,178); expect(r.clearedCells,8);
    committed(t,h,r,cue:GameFeedbackEvent.lineClear);
    expect(h.diskStats.unlockedBadges,['first_clear','century_100']);
  });
  for(final root in [false,true]) {
    testWidgets('R019 FI08-H failed save reopen replay root=$root',(t) async {
      screen(t); final h=Harness(normal()); h.repo.fault=Fault.asyncThrow;
      await mount(t,h,root:root); await move(t,63); await failed(t,h);
      await unmount(t); h.oldBytes(); h.repo.fault=Fault.none;
      await mount(t,h,root:root); ui(t,h.original); await move(t,63); await t.pumpAndSettle();
      committed(t,h,h.candidate(63)); expect(h.repo.attempts,hasLength(2));
    });
  }
  for(final success in [false,true]) {
    testWidgets('R019 FI08-I delayed root stats during pending success=$success',(t) async {
      screen(t); final h=Harness(normal()); h.repo.fault=Fault.delayed; h.repo.gate=Completer<void>(); h.stats.loadGate=Completer<PlayerStats>();
      await mount(t,h,root:true); await move(t,63); await t.pump(const Duration(milliseconds:50));
      h.stats.loadGate!.complete(lifetime); await t.pump();
      uncommitted(t,h);
      if(success) {
        h.repo.gate!.complete(); await t.pumpAndSettle(); committed(t,h,h.candidate(63));
      } else {
        h.repo.gate!.completeError(StateError('before commit')); await failed(t,h);
      }
    });
  }
  testWidgets('R019 FI08-J invalid and calm positive regression',(t) async {
    screen(t); final h=Harness(normal());
    await mount(t,h,calm:true); await move(t,0); await t.pumpAndSettle();
    h.oldBytes(); expect(h.repo.attempts,isEmpty);
    expect(h.audio,[GameFeedbackEvent.invalid]); expect(h.haptics,[GameFeedbackEvent.invalid]);
    h.audio.clear(); h.haptics.clear(); h.events.clear();
    await click(t,board(63)); await t.pump(const Duration(milliseconds:20));
    expect(painter(t).effect?.particles ?? const [],isEmpty);
    await t.pumpAndSettle(); committed(t,h,h.candidate(63));
  });
  for(final fault in [Fault.asyncThrow,Fault.syncThrow]) {
    testWidgets('R019 FI09-A terminal precommit failure $fault',(t) async {
      screen(t); final h=Harness(terminal(),initialStats:const PlayerStats()); h.repo.fault=fault;
      await mount(t,h); await move(t,63); uncommitted(t,h); await failed(t,h);
      expect(h.repo.attempts,hasLength(1)); expect(find.byKey(const ValueKey('gameover-badges-summary')),findsNothing);
    });
  }
  testWidgets('R019 FI09-B terminal delayed ack and duplicate',(t) async {
    screen(t); final h=Harness(terminal(),initialStats:const PlayerStats()); h.repo.fault=Fault.delayed; h.repo.gate=Completer<void>();
    await mount(t,h); await move(t,63); uncommitted(t,h); await move(t,56);
    expect(h.repo.attempts,hasLength(1)); h.repo.gate!.complete(); await t.pumpAndSettle();
    final r=h.candidate(63); expect(r.state.bestScore,104); expect(r.state.gameOver,isTrue);
    committed(t,h,r,cue:GameFeedbackEvent.gameOver);
    expect(h.diskStats.gamesPlayed,1); expect(h.diskStats.unlockedBadges,['century_100']);
  });
  testWidgets('R019 FI09-C terminal retry then terminal reopen',(t) async {
    screen(t); final h=Harness(terminal(),initialStats:const PlayerStats()); h.repo.fault=Fault.asyncThrow;
    await mount(t,h); await move(t,63); await failed(t,h); h.repo.fault=Fault.none;
    await click(t,find.byKey(retryKey)); await t.pumpAndSettle();
    committed(t,h,h.candidate(63),cue:GameFeedbackEvent.gameOver);
    await unmount(t); await mount(t,h); ui(t,h.candidate(63).state);
    expect(h.stats.saves,hasLength(1)); expect(h.repo.commits,hasLength(1));
    expect(h.diskStats.gamesPlayed,1); expect(h.audio,[GameFeedbackEvent.gameOver]);
  });
  testWidgets('R019 FI09-D terminal failed reopen replay',(t) async {
    screen(t); final h=Harness(terminal(),initialStats:const PlayerStats()); h.repo.fault=Fault.asyncThrow;
    await mount(t,h); await move(t,63); await failed(t,h);
    await unmount(t); h.oldBytes(); h.repo.fault=Fault.none; await mount(t,h);
    ui(t,h.original); await move(t,63); await t.pumpAndSettle();
    committed(t,h,h.candidate(63),cue:GameFeedbackEvent.gameOver);
    expect(h.diskStats.gamesPlayed,1); expect(h.repo.attempts,hasLength(2));
  });
}
