/// Lightweight offline-first localization strings (English & Turkish).
/// Pure Dart implementation keeping pubspec dependencies untouched.
class AppStrings {
  const AppStrings._({
    required this.localeCode,
    required this.appTitle,
    required this.brandName,
    required this.titleMain,
    required this.titleSub,
    required this.playCta,
    required this.newGameCta,
    required this.howToPlayCta,
    required this.statsCta,
    required this.settingsCta,
    required this.offlineFooter,
    required this.classicTitle,
    required this.dragHint,
    required this.pausedTitle,
    required this.continueLabel,
    required this.restartLabel,
    required this.homeLabel,
    required this.confirmRestartTitle,
    required this.confirmRestartBody,
    required this.confirmNewGameTitle,
    required this.confirmNewGameBody,
    required this.cancelLabel,
    required this.restartGameLabel,
    required this.startNewGameLabel,
    required this.gameOverTitle,
    required this.playAgainLabel,
    required this.soundLabel,
    required this.hapticsLabel,
    required this.calmEffectsLabel,
    required this.languageLabel,
    required this.settingsTitle,
    required this.audioSection,
    required this.displaySection,
    required this.languageSection,
    required this.infoSection,
    required this.dataSection,
    required this.soundSubtitle,
    required this.hapticsSubtitle,
    required this.calmEffectsSubtitle,
    required this.howToPlayTitle,
    required this.howToPlayBody,
    required this.privacyTitle,
    required this.privacyBody,
    required this.creditsTitle,
    required this.creditsBody,
    required this.viewStatsLabel,
    required this.viewStatsSubtitle,
    required this.clearLocalDataLabel,
    required this.clearLocalDataSubtitle,
    required this.confirmClearDataTitle,
    required this.confirmClearDataBody,
    required this.clearDataConfirmButton,
    required this.dataClearedNotice,
    required this.clearDataFailedNotice,
    required this.statsTitle,
    required this.statGamesPlayed,
    required this.statBestScore,
    required this.statLinesCleared,
    required this.statBlocksPlaced,
    required this.statHighestCombo,
    required this.achievementsHeader,
    required this.unlockedBadgeTag,
    required this.lockedBadgeTag,
    required this.closeLabel,
    required this.muteTooltip,
    required this.unmuteTooltip,
    required this.pauseTooltip,
    required this.recoveredNotice,
    required this.corruptNotice,
    required this.unsupportedNotice,
    required this.unavailableNotice,
    required this.saveFailedNotice,
    required this.clearFailedNotice,
    required this.corruptFallbackTitle,
    required this.errorOverlap,
    required this.errorOutOfBounds,
    required this.errorUnavailable,
    required this.errorGameOver,
    required this.errorStaleTurn,
    required this.errorInvalid,
    required this.continueBadgePrefix,
  });

  factory AppStrings.of(String localeCode) =>
      localeCode == 'tr' ? turkish : english;

