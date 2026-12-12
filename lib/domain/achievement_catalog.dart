/// Offline neon achievement definitions. Pure Dart: no Flutter or storage imports.
library;

enum AchievementId {
  firstClear,
  comboStreak3,
  lines25,
  century100,
  neon500,
}

class AchievementDefinition {
  const AchievementDefinition({
    required this.id,
    required this.wireId,
    required this.targetValue,
  });

  final AchievementId id;
  final String wireId;
  final int targetValue;

  bool isSatisfied({
    required int totalLinesCleared,
    required int highestCombo,
    required int bestScore,
  }) =>
      switch (id) {
        AchievementId.firstClear => totalLinesCleared >= targetValue,
        AchievementId.comboStreak3 => highestCombo >= targetValue,
        AchievementId.lines25 => totalLinesCleared >= targetValue,
        AchievementId.century100 => bestScore >= targetValue,
        AchievementId.neon500 => bestScore >= targetValue,
      };
}

class AchievementCatalog {
  static const List<AchievementDefinition> all = <AchievementDefinition>[
    AchievementDefinition(
      id: AchievementId.firstClear,
      wireId: 'first_clear',
      targetValue: 1,
    ),
    AchievementDefinition(
      id: AchievementId.comboStreak3,
      wireId: 'combo_streak_3',
      targetValue: 3,
    ),
    AchievementDefinition(
      id: AchievementId.lines25,
      wireId: 'lines_25',
      targetValue: 25,
    ),
    AchievementDefinition(
      id: AchievementId.century100,
      wireId: 'century_100',
      targetValue: 100,
    ),
    AchievementDefinition(
      id: AchievementId.neon500,
      wireId: 'neon_500',
      targetValue: 500,
    ),
  ];

  static AchievementDefinition? byWireId(String wireId) {
    for (final item in all) {
      if (item.wireId == wireId) return item;
    }
    return null;
  }

  static List<String> evaluateUnlocked({
    required int totalLinesCleared,
    required int highestCombo,
    required int bestScore,
    Iterable<String> existing = const <String>[],
  }) {
    final unlockedSet = <String>{
      for (final id in existing)
        if (byWireId(id) != null) id,
    };
    for (final item in all) {
      if (item.isSatisfied(
        totalLinesCleared: totalLinesCleared,
        highestCombo: highestCombo,
        bestScore: bestScore,
      )) {
        unlockedSet.add(item.wireId);
      }
    }
    return List<String>.unmodifiable([
      for (final item in all)
        if (unlockedSet.contains(item.wireId)) item.wireId,
    ]);
  }
}
