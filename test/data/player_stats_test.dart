import 'dart:io';

import 'package:block_plasma_neon_grid/data/player_stats.dart';
import 'package:block_plasma_neon_grid/domain/achievement_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PlayerStats defaults are immutable and JSON round-trips cleanly', () {
    const empty = PlayerStats();
    expect(empty.gamesPlayed, 0);
    expect(empty.totalLinesCleared, 0);
    expect(empty.totalBlocksPlaced, 0);
    expect(empty.highestCombo, 0);
    expect(empty.bestScore, 0);
    expect(empty.unlockedBadges, isEmpty);

    const populated = PlayerStats(
      gamesPlayed: 4,
      totalLinesCleared: 28,
      totalBlocksPlaced: 110,
      highestCombo: 3,
      bestScore: 520,
      unlockedBadges: ['first_clear', 'combo_streak_3', 'lines_25', 'century_100', 'neon_500'],
    );
    final decoded = PlayerStats.fromJson(populated.toJson());
    expect(decoded, equals(populated));
  });

  test('PlayerStats.fromJson rejects unsupported schemaVersion and corrupt fields', () {
    expect(
      () => PlayerStats.fromJson(<String, dynamic>{
        'schemaVersion': 99,
        'gamesPlayed': 0,
        'totalLinesCleared': 0,
        'totalBlocksPlaced': 0,
        'highestCombo': 0,
        'bestScore': 0,
        'unlockedBadges': <String>[],
      }),
      throwsFormatException,
    );
    expect(
      () => PlayerStats.fromJson(<String, dynamic>{
        'schemaVersion': 1,
        'gamesPlayed': -1,
        'totalLinesCleared': 0,
        'totalBlocksPlaced': 0,
        'highestCombo': 0,
        'bestScore': 0,
        'unlockedBadges': <String>[],
      }),
      throwsFormatException,
    );
    expect(
      () => PlayerStats.fromJson(<String, dynamic>{
        'schemaVersion': 1,
        'gamesPlayed': 1,
        'totalLinesCleared': 1,
        'totalBlocksPlaced': 1,
        'highestCombo': 1,
        'bestScore': 10,
        'unlockedBadges': <dynamic>[42],
      }),
      throwsFormatException,
    );
  });

  test('recordMove and recordGameOver unlock achievements without duplicates', () {
    const start = PlayerStats();
    final afterFirstClear = start.recordMove(
      placedCells: 4,
      clearedLines: 1,
      combo: 1,
      score: 18,
    );
    expect(afterFirstClear.totalBlocksPlaced, 4);
    expect(afterFirstClear.totalLinesCleared, 1);
    expect(afterFirstClear.highestCombo, 1);
    expect(afterFirstClear.bestScore, 18);
    expect(afterFirstClear.unlockedBadges, ['first_clear']);
    expect(afterFirstClear.newlyUnlockedSince(start), ['first_clear']);

    // Original instance must remain untouched.
    expect(start.totalBlocksPlaced, 0);
    expect(start.unlockedBadges, isEmpty);

    final afterBigRun = afterFirstClear.recordMove(
      placedCells: 5,
      clearedLines: 24,
      combo: 3,
      score: 540,
    );
    expect(afterBigRun.totalLinesCleared, 25);
    expect(afterBigRun.highestCombo, 3);
    expect(afterBigRun.bestScore, 540);
    expect(
      afterBigRun.unlockedBadges,
      ['first_clear', 'combo_streak_3', 'lines_25', 'century_100', 'neon_500'],
    );
    expect(
      afterBigRun.newlyUnlockedSince(afterFirstClear),
      ['combo_streak_3', 'lines_25', 'century_100', 'neon_500'],
    );

    final afterGameOver = afterBigRun.recordGameOver(score: 540);
    expect(afterGameOver.gamesPlayed, 1);
    expect(afterGameOver.unlockedBadges.length, AchievementCatalog.all.length);
  });

  test('FileStatsRepository persists atomically, recovers from backup, and clears cleanly', () async {
    final dir = await Directory.systemTemp.createTemp('bp_stats_test_');
    addTearDown(() => dir.delete(recursive: true));

    final repo = FileStatsRepository(dir);
    expect(await repo.load(), const PlayerStats());

    const first = PlayerStats(
      gamesPlayed: 1,
      totalLinesCleared: 3,
      totalBlocksPlaced: 12,
      highestCombo: 1,
      bestScore: 45,
      unlockedBadges: ['first_clear'],
    );
    await repo.save(first);
    expect(await repo.load(), first);

    const second = PlayerStats(
      gamesPlayed: 2,
      totalLinesCleared: 10,
      totalBlocksPlaced: 35,
      highestCombo: 3,
      bestScore: 150,
      unlockedBadges: ['first_clear', 'combo_streak_3', 'century_100'],
    );
    await repo.save(second);
    expect(await repo.load(), second);

    // Corrupt primary and ensure backup recovery returns `first`.
    await File('${dir.path}/${FileStatsRepository.primaryName}')
        .writeAsString('{corrupt-json', flush: true);
    expect(await repo.load(), first);

    // Clear removes all persisted artifacts cleanly.
    await repo.clear();
    expect(await repo.load(), const PlayerStats());
  });

  test('AchievementCatalog handles catalog lookups and order deterministically', () {
    expect(AchievementCatalog.byWireId('first_clear')?.id, AchievementId.firstClear);
    expect(AchievementCatalog.byWireId('unknown_badge'), isNull);
    final unlocked = AchievementCatalog.evaluateUnlocked(
      totalLinesCleared: 2,
      highestCombo: 3,
      bestScore: 100,
    );
    expect(unlocked, ['first_clear', 'combo_streak_3', 'century_100']);
  });

  test('FileStatsRepository falls back to defaults on oversized or double-corrupt files', () async {
    final dir = await Directory.systemTemp.createTemp('bp_stats_corrupt_');
    addTearDown(() => dir.delete(recursive: true));

    final repo = FileStatsRepository(dir);
    await File('${dir.path}/${FileStatsRepository.primaryName}')
        .writeAsString('x' * (FileStatsRepository.maxStatsBytes + 128), flush: true);
    await File('${dir.path}/${FileStatsRepository.backupName}')
        .writeAsString('{bad', flush: true);

    expect(await repo.load(), const PlayerStats());

    await repo.save(const PlayerStats(bestScore: 88, totalBlocksPlaced: 14));
    expect((await repo.load()).bestScore, 88);
  });

  test('PlayerStats.mergeWith merges early session deltas onto loaded lifetime stats', () {
    const lifetime = PlayerStats(
      gamesPlayed: 5,
      totalLinesCleared: 20,
      totalBlocksPlaced: 80,
      highestCombo: 2,
      bestScore: 300,
      unlockedBadges: ['first_clear', 'century_100'],
    );
    const earlySessionDelta = PlayerStats(
      gamesPlayed: 1,
      totalLinesCleared: 5,
      totalBlocksPlaced: 12,
      highestCombo: 3,
      bestScore: 140,
      unlockedBadges: ['first_clear', 'combo_streak_3', 'century_100'],
    );
    final merged = lifetime.mergeWith(earlySessionDelta);
    expect(merged.gamesPlayed, 6);
    expect(merged.totalLinesCleared, 25);
    expect(merged.totalBlocksPlaced, 92);
    expect(merged.highestCombo, 3);
    expect(merged.bestScore, 300);
    expect(
      merged.unlockedBadges,
      ['first_clear', 'combo_streak_3', 'lines_25', 'century_100'],
    );
  });
}