  final String localeCode;
  final String appTitle;
  final String brandName;
  final String titleMain;
  final String titleSub;
  final String playCta;
  final String newGameCta;
  final String howToPlayCta;
  final String statsCta;
  final String settingsCta;
  final String offlineFooter;
  final String classicTitle;
  final String dragHint;
  final String pausedTitle;
  final String continueLabel;
  final String restartLabel;
  final String homeLabel;
  final String confirmRestartTitle;
  final String confirmRestartBody;
  final String confirmNewGameTitle;
  final String confirmNewGameBody;
  final String cancelLabel;
  final String restartGameLabel;
  final String startNewGameLabel;
  final String gameOverTitle;
  final String playAgainLabel;
  final String soundLabel;
  final String hapticsLabel;
  final String calmEffectsLabel;
  final String languageLabel;
  final String settingsTitle;
  final String audioSection;
  final String displaySection;
  final String languageSection;
  final String infoSection;
  final String dataSection;
  final String soundSubtitle;
  final String hapticsSubtitle;
  final String calmEffectsSubtitle;
  final String howToPlayTitle;
  final String howToPlayBody;
  final String privacyTitle;
  final String privacyBody;
  final String creditsTitle;
  final String creditsBody;
  final String viewStatsLabel;
  final String viewStatsSubtitle;
  final String clearLocalDataLabel;
  final String clearLocalDataSubtitle;
  final String confirmClearDataTitle;
  final String confirmClearDataBody;
  final String clearDataConfirmButton;
  final String dataClearedNotice;
  final String clearDataFailedNotice;
  final String statsTitle;
  final String statGamesPlayed;
  final String statBestScore;
  final String statLinesCleared;
  final String statBlocksPlaced;
  final String statHighestCombo;
  final String achievementsHeader;
  final String unlockedBadgeTag;
  final String lockedBadgeTag;
  final String closeLabel;
  final String muteTooltip;
  final String unmuteTooltip;
  final String pauseTooltip;
  final String recoveredNotice;
  final String corruptNotice;
  final String unsupportedNotice;
  final String unavailableNotice;
  final String saveFailedNotice;
  String get moveSavePendingNotice => localeCode == 'tr'
      ? 'Hamle kaydediliyor…'
      : 'Saving move…';
  String get moveSaveFailedNotice => localeCode == 'tr'
      ? 'Hamle kaydedilemedi. Tekrar deneyin.'
      : 'Move could not be saved. Try again.';
  String get retryMoveSaveLabel => localeCode == 'tr'
      ? 'TEKRAR KAYDET'
      : 'RETRY SAVE';
  String get newGameSaveFailedNotice => localeCode == 'tr'
      ? 'Yeni oyun başlatılamadı. Tekrar deneyin.'
      : 'Could not start a new game. Try again.';
  final String clearFailedNotice;
  final String corruptFallbackTitle;
  final String errorOverlap;
  final String errorOutOfBounds;
  final String errorUnavailable;
  final String errorGameOver;
  final String errorStaleTurn;
  final String errorInvalid;
  final String continueBadgePrefix;

  String bestLabel(int score) =>
      localeCode == 'tr' ? 'EN İYİ $score' : 'BEST $score';

  String scoreLabel(int score) =>
      localeCode == 'tr' ? 'SKOR $score' : 'SCORE $score';

  String comboLabel(int combo) =>
      localeCode == 'tr' ? 'KOMBO × $combo' : 'COMBO × $combo';

  String savedRunSummary(int score, int bestScore) =>
      localeCode == 'tr'
          ? '$continueBadgePrefix • SKOR $score • EN İYİ $bestScore'
          : '$continueBadgePrefix • SCORE $score • BEST $bestScore';

  String badgesProgress(int unlocked, int total) =>
      localeCode == 'tr'
          ? 'Rozetler: $unlocked / $total'
          : 'Badges: $unlocked / $total';

  String newBadgeUnlocked(String title) =>
      localeCode == 'tr' ? 'YENİ ROZET: $title' : 'NEW BADGE: $title';

  String achievementTitle(String wireId) {
    if (localeCode == 'tr') {
      return switch (wireId) {
        'first_clear' => 'İlk Kıvılcım',
        'combo_streak_3' => 'Plazma Serisi x3',
        'lines_25' => 'Izgara Mimarı',
        'century_100' => 'Yüzler Kulübü',
        'neon_500' => 'Neon Ustası',
        _ => wireId,
      };
    }
    return switch (wireId) {
      'first_clear' => 'First Spark',
      'combo_streak_3' => 'Plasma Streak x3',
      'lines_25' => 'Grid Architect',
      'century_100' => 'Century Club',
      'neon_500' => 'Neon Master',
      _ => wireId,
    };
  }

  String achievementDescription(String wireId) {
    if (localeCode == 'tr') {
      return switch (wireId) {
        'first_clear' => 'En az 1 tam satır veya sütun temizle',
        'combo_streak_3' => 'Ardışık 3x kombo serisine ulaş',
        'lines_25' => 'Toplamda 25 satır veya sütun temizle',
        'century_100' => 'Tek oyunda 100 puana ulaş',
        'neon_500' => 'Tek oyunda 500 puana ulaş',
        _ => '',
      };
    }
    return switch (wireId) {
      'first_clear' => 'Clear at least 1 full row or column',
      'combo_streak_3' => 'Reach a 3x streak combo',
      'lines_25' => 'Clear 25 total rows or columns',
      'century_100' => 'Reach a score of 100 in a run',
      'neon_500' => 'Reach a score of 500 in a run',
      _ => '',
    };
  }

