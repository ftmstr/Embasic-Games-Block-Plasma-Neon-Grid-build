import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';

const _play = ValueKey('home-play-button');
const _newGame = ValueKey('home-new-game-button');
const _confirm = ValueKey('home-confirm-new-game');
const _summary = ValueKey('home-continue-card');
const _errorEn = 'Could not start a new game. Try again.';
const _errorTr = 'Yeni oyun başlatılamadı. Tekrar deneyin.';

GameState _original() => GameState(
      board: List<int?>.filled(64, null)..[0] = 1,
      tray: [
        PieceCatalog.byId('single'),
        PieceCatalog.byId('double_h'),
        PieceCatalog.byId('triple_v'),
      ],
      score: 73,
      bestScore: 100,
      combo: 0,
      rngState: 314159265,
      turnId: 9,
    );

enum _Fault { none, asyncThrow, syncThrow, unavailable, delayed }

/// Test-only disk-backed seam. Failures happen BEFORE mutating either file.
/// Success models commit and reload; this is NOT FileGameRepository I/O-stage
/// fault injection (FI12-FI18 remain separate).
class _FaultRepository implements GameRepository {
  _FaultRepository() {
    directory = Directory.systemTemp.createTempSync('bp-ng-fi-home-');
    primary.writeAsStringSync(jsonEncode(_original().toJson()), flush: true);
    backup.writeAsStringSync(
        jsonEncode(GameEngine.newGame(seed: 27, bestScore: 100).toJson()),
        flush: true);
    originalPrimary = primary.readAsBytesSync();
    originalBackup = backup.readAsBytesSync();
    addTearDown(() => directory.deleteSync(recursive: true));
  }

  late final Directory directory;
  File get primary => File('${directory.path}/game-state.json');
  File get backup => File('${directory.path}/game-state.backup.json');
  late final List<int> originalPrimary;
  late final List<int> originalBackup;
  _Fault fault = _Fault.none;
  Completer<void>? gate;
  final attempts = <GameState>[];
  final commits = <GameState>[];
  final loads = <GameState>[];
  final events = <String>[];
  int clears = 0;

  GameState readPrimary() => GameState.fromJson(
      jsonDecode(primary.readAsStringSync()) as Map<String, dynamic>);

  @override
  Future<LoadResult> load() async {
    final snapshot = readPrimary();
    loads.add(snapshot);
    events.add('load');
    return LoadResult(LoadStatus.loaded, snapshot);
  }

  @override
  Future<void> save(GameState snapshot) {
    attempts.add(snapshot);
    events.add('attempt');
    switch (fault) {
      case _Fault.syncThrow:
        throw StateError('synchronous pre-commit failure');
      case _Fault.asyncThrow:
        return Future<void>.error(StateError('asynchronous pre-commit failure'));
      case _Fault.unavailable:
        return Future<void>.error(FileSystemException('storage unavailable'));
      case _Fault.delayed:
        return gate!.future.then((_) => _commit(snapshot));
      case _Fault.none:
        _commit(snapshot);
        return Future<void>.value();
    }
  }

  void _commit(GameState snapshot) {
    backup.writeAsBytesSync(primary.readAsBytesSync(), flush: true);
    primary.writeAsStringSync(jsonEncode(snapshot.toJson()), flush: true);
    commits.add(snapshot);
    events.add('commit');
  }

  @override
  Future<void> clear() async {
    clears++;
    throw StateError('Home NEW GAME must not clear the repository');
  }
}

