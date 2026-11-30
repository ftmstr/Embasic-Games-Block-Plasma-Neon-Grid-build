import 'package:block_plasma_neon_grid/domain/achievement_catalog.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppStrings resolves English and Turkish with complete non-empty copy', () {
    final en = AppStrings.of('en');
    final tr = AppStrings.of('tr');

    expect(en.localeCode, 'en');
    expect(tr.localeCode, 'tr');

    expect(en.playCta, 'PLAY');
    expect(tr.playCta, 'OYNA');
    expect(en.scoreLabel(73), 'SCORE 73');
    expect(tr.scoreLabel(73), 'SKOR 73');
    expect(en.bestLabel(100), 'BEST 100');
    expect(tr.bestLabel(100), 'EN İYİ 100');
    expect(en.comboLabel(2), 'COMBO × 2');
    expect(tr.comboLabel(2), 'KOMBO × 2');

    for (final copy in [en, tr]) {
      expect(copy.settingsTitle, isNotEmpty);
      expect(copy.howToPlayTitle, isNotEmpty);
      expect(copy.howToPlayBody, isNotEmpty);
      expect(copy.privacyTitle, isNotEmpty);
      expect(copy.privacyBody, isNotEmpty);
      expect(copy.creditsTitle, isNotEmpty);
      expect(copy.creditsBody, isNotEmpty);
      expect(copy.statsCta, isNotEmpty);
      expect(copy.statsTitle, isNotEmpty);
      expect(copy.viewStatsLabel, isNotEmpty);
      expect(copy.clearLocalDataLabel, isNotEmpty);
      expect(copy.confirmClearDataTitle, isNotEmpty);
      expect(copy.confirmClearDataBody, isNotEmpty);
      expect(copy.dataClearedNotice, isNotEmpty);
      expect(copy.clearDataFailedNotice, isNotEmpty);
      expect(copy.badgesProgress(2, 5), isNotEmpty);
      expect(copy.newBadgeUnlocked('Badge'), isNotEmpty);
      for (final badge in AchievementCatalog.all) {
        expect(copy.achievementTitle(badge.wireId), isNotEmpty);
        expect(copy.achievementDescription(badge.wireId), isNotEmpty);
      }
    }
  });

  test('AppStrings falls back to English for unknown locale codes', () {
    final fallback = AppStrings.of('de');
    expect(fallback.localeCode, 'en');
    expect(fallback.playCta, 'PLAY');
  });
}
