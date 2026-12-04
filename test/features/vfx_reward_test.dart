import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:block_plasma_neon_grid/domain/game_engine.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ui/classic_move_durability_test.dart' as h;

const _size = 320;
final _capture = Platform.environment['BP_VFX_REWARD_CAPTURE'] == '1';

GameState _row({int combo = 0, int best = 3000}) => GameState(
  board: List<int?>.generate(64, (i) => i < 7 ? 1 : null),
  tray: List<Piece?>.filled(3, PieceCatalog.byId('single')),
  score: 73, bestScore: best, combo: combo, rngState: 9, turnId: 4,
);

// Sample the actual ClassicScreen painter at the fake-clock instant.
// Encode only after the complete timeline (same contract as VFX02).
class _Frames {
  final _pictures = <String, ui.Picture>{};
  void sample(WidgetTester t, String name) {
    final recorder = ui.PictureRecorder();
    h.painter(t).paint(Canvas(recorder), const Size(320, 320));
    _pictures[name] = recorder.endRecording();
  }

  Future<Map<String, Uint8List>> decode(WidgetTester t) async {
    final result = await t.runAsync(() async {
      final out = <String, Uint8List>{};
      for (final entry in _pictures.entries) {
        final image = entry.value.toImageSync(_size, _size);
        try {
          final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          out[entry.key] = Uint8List.fromList(raw.buffer.asUint8List(
              raw.offsetInBytes, raw.lengthInBytes));
          if (_capture) {
            final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            Directory('vfx-reward-frames').createSync(recursive: true);
            File('vfx-reward-frames/${entry.key}.png').writeAsBytesSync(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
          }
        } finally {
          image.dispose();
        }
      }
      return out;
    });
    return result!;
  }

  void dispose() {
    for (final p in _pictures.values) {
      p.dispose();
    }
  }
}

int _count(Uint8List bytes, bool Function(int, int, int) match,
    {bool rim = false}) {
  var count = 0;
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      if (rim && x >= 6 && x < 314 && y >= 6 && y < 314) continue;
      final i = (y * _size + x) * 4;
      if (match(bytes[i], bytes[i + 1], bytes[i + 2])) count++;
    }
  }
  return count;
}

bool _pink(int r, int g, int b) => r > g + 20 && r > b + 10;
bool _gold(int r, int g, int b) => r > g + 10 && g > b + 20;

Future<void> _advance(WidgetTester t, int ms) async {
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
  expect(h.painter(t).effect!.isIdle, isFalse);
}

