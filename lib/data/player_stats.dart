import 'dart:convert';
import 'dart:io';

import '../domain/achievement_catalog.dart';

bool _stringListEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Immutable offline player lifetime statistics & unlocked achievements.
class PlayerStats {
  const PlayerStats({
    this.schemaVersion = currentSchemaVersion,
    this.gamesPlayed = 0,
    this.totalLinesCleared = 0,
    this.totalBlocksPlaced = 0,
    this.highestCombo = 0,
    this.bestScore = 0,
    this.unlockedBadges = const <String>[],
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final int gamesPlayed;
  final int totalLinesCleared;
  final int totalBlocksPlaced;
  final int highestCombo;
  final int bestScore;
  final List<String> unlockedBadges;

  PlayerStats copyWith({
    int? gamesPlayed,
    int? totalLinesCleared,
    int? totalBlocksPlaced,
    int? highestCombo,
    int? bestScore,
    List<String>? unlockedBadges,
  }) =>
      PlayerStats(
        schemaVersion: schemaVersion,
        gamesPlayed: gamesPlayed ?? this.gamesPlayed,
        totalLinesCleared: totalLinesCleared ?? this.totalLinesCleared,
        totalBlocksPlaced: totalBlocksPlaced ?? this.totalBlocksPlaced,
        highestCombo: highestCombo ?? this.highestCombo,
        bestScore: bestScore ?? this.bestScore,
        unlockedBadges: unlockedBadges == null
            ? this.unlockedBadges
            : List<String>.unmodifiable(unlockedBadges),
      );

  PlayerStats recordMove({
    required int placedCells,
    required int clearedLines,
    required int combo,
    required int score,
  }) {
    final safePlaced = placedCells > 0 ? placedCells : 0;
    final safeCleared = clearedLines > 0 ? clearedLines : 0;
    final safeCombo = combo > 0 ? combo : 0;
    final safeScore = score > 0 ? score : 0;

    final nextLines = totalLinesCleared + safeCleared;
    final nextBlocks = totalBlocksPlaced + safePlaced;
    final nextHighestCombo =
        safeCombo > highestCombo ? safeCombo : highestCombo;
    final nextBestScore = safeScore > bestScore ? safeScore : bestScore;
    final nextBadges = AchievementCatalog.evaluateUnlocked(
      totalLinesCleared: nextLines,
      highestCombo: nextHighestCombo,
      bestScore: nextBestScore,
      existing: unlockedBadges,
    );

    return PlayerStats(
      schemaVersion: schemaVersion,
      gamesPlayed: gamesPlayed,
      totalLinesCleared: nextLines,
      totalBlocksPlaced: nextBlocks,
      highestCombo: nextHighestCombo,
      bestScore: nextBestScore,
      unlockedBadges: nextBadges,
    );
  }

  PlayerStats recordGameOver({required int score}) {
    final safeScore = score > 0 ? score : 0;
    final nextBest = safeScore > bestScore ? safeScore : bestScore;
    final nextBadges = AchievementCatalog.evaluateUnlocked(
      totalLinesCleared: totalLinesCleared,
      highestCombo: highestCombo,
      bestScore: nextBest,
      existing: unlockedBadges,
    );
    return PlayerStats(
      schemaVersion: schemaVersion,
      gamesPlayed: gamesPlayed + 1,
      totalLinesCleared: totalLinesCleared,
      totalBlocksPlaced: totalBlocksPlaced,
      highestCombo: highestCombo,
      bestScore: nextBest,
      unlockedBadges: nextBadges,
    );
  }

  PlayerStats mergeWith(PlayerStats delta) {
    final nextGames = gamesPlayed + delta.gamesPlayed;
    final nextLines = totalLinesCleared + delta.totalLinesCleared;
    final nextBlocks = totalBlocksPlaced + delta.totalBlocksPlaced;
    final nextCombo =
        delta.highestCombo > highestCombo ? delta.highestCombo : highestCombo;
    final nextBest = delta.bestScore > bestScore ? delta.bestScore : bestScore;
    final nextBadges = AchievementCatalog.evaluateUnlocked(
      totalLinesCleared: nextLines,
      highestCombo: nextCombo,
      bestScore: nextBest,
      existing: <String>[...unlockedBadges, ...delta.unlockedBadges],
    );
    return PlayerStats(
      schemaVersion: schemaVersion,
      gamesPlayed: nextGames,
      totalLinesCleared: nextLines,
      totalBlocksPlaced: nextBlocks,
      highestCombo: nextCombo,
      bestScore: nextBest,
      unlockedBadges: nextBadges,
    );
  }

  List<String> newlyUnlockedSince(PlayerStats previous) {
    final prev = previous.unlockedBadges.toSet();
    return List<String>.unmodifiable([
      for (final badge in unlockedBadges)
        if (!prev.contains(badge)) badge,
    ]);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': schemaVersion,
        'gamesPlayed': gamesPlayed,
        'totalLinesCleared': totalLinesCleared,
        'totalBlocksPlaced': totalBlocksPlaced,
        'highestCombo': highestCombo,
        'bestScore': bestScore,
        'unlockedBadges': unlockedBadges,
      };

  static int _nonNegInt(Object? raw, String field) {
    if (raw is! int || raw < 0) {
      throw FormatException('Invalid stats $field');
    }
    return raw;
  }

  factory PlayerStats.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version is! int) {
      throw const FormatException('Invalid stats schemaVersion');
    }
    if (version != currentSchemaVersion) {
      throw const FormatException('Unsupported stats version');
    }
    final rawBadges = json['unlockedBadges'];
    if (rawBadges is! List<dynamic>) {
      throw const FormatException('Invalid unlockedBadges');
    }
    final badgeStrings = <String>[];
    for (final entry in rawBadges) {
      if (entry is! String) {
        throw const FormatException('Invalid unlockedBadges item');
      }
      if (AchievementCatalog.byWireId(entry) != null &&
          !badgeStrings.contains(entry)) {
        badgeStrings.add(entry);
      }
    }
    return PlayerStats(
      schemaVersion: version,
      gamesPlayed: _nonNegInt(json['gamesPlayed'], 'gamesPlayed'),
      totalLinesCleared:
          _nonNegInt(json['totalLinesCleared'], 'totalLinesCleared'),
      totalBlocksPlaced:
          _nonNegInt(json['totalBlocksPlaced'], 'totalBlocksPlaced'),
      highestCombo: _nonNegInt(json['highestCombo'], 'highestCombo'),
      bestScore: _nonNegInt(json['bestScore'], 'bestScore'),
      unlockedBadges: List<String>.unmodifiable(badgeStrings),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerStats &&
          other.schemaVersion == schemaVersion &&
          other.gamesPlayed == gamesPlayed &&
          other.totalLinesCleared == totalLinesCleared &&
          other.totalBlocksPlaced == totalBlocksPlaced &&
          other.highestCombo == highestCombo &&
          other.bestScore == bestScore &&
          _stringListEquals(other.unlockedBadges, unlockedBadges);

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        gamesPlayed,
        totalLinesCleared,
        totalBlocksPlaced,
        highestCombo,
        bestScore,
        Object.hashAll(unlockedBadges),
      );
}

abstract class StatsRepository {
  Future<PlayerStats> load();
  Future<void> save(PlayerStats stats);
  Future<void> clear();
}

/// Atomic local JSON stats store with backup recovery. Never throws on load.
class FileStatsRepository implements StatsRepository {
  FileStatsRepository(this.directory);