void _screen(WidgetTester tester, {bool compact = false}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize =
      compact ? const Size(320, 640) : const Size(393, 873);
  if (compact) {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<StartupStatsFixture> _build(WidgetTester tester,
    GameRepository? repository, {String locale = 'en', bool compact = false}) async {
  _screen(tester, compact: compact);
  final stats = StartupStatsFixture();
  await tester.pumpWidget(MaterialApp(
    home: HomeScreen(
      repository: repository,
      settings: AppSettings(localeCode: locale),
      settingsRepository: StartupSettingsFixture(AppSettings(localeCode: locale)),
      statsRepository: stats,
    ),
  ));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return stats;
}

Future<void> _openConfirmation(WidgetTester tester) async {
  final target = find.byKey(_newGame);
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.byKey(_confirm), findsOneWidget);
}

Future<void> _confirmNew(WidgetTester tester) async {
  await _openConfirmation(tester);
  final target = find.byKey(_confirm);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pump();
}

void _oldBytes(_FaultRepository repo) {
  expect(repo.primary.readAsBytesSync(), repo.originalPrimary);
  expect(repo.backup.readAsBytesSync(), repo.originalBackup);
  expect(repo.readPrimary().toJson(), _original().toJson());
  expect(repo.clears, 0);
}

void _homeOnly(WidgetTester tester) {
  expect(find.byType(ClassicScreen), findsNothing,
      reason: 'D006b: a failed/uncommitted NEW GAME must not open Classic');
  expect(find.byKey(_summary), findsOneWidget);
  expect(ModalRoute.of(tester.element(find.byType(HomeScreen)))!.isCurrent,
      isTrue);
  expect(tester.takeException(), isNull);
}

Future<void> _failure(WidgetTester tester, _FaultRepository repo,
    {String locale = 'en'}) async {
  await tester.pumpAndSettle();
  _oldBytes(repo);
  expect(repo.attempts, hasLength(1));
  expect(repo.commits, isEmpty);
  expect(repo.loads, hasLength(1), reason: 'No Classic load after failed save');
  _homeOnly(tester);
  final notice = find.text(locale == 'tr' ? _errorTr : _errorEn);
  expect(notice, findsOneWidget);
  await tester.ensureVisible(notice);
  await tester.pumpAndSettle();
  expect(notice.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

void _fresh(WidgetTester tester, _FaultRepository repo) {
  expect(find.byType(ClassicScreen), findsOneWidget);
  expect(ModalRoute.of(tester.element(find.byType(ClassicScreen)))!.isCurrent,
      isTrue);
  expect(find.text('SCORE 0'), findsOneWidget);
  expect(find.text('BEST 100'), findsOneWidget);
  expect(repo.commits, hasLength(1));
  final snapshot = repo.commits.single;
  expect(snapshot.score, 0);
  expect(snapshot.bestScore, 100);
  expect(snapshot.turnId, 0);
  expect(snapshot.combo, 0);
  expect(snapshot.board, List<int?>.filled(64, null));
  expect(snapshot.tray, hasLength(3));
  expect(snapshot.tray.every((piece) => piece != null && piece.isValid), isTrue);
  expect(snapshot.gameOver, isFalse);
  expect(snapshot.rngState, inInclusiveRange(0, 0xffffffff));
  expect(snapshot.toJson(), repo.attempts.last.toJson());
  expect(repo.readPrimary().toJson(), snapshot.toJson());
  expect(repo.loads.last.toJson(), snapshot.toJson());
  expect(repo.backup.readAsBytesSync(), repo.originalPrimary);
  expect(repo.clears, 0);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('I010-R017 FI01 cancel preserves exact old primary and backup',
      (tester) async {
    final repo = _FaultRepository();
    await _build(tester, repo);
    await _openConfirmation(tester);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    _homeOnly(tester);
    _oldBytes(repo);
    expect(repo.attempts, isEmpty);
    expect(repo.loads, hasLength(1));
  });

  for (final locale in ['en', 'tr']) {
    testWidgets('I010-R017 FI02 async pre-commit throw stays Home $locale',
        (tester) async {
      final repo = _FaultRepository()..fault = _Fault.asyncThrow;
      final stats = await _build(tester, repo,
          locale: locale, compact: locale == 'tr');
      final originalStats = stats.current.toJson();
      await _confirmNew(tester);
      await _failure(tester, repo, locale: locale);
      expect(stats.current.toJson(), originalStats);
      final play = find.byKey(_play);
      await tester.ensureVisible(play);
      await tester.pumpAndSettle();
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.byType(ClassicScreen), findsOneWidget);
      expect(find.text(locale == 'tr' ? 'SKOR 73' : 'SCORE 73'), findsOneWidget);
      expect(repo.loads.last.toJson(), _original().toJson());
      _oldBytes(repo);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('I010-R017 FI03 synchronous throw stays Home without exception',
      (tester) async {
    final repo = _FaultRepository()..fault = _Fault.syncThrow;
    await _build(tester, repo);
    await _confirmNew(tester);
    await _failure(tester, repo);
  });

  testWidgets('I010-R017 FI04 delayed save gates duplicate NEW GAME and PLAY',
      (tester) async {
    final repo = _FaultRepository()
      ..fault = _Fault.delayed
      ..gate = Completer<void>();
    await _build(tester, repo);
    await _confirmNew(tester);
    // Bounded pump: a legitimate progress indicator may keep animating.
    await tester.pump(const Duration(milliseconds: 400));
    _homeOnly(tester);
    _oldBytes(repo);
    expect(repo.attempts, hasLength(1));
    expect(repo.commits, isEmpty);
    expect(repo.loads, hasLength(1));
    expect(tester.widget<FilledButton>(find.byKey(_play)).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byKey(_newGame)).onPressed, isNull);
    repo.gate!.complete();
    await tester.pumpAndSettle();
    _fresh(tester, repo);
    expect(repo.attempts, hasLength(1));
    expect(repo.events, ['load', 'attempt', 'commit', 'load']);
  });

  testWidgets('I010-R017 FI05 retry commits once after failed save',
      (tester) async {
    final repo = _FaultRepository()..fault = _Fault.asyncThrow;
    await _build(tester, repo);
    await _confirmNew(tester);
    await _failure(tester, repo);
    repo.fault = _Fault.none;
    await _confirmNew(tester);
    await tester.pumpAndSettle();
    _fresh(tester, repo);
    expect(repo.attempts, hasLength(2));
    expect(repo.events, ['load', 'attempt', 'attempt', 'commit', 'load']);
    expect(find.text(_errorEn), findsNothing);
    Navigator.of(tester.element(find.byType(ClassicScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.text(_errorEn), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('I010-R017 FI06 storage unavailable does not replace old run',
      (tester) async {
    final repo = _FaultRepository()..fault = _Fault.unavailable;
    await _build(tester, repo);
    await _confirmNew(tester);
    await _failure(tester, repo);
  });

  testWidgets('I010-R017 FI06 null platform storage cannot expose replacement',
      (tester) async {
    const channel = MethodChannel('com.embasicgames.block_plasma_neon_grid/storage');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _build(tester, null);
    expect(find.byKey(_summary), findsNothing);
    expect(find.byKey(_newGame), findsNothing);
    expect(find.byType(ClassicScreen), findsNothing);
    expect(find.byKey(_play), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final succeeds in [false, true]) {
    testWidgets('I010-R017 FI07 dispose while pending success=$succeeds',
        (tester) async {
      final repo = _FaultRepository()
        ..fault = _Fault.delayed
        ..gate = Completer<void>();
      await _build(tester, repo);
      await _confirmNew(tester);
      await tester.pump(const Duration(milliseconds: 400));
      _homeOnly(tester);
      expect(repo.attempts, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      if (succeeds) {
        repo.gate!.complete();
      } else {
        repo.gate!.completeError(StateError('disposed pre-commit failure'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(ClassicScreen), findsNothing);
      expect(repo.attempts, hasLength(1));
      expect(repo.loads, hasLength(1));
      expect(repo.clears, 0);
      if (succeeds) {
        expect(repo.commits, hasLength(1));
        expect(repo.readPrimary().toJson(), repo.attempts.single.toJson());
        expect(repo.backup.readAsBytesSync(), repo.originalPrimary);
      } else {
        expect(repo.commits, isEmpty);
        _oldBytes(repo);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
