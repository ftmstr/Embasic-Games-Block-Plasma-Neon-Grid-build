import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/game_repository.dart';
import 'package:block_plasma_neon_grid/data/player_stats.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';

const captureSeed = 314159;
const _frameKey = ValueKey<String>('d007-frame');

class CaptureRepository implements GameRepository {
  CaptureRepository(this.snapshot);
  GameState? snapshot;
  int loads = 0;
  final saves = <Map<String, Object?>>[];
  @override
  Future<LoadResult> load() async {
    loads++;
    return snapshot == null
        ? const LoadResult(LoadStatus.empty)
        : LoadResult(LoadStatus.loaded, snapshot);
  }
  @override
  Future<void> save(GameState state) async {
    saves.add(state.toJson());
    snapshot = state;
  }
  @override
  Future<void> clear() async { snapshot = null; }
}

void _viewport(WidgetTester t) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(393, 873);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Future<GameState> _open(WidgetTester t, CaptureRepository repo) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
  await t.pumpWidget(RepaintBoundary(key: _frameKey,
    child: BlockPlasmaApp(repository: repo,
      settingsRepository: StartupSettingsFixture(const AppSettings()),
      statsRepository: StartupStatsFixture(const PlayerStats()))));
  await t.pumpAndSettle();
  expect(find.text('PLAY'), findsOneWidget);
  await t.tap(find.text('PLAY'));
  await t.pumpAndSettle();
  expect(find.byType(ClassicScreen), findsOneWidget);
  expect(find.byType(DragTarget<int>), findsNWidgets(64));
  expect(find.byType(LongPressDraggable<int>), findsNWidgets(3));
  expect(find.text('SCORE 0'), findsOneWidget);
  expect(find.text('BEST 0'), findsOneWidget);
  expect(t.takeException(), isNull);
  return (t.state(find.byType(ClassicScreen)) as dynamic).state as GameState;
}

Future<Uint8List> _png(WidgetTester t) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_frameKey));
  expect(boundary.debugNeedsPaint, isFalse);
  final image = boundary.toImageSync(pixelRatio: 1);
  try {
    expect(image.width, 393);
    expect(image.height, 873);
    return (await t.runAsync(() async {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return Uint8List.fromList(bytes.buffer.asUint8List(
          bytes.offsetInBytes, bytes.lengthInBytes));
    }))!;
  } finally { image.dispose(); }
}

Map<String, Object?> _expected() => {
  'schemaVersion': 1,
  'board': List<int?>.filled(64, null),
  'tray': ['j3', 'long4_h', 'long4_h'],
  'score': 0, 'bestScore': 0, 'combo': 0,
  'rngState': 367923012, 'turnId': 0, 'gameOver': false,
};

void main() {
  testWidgets('D007 fixed initial snapshot repeated full PNG and nine fields',
      (t) async {
    _viewport(t);
    final expected = _expected();
    final outputs = <Uint8List>[];
    final states = <Map<String, Object?>>[];
    for (var i = 0; i < 2; i++) {
      final fixture = GameEngine.newGame(seed: captureSeed);
      expect(fixture.toJson(), expected);
      final repo = CaptureRepository(fixture);
      final actual = await _open(t, repo);
      expect(actual.toJson(), expected);
      expect(repo.loads, greaterThanOrEqualTo(2));
      expect(repo.saves, isEmpty);
      outputs.add(await _png(t));
      states.add(actual.toJson());
    }
    expect(outputs[0], orderedEquals(outputs[1]));
    expect(states[0], states[1]);
    debugPrint('D007-FIXED seed=$captureSeed state=${jsonEncode(states[0])} '
        'repeat_png_bytes=${outputs[0].length} equal=true');
    // Independent processes can set separate output directories; no capture
    // occurs during ordinary automated tests.
    final output = Platform.environment['BP_D007_CAPTURE_DIR'];
    if (output != null) {
      final dir = Directory(output)..createSync(recursive: true);
      for (var i = 0; i < 2; i++) {
        File('${dir.path}/start-${i+1}.png').writeAsBytesSync(outputs[i]);
        File('${dir.path}/state-${i+1}.json').writeAsStringSync(
            '${jsonEncode(states[i])}\n');
      }
      File('${dir.path}/capture-contract.json').writeAsStringSync(
        jsonEncode({'seed': captureSeed,'viewport':[393,873],
          'pixelRatio':1,'settings':const AppSettings().toJson(),
          'stats':const PlayerStats().toJson(),
          'theme':'BlockPlasmaApp production theme',
          'font':'Flutter test font, not device typography'}));
    }
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });

  testWidgets('D007 natural empty repository still starts and saves real state',
      (t) async {
    _viewport(t);
    final repo = CaptureRepository(null);
    final actual = await _open(t, repo);
    expect(actual.board, everyElement(isNull));
    expect(actual.tray, everyElement(isNotNull));
    expect(actual.turnId, 0);
    expect(actual.gameOver, isFalse);
    expect(repo.saves, hasLength(1));
    expect(repo.saves.single, actual.toJson());
    expect(actual.toJson().keys, unorderedEquals(_expected().keys));
    debugPrint('D007-NATURAL state=${jsonEncode(actual.toJson())}');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });

  testWidgets('D007 different explicit seed changes actual tray pixels',
      (t) async {
    _viewport(t);
    final a = await _open(t, CaptureRepository(GameEngine.newGame(seed: captureSeed)));
    final first = await _png(t);
    final b = await _open(t, CaptureRepository(GameEngine.newGame(seed: captureSeed+1)));
    final second = await _png(t);
    expect(a.tray.map((p)=>p!.id).toList(), isNot(b.tray.map((p)=>p!.id).toList()));
    expect(first, isNot(orderedEquals(second)));
    debugPrint('D007-NEGATIVE different seed changes full PNG');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