  static const primaryName = 'player-stats.json';
  static const backupName = 'player-stats.backup.json';
  static const pendingName = 'player-stats.pending.json';
  static const maxStatsBytes = 8 * 1024;

  final Directory directory;
  Future<void> _tail = Future<void>.value();

  File get _primary => File('${directory.path}/$primaryName');
  File get _backup => File('${directory.path}/$backupName');
  File get _pending => File('${directory.path}/$pendingName');

  Future<PlayerStats?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      if (await file.length() > maxStatsBytes) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return PlayerStats.fromJson(decoded);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<PlayerStats> load() async {
    await _tail;
    final primary = await _read(_primary);
    if (primary != null) return primary;
    final backup = await _read(_backup);
    if (backup != null) return backup;
    return const PlayerStats();
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final pending = _tail.then((_) => operation());
    _tail = pending.then((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  @override
  Future<void> save(PlayerStats stats) => _enqueue(() async {
        await directory.create(recursive: true);
        final primaryValid = await _read(_primary) != null;
        await _pending.writeAsString(jsonEncode(stats.toJson()), flush: true);
        if (primaryValid) {
          if (await _backup.exists()) await _backup.delete();
          await _primary.rename(_backup.path);
        } else if (await _primary.exists()) {
          await _primary.delete();
        }
        await _pending.rename(_primary.path);
      });

  @override
  Future<void> clear() => _enqueue(() async {
        for (final file in [_pending, _primary, _backup]) {
          if (await file.exists()) await file.delete();
        }
      });
}