void main() {
  testWidgets('VFX03 T04 real combo tiers differ without score mutation', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    for (final tier in [2, 3, 4]) {
      final game = h.Harness(_row(combo: tier - 1));
      await h.mount(t, game);
      final expected = game.candidate(7);
      expect(expected.state.combo, tier);
      expect(expected.scoreDelta, 85 + tier * 20);
      expect(expected.state.gameOver, isFalse);
      await h.move(t, 7);
      await _advance(t, 165);
      expect(h.painter(t).effect!.particles.length, lessThanOrEqualTo(64));
      frames.sample(t, 'combo-$tier-165ms');
      h.committed(t, game, expected, cue: GameFeedbackEvent.combo);
      await t.pumpAndSettle();
      expect(h.painter(t).effect!.isIdle, isTrue);
      frames.sample(t, 'combo-$tier-settled');
      await h.unmount(t);
    }
    final p = await frames.decode(t);
    expect(p['combo-2-165ms'], isNot(equals(p['combo-3-165ms'])),
        reason: 'actual streak2 and streak3 must have distinct palettes');
    expect(p['combo-3-165ms'], isNot(equals(p['combo-4-165ms'])));
    expect(_count(p['combo-3-165ms']!, _pink), greaterThan(50));
    expect(_count(p['combo-4-165ms']!, _gold), greaterThan(50));
    expect(p['combo-2-settled'], p['combo-4-settled']);
  });

  testWidgets('VFX03 T05 T07 record after ACK once per route no restore replay', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    final game = h.Harness(_row(best: 95));
    game.repo.fault = h.Fault.delayed;
    game.repo.gate = Completer<void>();
    await h.mount(t, game);
    await h.move(t, 7);
    h.uncommitted(t, game);
    frames.sample(t, 'record-pending');
    final expected = game.candidate(7);
    game.repo.gate!.complete();
    await _advance(t, 165);
    h.committed(t, game, expected, cue: GameFeedbackEvent.lineClear);
    frames.sample(t, 'record-165ms');
    await t.pumpAndSettle();
    frames.sample(t, 'record-settled');
    game.repo.fault = h.Fault.none;
    await h.move(t, 40, slot: 1);
    await _advance(t, 35);
    frames.sample(t, 'record-next-035ms');
    expect(game.repo.commits, hasLength(2));
    expect(game.audio, [GameFeedbackEvent.lineClear, GameFeedbackEvent.place]);
    expect(game.haptics, game.audio);
    await t.pumpAndSettle();
    final saved = game.disk;
    await h.unmount(t);
    final restored = h.Harness(saved);
    await h.mount(t, restored);
    expect(h.painter(t).effect!.isIdle, isTrue);
    expect(restored.audio, isEmpty);
    expect(restored.haptics, isEmpty);
    frames.sample(t, 'record-restored');
    await h.unmount(t);
    final p = await frames.decode(t);
    expect(_count(p['record-pending']!, _gold, rim: true), 0);
    expect(_count(p['record-165ms']!, _gold, rim: true), greaterThan(50));
    for (final name in ['record-settled','record-next-035ms','record-restored']) {
      expect(_count(p[name]!, _gold, rim: true), 0, reason: name);
    }
  });

  testWidgets('VFX03 T08 T09 failed record retry publishes same candidate once', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    final game = h.Harness(_row(best: 95, combo: 1));
    game.repo.fault = h.Fault.asyncThrow;
    await h.mount(t, game);
    await h.move(t, 7);
    await h.failed(t, game);
    frames.sample(t, 'record-failed');
    game.repo.fault = h.Fault.none;
    await h.click(t, find.byKey(h.retryKey));
    await _advance(t, 165);
    expect(identical(game.repo.attempts[0], game.repo.attempts[1]), isTrue);
    h.committed(t, game, game.candidate(7), cue: GameFeedbackEvent.combo);
    frames.sample(t, 'record-over-combo-165ms');
    await t.pumpAndSettle();
    await h.unmount(t);
    final p = await frames.decode(t);
    expect(_count(p['record-failed']!, _gold, rim: true), 0);
    expect(_count(p['record-over-combo-165ms']!, _gold, rim: true), greaterThan(50));
  });

  testWidgets('VFX03 T06 terminal overrides record and never replays on restore', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    final game = h.Harness(h.terminal());
    await h.mount(t, game);
    final expected = game.candidate(63);
    expect(expected.state.gameOver, isTrue);
    expect(expected.state.bestScore, 104);
    await h.move(t, 63);
    await _advance(t, 35);
    h.committed(t, game, expected, cue: GameFeedbackEvent.gameOver);
    frames.sample(t, 'overload-035ms');
    await t.pumpAndSettle();
    frames.sample(t, 'overload-settled');
    await h.unmount(t);
    final restored = h.Harness(expected.state);
    await h.mount(t, restored);
    h.ui(t, expected.state);
    expect(restored.audio, isEmpty);
    expect(restored.haptics, isEmpty);
    expect(h.painter(t).effect!.isIdle, isTrue);
    frames.sample(t, 'overload-restored');
    await h.unmount(t);
    final p = await frames.decode(t);
    expect(_count(p['overload-035ms']!, _pink, rim: true), greaterThan(50));
    expect(_count(p['overload-035ms']!, _gold, rim: true), 0);
    expect(p['overload-settled'], p['overload-restored']);
  });

  testWidgets('VFX03 T15 Calm record stays within zero particle static fade', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    final game = h.Harness(_row(best: 95));
    await h.mount(t, game, calm: true);
    await h.move(t, 7);
    await _advance(t, 45);
    final effect = h.painter(t).effect!;
    expect(effect.reduceMotion, isTrue);
    expect(effect.particles, isEmpty);
    frames.sample(t, 'record-calm-045ms');
    await t.pump(const Duration(milliseconds: 45));
    expect(h.painter(t).effect!.isIdle, isTrue);
    frames.sample(t, 'record-calm-090ms');
    h.committed(t, game, game.candidate(7), cue: GameFeedbackEvent.lineClear);
    await h.unmount(t);
    final p = await frames.decode(t);
    expect(_count(p['record-calm-045ms']!, _gold, rim: true), greaterThan(50));
    expect(_count(p['record-calm-090ms']!, _gold, rim: true), 0);
  });

  testWidgets('VFX03 T13 60 unique cells remain bounded without changing engine', (t) async {
    h.screen(t);
    final frames = _Frames();
    addTearDown(frames.dispose);
    final s = GameState(
      board: List<int?>.generate(64, (i) => [7,56,63].contains(i) ? null : 2),
      tray: ['single','square2','square2'].map(PieceCatalog.byId).toList(),
      score: 99, bestScore: 3000, combo: 2, rngState: 12, turnId: 10,
    );
    final game = h.Harness(s);
    final expected = game.candidate(63);
    expect(expected.clearedCells, 60);
    expect(expected.scoreDelta, 940);
    expect(expected.state.combo, 3);
    expect(expected.state.gameOver, isFalse);
    await h.mount(t, game);
    await h.move(t, 63);
    await _advance(t, 165);
    final effect = h.painter(t).effect!;
    expect(effect.clearedCells.toSet(), hasLength(60));
    expect(effect.particles, hasLength(60));
    frames.sample(t, 'combo-60cells-165ms');
    h.committed(t, game, expected, cue: GameFeedbackEvent.combo);
    await t.pumpAndSettle();
    await h.unmount(t);
    final p = await frames.decode(t);
    expect(_count(p['combo-60cells-165ms']!, _pink), greaterThan(50));
  });
}
