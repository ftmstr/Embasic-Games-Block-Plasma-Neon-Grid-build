import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:block_plasma_neon_grid/design/neon_board_painter.dart';
import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/animation_director.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 320;
final _capture = Platform.environment['BP_VFX_CAPTURE'] == '1';

GameState _fixture({bool cross = false, bool row = false}) {
  final board = List<int?>.filled(64, null);
  if (cross) {
    for (var i = 0; i < 8; i++) {
      board[24 + i] = 1;
      board[i * 8 + 3] = 1;
    }
    board[27] = null;
  } else if (row) {
    for (var i = 0; i < 7; i++) {
      board[24 + i] = 1;
    }
  } else {
    board[0] = 1;
  }
  return GameState(
    board: board,
    tray: ['single', 'double_h', 'triple_v'].map(PieceCatalog.byId).toList(),
    score: 73, bestScore: 100, combo: 0, rngState: 314159265, turnId: 9,
  );
}

MoveResult _move(GameState s, int cell) => GameEngine.applyMove(s, MoveAction(
    trayIndex: 0, row: cell ~/ 8, col: cell % 8, expectedTurnId: s.turnId));

Future<Uint8List> _frame(WidgetTester tester, BoardAnimationDirector director,
    GameState s, String name) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    NeonBoardPainter(cells: s.board, animationDirector: director)
        .paint(canvas, const Size.square(_size.toDouble()));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_size, _size);
    try {
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      if (_capture) {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        Directory('vfx-frames').createSync(recursive: true);
        File('vfx-frames/$name.png').writeAsBytesSync(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
      }
      return Uint8List.fromList(
          raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes));
    } finally {
      image.dispose();
      picture.dispose();
    }
  });
  return result!;
}

int _diff(Uint8List a, Uint8List b, {bool outsideLastCell = false}) {
  var count = 0;
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      if (outsideLastCell && x >= 280 && y >= 280) continue;
      final i = (y * _size + x) * 4;
      if (a[i] != b[i] || a[i + 1] != b[i + 1] || a[i + 2] != b[i + 2]) count++;
    }
  }
  return count;
}

int _violetPixels(Uint8List data) {
  var count = 0;
  for (var i = 0; i < data.length; i += 4) {
    if (data[i] > data[i + 1] + 10 && data[i + 2] > data[i + 1] + 20) count++;
  }
  return count;
}