  static const english = AppStrings._(
    localeCode: 'en',
    appTitle: 'Block Plasma: Neon Grid',
    brandName: 'EMBASIC GAMES',
    titleMain: 'BLOCK PLASMA',
    titleSub: 'NEON GRID',
    playCta: 'PLAY',
    newGameCta: 'NEW GAME',
    howToPlayCta: 'HOW TO PLAY',
    statsCta: 'STATS',
    settingsCta: 'SETTINGS',
    offlineFooter: 'Offline Classic • Embasic Games',
    classicTitle: 'CLASSIC',
    dragHint: 'DRAG A PIECE TO THE GRID',
    pausedTitle: 'PAUSED',
    continueLabel: 'CONTINUE',
    restartLabel: 'RESTART',
    homeLabel: 'HOME',
    confirmRestartTitle: 'CONFIRM RESTART',
    confirmRestartBody: 'Start a new game? The current board will be lost.',
    confirmNewGameTitle: 'START NEW GAME?',
    confirmNewGameBody:
        'Your current board progress will be replaced. Your best score is kept.',
    cancelLabel: 'CANCEL',
    restartGameLabel: 'RESTART GAME',
    startNewGameLabel: 'START NEW GAME',
    gameOverTitle: 'PLASMA OVERLOAD',
    playAgainLabel: 'RETRY',
    soundLabel: 'SOUND',
    hapticsLabel: 'HAPTICS',
    calmEffectsLabel: 'CALM EFFECTS',
    languageLabel: 'LANGUAGE',
    settingsTitle: 'SETTINGS',
    audioSection: 'AUDIO & FEEDBACK',
    displaySection: 'VISUALS & MOTION',
    languageSection: 'LANGUAGE',
    infoSection: 'INFORMATION & PRIVACY',
    dataSection: 'LOCAL DATA & PRIVACY',
    soundSubtitle: 'Procedural neon synth tones on placement and clears',
    hapticsSubtitle: 'Tactile vibration feedback on moves and combos',
    calmEffectsSubtitle: 'Disable particle bursts and reduce screen motion',
    howToPlayTitle: 'HOW TO PLAY',
    howToPlayBody:
        'Drag a neon piece from the bottom tray onto empty cells on the 8x8 grid, '
        'or tap a piece and tap a target cell.\n\n'
        'Complete any full row or column to clear it and charge your streak combo. '
        'Multiple simultaneous clears award bonus points!',
    privacyTitle: 'PRIVACY & DATA',
    privacyBody:
        'Block Plasma: Neon Grid runs 100% offline.\n\n'
        'Your active game board, best score, stats, badges, and preferences are saved strictly '
        'inside private on-device app storage. No personal data, analytics, or '
        'device identifiers are collected or transmitted.',
    creditsTitle: 'CREDITS & BUILD',
    creditsBody:
        'Block Plasma: Neon Grid\n'
        'Created by Embasic Games\n\n'
        'Pure Dart GameEngine • CustomPainter Neon Renderer • '
        'Offline Atomic Local Storage.',
    viewStatsLabel: 'VIEW STATS & BADGES',
    viewStatsSubtitle: 'Lifetime offline score, combos, and achievements',
    clearLocalDataLabel: 'CLEAR ALL LOCAL DATA',
    clearLocalDataSubtitle:
        'Erase saved game, stats, badges, and preferences on this device',
    confirmClearDataTitle: 'CLEAR ALL LOCAL DATA?',
    confirmClearDataBody:
        'This permanently deletes your saved board, lifetime stats, badges, '
        'and custom settings from this device.',
    clearDataConfirmButton: 'ERASE DATA',
    dataClearedNotice: 'All local data cleared on this device',
    clearDataFailedNotice: 'Could not clear some local data; try again',
    statsTitle: 'PLAYER STATS',
    statGamesPlayed: 'Games Played',
    statBestScore: 'Best Score',
    statLinesCleared: 'Lines Cleared',
    statBlocksPlaced: 'Blocks Placed',
    statHighestCombo: 'Highest Combo',
    achievementsHeader: 'ACHIEVEMENTS',
    unlockedBadgeTag: 'UNLOCKED',
    lockedBadgeTag: 'LOCKED',
    closeLabel: 'CLOSE',
    muteTooltip: 'Mute sound',
    unmuteTooltip: 'Unmute sound',
    pauseTooltip: 'Pause',
    recoveredNotice: 'Previous game recovered from backup',
    corruptNotice: 'Saved game is damaged; start a new game',
    unsupportedNotice: 'Saved game belongs to a newer version',
    unavailableNotice: 'Local save unavailable; progress may not persist',
    saveFailedNotice: 'Save failed; progress may not persist',
    clearFailedNotice: 'Could not clear saved game; try again',
    corruptFallbackTitle: 'Saved game cannot be opened',
    errorOverlap: 'Those grid cells are already occupied',
    errorOutOfBounds: 'Piece extends outside the 8x8 grid',
    errorUnavailable: 'Select an available piece',
    errorGameOver: 'No legal moves remaining',
    errorStaleTurn: 'Move already processed',
    errorInvalid: 'Piece cannot be placed',
    continueBadgePrefix: 'SAVED RUN',
  );

