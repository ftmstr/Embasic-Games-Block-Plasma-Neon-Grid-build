import 'package:flutter/material.dart';

import '../../data/player_stats.dart';
import '../../design/tokens.dart';
import '../../domain/achievement_catalog.dart';
import '../../l10n/app_strings.dart';

Future<void> showStatsDialog(
  BuildContext context, {
  required PlayerStats stats,
  required AppStrings strings,
}) =>
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final unlockedSet = stats.unlockedBadges.toSet();
        return AlertDialog(
          scrollable: true,
          title: Text(strings.statsTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatRow(
                label: strings.statBestScore,
                value: '${stats.bestScore}',
                accent: PlasmaColors.cyan,
              ),
              _StatRow(
                label: strings.statGamesPlayed,
                value: '${stats.gamesPlayed}',
                accent: PlasmaColors.text,
              ),
              _StatRow(
                label: strings.statLinesCleared,
                value: '${stats.totalLinesCleared}',
                accent: PlasmaColors.lime,
              ),
              _StatRow(
                label: strings.statBlocksPlaced,
                value: '${stats.totalBlocksPlaced}',
                accent: PlasmaColors.text,
              ),
              _StatRow(
                label: strings.statHighestCombo,
                value: '${stats.highestCombo}x',
                accent: PlasmaColors.secondary,
              ),
              const Divider(height: 22),
              Text(
                '${strings.achievementsHeader} (${unlockedSet.length}/${AchievementCatalog.all.length})',
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: PlasmaColors.cyan,
                ),
              ),
              const SizedBox(height: 8),
              for (final badge in AchievementCatalog.all)
                _AchievementTile(
                  key: ValueKey('badge-${badge.wireId}'),
                  title: strings.achievementTitle(badge.wireId),
                  description: strings.achievementDescription(badge.wireId),
                  statusLabel: unlockedSet.contains(badge.wireId)
                      ? strings.unlockedBadgeTag
                      : strings.lockedBadgeTag,
                  unlocked: unlockedSet.contains(badge.wireId),
                ),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey('stats-dialog-close'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.closeLabel),
            ),
          ],
        );
      },
    );

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: PlasmaColors.secondary),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({
    super.key,
    required this.title,
    required this.description,
    required this.statusLabel,
    required this.unlocked,
  });

  final String title;
  final String description;
  final String statusLabel;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final accent = unlocked ? PlasmaColors.lime : PlasmaColors.secondary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PlasmaColors.surface.withValues(alpha: unlocked ? 0.9 : 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: unlocked ? 0.65 : 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            unlocked ? Icons.workspace_premium : Icons.lock_outline,
            color: accent,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: unlocked ? PlasmaColors.text : PlasmaColors.secondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PlasmaColors.secondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