void main() {
  testWidgets('VFX02 T01 Snap local halo and exact 110ms settled frame', (t) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);
    final s = _fixture();
    final r = _move(s, 63);
    expect(r.accepted, isTrue);
    expect(r.state.score, 78);
    expect(r.state.turnId, 10);
    final idle = await _frame(t, director, r.state, 'snap-idle');
    director.trigger(r, reduceMotion: false);
    await t.pump();
    await _frame(t, director, r.state, 'snap-000ms');
    await t.pump(const Duration(milliseconds: 35));
    final halo = await _frame(t, director, r.state, 'snap-035ms');
    expect(_diff(idle, halo, outsideLastCell: true), greaterThan(20),
        reason: 'Plasma Snap halo must extend locally beyond the settled cell');
    expect(director.effect.particles, isEmpty);
    await t.pump(const Duration(milliseconds: 35));
    await _frame(t, director, r.state, 'snap-070ms');
    await t.pump(const Duration(milliseconds: 40));
    expect(director.isAnimating, isFalse);
    expect(director.effect.isIdle, isTrue);
    final end = await _frame(t, director, r.state, 'snap-110ms');
    expect(end, idle);
    expect(s.board[63], isNull);
  });

  testWidgets('VFX02 T02 Sweep multicolor moving gradient and exact 330ms settle', (t) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);
    final s = _fixture(row: true);
    final r = _move(s, 31);
    expect(r.accepted, isTrue);
    expect(r.clearedCells, 8);
    expect(r.state.score, 178);
    final idle = await _frame(t, director, r.state, 'sweep-idle');
    director.trigger(r, reduceMotion: false);
    await t.pump();
    await _frame(t, director, r.state, 'sweep-000ms');
    await t.pump(const Duration(milliseconds: 40));
    await _frame(t, director, r.state, 'sweep-040ms');
    await t.pump(const Duration(milliseconds: 40));
    final first = await _frame(t, director, r.state, 'sweep-080ms');
    await t.pump(const Duration(milliseconds: 85));
    final mid = await _frame(t, director, r.state, 'sweep-165ms');
    expect(_violetPixels(mid), greaterThan(50),
        reason: 'cyan-origin clear must visibly include violet gradient pixels');
    expect(_diff(first, mid), greaterThan(100));
    await t.pump(const Duration(milliseconds: 85));
    await _frame(t, director, r.state, 'sweep-250ms');
    await t.pump(const Duration(milliseconds: 80));
    expect(director.isAnimating, isFalse);
    expect(await _frame(t, director, r.state, 'sweep-330ms'), idle);
    expect(s.board[24], 1);
  });

  testWidgets('VFX02 T03 cross clear union and frozen bounded particles', (t) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);
    final s = _fixture(cross: true);
    final r = _move(s, 27);
    expect(r.clearedRows, 1);
    expect(r.clearedColumns, 1);
    expect(r.clearedCells, 15);
    director.trigger(r, reduceMotion: false);
    final e = director.effect;
    expect(e.clearedCells.toSet(), hasLength(15));
    expect(e.clearedCells, hasLength(15));
    expect(e.particles.length, lessThanOrEqualTo(64));
    await t.pump();
    await t.pump(const Duration(milliseconds: 165));
    expect(identical(director.effect.particles, e.particles), isTrue);
    await _frame(t, director, r.state, 'cross-165ms');
    director.cancel();
    expect(director.effect, BoardEffectState.idle);
  });

  for (final clear in [false, true]) {
    testWidgets('VFX02 T15 calm no particles no traveling halo clear=$clear', (t) async {
      final director = BoardAnimationDirector(vsync: const TestVSync());
      addTearDown(director.dispose);
      final s = _fixture(row: clear);
      final r = _move(s, clear ? 31 : 63);
      final idle = await _frame(t, director, r.state, clear ? 'calm-sweep-idle' : 'calm-snap-idle');
      director.trigger(r, reduceMotion: true);
      await t.pump();
      final half = clear ? 45 : 35;
      await t.pump(Duration(milliseconds: half));
      expect(director.effect.particles, isEmpty);
      final frame = await _frame(t, director, r.state, clear ? 'calm-sweep-045ms' : 'calm-snap-035ms');
      expect(_violetPixels(frame), 0);
      if (!clear) {
        expect(_diff(idle, frame, outsideLastCell: true), 0);
      }
      await t.pump(Duration(milliseconds: half));
      expect(director.effect.isIdle, isTrue);
      expect(director.isAnimating, isFalse);
    });
  }

  testWidgets('VFX02 T21 deterministic replay same time and immutable engine', (t) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);
    final s = _fixture(cross: true);
    final before = s.toJson();
    final r = _move(s, 27);
    final after = r.state.toJson();
    director.trigger(r, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 165));
    final first = await _frame(t, director, r.state, 'replay-a-165ms');
    director.cancel();
    director.trigger(r, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 165));
    final second = await _frame(t, director, r.state, 'replay-b-165ms');
    expect(second, first);
    expect(s.toJson(), before);
    expect(r.state.toJson(), after);
    director.cancel();
  });

  testWidgets('VFX02 T10 rejected move never starts success effect', (t) async {
    final director = BoardAnimationDirector(vsync: const TestVSync());
    addTearDown(director.dispose);
    final s = _fixture();
    final r = _move(s, 0);
    expect(r.accepted, isFalse);
    director.trigger(r, reduceMotion: false);
    expect(director.effect, BoardEffectState.idle);
    expect(director.isAnimating, isFalse);
  });
}
