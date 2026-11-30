import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/player_stats.dart';
import '../../design/tokens.dart';
import '../../l10n/app_strings.dart';
import '../stats/stats_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.stats,
    this.onViewStats,
    this.onClearAllData,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final PlayerStats? stats;
  final VoidCallback? onViewStats;
  final Future<bool> Function()? onClearAllData;

  Future<void> _showInfoDialog(
    BuildContext context, {
    required String title,
    required String body,
    required String closeLabel,
  }) =>
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: const ValueKey('info-dialog-close'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(closeLabel),
            ),
          ],
        ),
      );

  Future<void> _confirmAndClearData(
    BuildContext context,
    AppStrings strings,
  ) async {
    final clearHandler = onClearAllData;
    if (clearHandler == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.confirmClearDataTitle),
        content: Text(strings.confirmClearDataBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelLabel),
          ),
          FilledButton(
            key: const ValueKey('settings-confirm-clear-data'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.clearDataConfirmButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await clearHandler();
    if (!context.mounted) return;
    final notice = ok
        ? AppStrings.of(AppSettings.defaultLocaleCode).dataClearedNotice
        : strings.clearDataFailedNotice;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(settings.localeCode);
    final showStatsTile = onViewStats != null || stats != null;
    final showClearTile = onClearAllData != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.settingsTitle),
        backgroundColor: PlasmaColors.background,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            _SectionHeader(title: strings.audioSection),
            SwitchListTile(
              key: const ValueKey('settings-sound-switch'),
              title: Text(strings.soundLabel),
              subtitle: Text(strings.soundSubtitle),
              value: settings.soundEnabled,
              onChanged: (value) =>
                  onSettingsChanged(settings.copyWith(soundEnabled: value)),
            ),
            SwitchListTile(
              key: const ValueKey('settings-haptics-switch'),
              title: Text(strings.hapticsLabel),
              subtitle: Text(strings.hapticsSubtitle),
              value: settings.hapticsEnabled,
              onChanged: (value) =>
                  onSettingsChanged(settings.copyWith(hapticsEnabled: value)),
            ),
            const Divider(height: 24),
            _SectionHeader(title: strings.displaySection),
            SwitchListTile(
              key: const ValueKey('settings-calm-switch'),
              title: Text(strings.calmEffectsLabel),
              subtitle: Text(strings.calmEffectsSubtitle),
              value: settings.calmEffects,
              onChanged: (value) =>
                  onSettingsChanged(settings.copyWith(calmEffects: value)),
            ),
            const Divider(height: 24),
            _SectionHeader(title: strings.languageSection),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('lang-en'),
                  label: const Text('English'),
                  selected: settings.localeCode == 'en',
                  onSelected: (_) =>
                      onSettingsChanged(settings.copyWith(localeCode: 'en')),
                ),
                ChoiceChip(
                  key: const ValueKey('lang-tr'),
                  label: const Text('Türkçe'),
                  selected: settings.localeCode == 'tr',
                  onSelected: (_) =>
                      onSettingsChanged(settings.copyWith(localeCode: 'tr')),
                ),
              ],
            ),
            if (showStatsTile || showClearTile) ...[
              const Divider(height: 28),
              _SectionHeader(title: strings.dataSection),
              if (showStatsTile)
                ListTile(
                  key: const ValueKey('settings-view-stats'),
                  leading: const Icon(
                    Icons.bar_chart_rounded,
                    color: PlasmaColors.cyan,
                  ),
                  title: Text(strings.viewStatsLabel),
                  subtitle: Text(strings.viewStatsSubtitle),
                  onTap: () {
                    if (onViewStats != null) {
                      onViewStats!();
                    } else if (stats != null) {
                      showStatsDialog(
                        context,
                        stats: stats!,
                        strings: strings,
                      );
                    }
                  },
                ),
              if (showClearTile)
                ListTile(
                  key: const ValueKey('settings-clear-data'),
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: PlasmaColors.warning,
                  ),
                  title: Text(strings.clearLocalDataLabel),
                  subtitle: Text(strings.clearLocalDataSubtitle),
                  onTap: () => _confirmAndClearData(context, strings),
                ),
            ],
            const Divider(height: 28),
            _SectionHeader(title: strings.infoSection),
            ListTile(
              key: const ValueKey('settings-how-to-play'),
              leading: const Icon(Icons.help_outline, color: PlasmaColors.cyan),
              title: Text(strings.howToPlayTitle),
              onTap: () => _showInfoDialog(
                context,
                title: strings.howToPlayTitle,
                body: strings.howToPlayBody,
                closeLabel: strings.closeLabel,
              ),
            ),
            ListTile(
              key: const ValueKey('settings-privacy'),
              leading:
                  const Icon(Icons.shield_outlined, color: PlasmaColors.lime),
              title: Text(strings.privacyTitle),
              onTap: () => _showInfoDialog(
                context,
                title: strings.privacyTitle,
                body: strings.privacyBody,
                closeLabel: strings.closeLabel,
              ),
            ),
            ListTile(
              key: const ValueKey('settings-credits'),
              leading:
                  const Icon(Icons.info_outline, color: PlasmaColors.secondary),
              title: Text(strings.creditsTitle),
              onTap: () => _showInfoDialog(
                context,
                title: strings.creditsTitle,
                body: strings.creditsBody,
                closeLabel: strings.closeLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 6),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w700,
            color: PlasmaColors.cyan,
          ),
        ),
      );
}