  static const turkish = AppStrings._(
    localeCode: 'tr',
    appTitle: 'Block Plasma: Neon Grid',
    brandName: 'EMBASIC GAMES',
    titleMain: 'BLOCK PLASMA',
    titleSub: 'NEON GRID',
    playCta: 'OYNA',
    newGameCta: 'YENİ OYUN',
    howToPlayCta: 'NASIL OYNANIR',
    statsCta: 'İSTATİSTİK',
    settingsCta: 'AYARLAR',
    offlineFooter: 'Çevrimdışı Klasik • Embasic Games',
    classicTitle: 'KLASİK',
    dragHint: 'BİR PARÇAYI IZGARAYA SÜRÜKLE',
    pausedTitle: 'DURAKLATILDI',
    continueLabel: 'DEVAM ET',
    restartLabel: 'YENİDEN BAŞLAT',
    homeLabel: 'ANA EKRAN',
    confirmRestartTitle: 'YENİDEN BAŞLATILSIN MI?',
    confirmRestartBody: 'Yeni oyun başlatılsın mı? Mevcut tahta silinecek.',
    confirmNewGameTitle: 'YENİ OYUN BAŞLATILSIN MI?',
    confirmNewGameBody:
        'Mevcut tahta ilerlemesi sıfırlanır. En iyi skorunuz korunur.',
    cancelLabel: 'İPTAL',
    restartGameLabel: 'OYUNU YENİLE',
    startNewGameLabel: 'YENİ OYUN BAŞLAT',
    gameOverTitle: 'PLAZMA AŞIRI YÜKLENDİ',
    playAgainLabel: 'TEKRAR DENE',
    soundLabel: 'SES',
    hapticsLabel: 'TİTREŞİM',
    calmEffectsLabel: 'SAKİN EFEKTLER',
    languageLabel: 'DİL',
    settingsTitle: 'AYARLAR',
    audioSection: 'SES VE GERİ BİLDİRİM',
    displaySection: 'GÖRSEL VE HAREKET',
    languageSection: 'DİL SEÇİMİ',
    infoSection: 'BİLGİ VE GİZLİLİK',
    dataSection: 'YEREL VERİ VE GİZLİLİK',
    soundSubtitle: 'Yerleştirme ve satır temizlemede prosedürel neon sesleri',
    hapticsSubtitle: 'Hamle ve kombolarda dokunsal titreşim geri bildirimi',
    calmEffectsSubtitle: 'Parçacık patlamalarını kapat ve ekran hareketini azalt',
    howToPlayTitle: 'NASIL OYNANIR',
    howToPlayBody:
        'Alttaki tepsiden bir neon parçayı 8x8 ızgaradaki boş karelere sürükleyin '
        'veya parçaya dokunup hedef hücreyi seçin.\n\n'
        'Tam bir satırı veya sütunu doldurduğunuzda temizlenir ve kombo seriniz '
        'artar. Aynı anda birden fazla hat temizlemek ek puan kazandırır!',
    privacyTitle: 'GİZLİLİK VE VERİ POLİTİKASI',
    privacyBody:
        'Block Plasma: Neon Grid %100 çevrimdışı çalışır.\n\n'
        'Aktif oyun tahtanız, en iyi skorunuz, istatistikleriniz, rozetleriniz ve tercihleriniz yalnızca '
        'cihazınızdaki özel uygulama depolamasında saklanır. Kişisel veri, '
        'analitik veya cihaz kimliği toplanmaz ve dışarı aktarılmaz.',
    creditsTitle: 'KÜNYE VE SÜRÜM',
    creditsBody:
        'Block Plasma: Neon Grid\n'
        'Embasic Games tarafından geliştirilmiştir\n\n'
        'Saf Dart Oyun Motoru • CustomPainter Neon Çizici • '
        'Çevrimdışı Atomik Yerel Depolama.',
    viewStatsLabel: 'İSTATİSTİK VE ROZETLER',
    viewStatsSubtitle: 'Çevrimdışı toplam skor, kombo ve başarımlar',
    clearLocalDataLabel: 'TÜM YEREL VERİLERİ SİL',
    clearLocalDataSubtitle:
        'Bu cihazdaki kayıtlı oyunu, istatistikleri, rozetleri ve ayarları sil',
    confirmClearDataTitle: 'TÜM YEREL VERİLER SİLİNSİN Mİ?',
    confirmClearDataBody:
        'Bu işlem kayıtlı oyun tahtanızı, istatistiklerinizi, rozetlerinizi ve '
        'tercihlerinizi bu cihazdan kalıcı olarak siler.',
    clearDataConfirmButton: 'VERİLERİ SİL',
    dataClearedNotice: 'Bu cihazdaki tüm yerel veriler temizlendi',
    clearDataFailedNotice: 'Bazı yerel veriler temizlenemedi; tekrar deneyin',
    statsTitle: 'OYUNCU İSTATİSTİKLERİ',
    statGamesPlayed: 'Oynanan Oyun',
    statBestScore: 'En Yüksek Skor',
    statLinesCleared: 'Temizlenen Satır',
    statBlocksPlaced: 'Yerleştirilen Blok',
    statHighestCombo: 'En Yüksek Kombo',
    achievementsHeader: 'BAŞARIM ROZETLERİ',
    unlockedBadgeTag: 'AÇIK',
    lockedBadgeTag: 'KİLİTLİ',
    closeLabel: 'KAPAT',
    muteTooltip: 'Sesi kapat',
    unmuteTooltip: 'Sesi aç',
    pauseTooltip: 'Duraklat',
    recoveredNotice: 'Önceki oyun yedekten kurtarıldı',
    corruptNotice: 'Kayıtlı oyun bozuk; yeni bir oyun başlatın',
    unsupportedNotice: 'Kayıtlı oyun daha yeni bir sürüme ait',
    unavailableNotice: 'Yerel kayıt kullanılamıyor; ilerleme kalıcı olmayabilir',
    saveFailedNotice: 'Kayıt başarısız; ilerleme kalıcı olmayabilir',
    clearFailedNotice: 'Kayıtlı oyun temizlenemedi; tekrar deneyin',
    corruptFallbackTitle: 'Kayıtlı oyun açılamadı',
    errorOverlap: 'Seçilen hücreler zaten dolu',
    errorOutOfBounds: 'Parça 8x8 ızgaranın dışına taşıyor',
    errorUnavailable: 'Kullanılabilir bir parça seçin',
    errorGameOver: 'Geçerli hamle kalmadı',
    errorStaleTurn: 'Hamle zaten işlendi',
    errorInvalid: 'Parça yerleştirilemiyor',
    continueBadgePrefix: 'KAYITLI OYUN',
  );
}
