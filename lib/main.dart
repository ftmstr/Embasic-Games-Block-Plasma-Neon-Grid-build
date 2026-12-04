import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'data/app_settings.dart';
import 'data/game_repository.dart';
import 'data/game_storage.dart';
import 'data/player_stats.dart';
import 'design/neon_board_painter.dart';
import 'design/tokens.dart';
import 'domain/achievement_catalog.dart';
import 'domain/game_engine.dart';
import 'features/game/animation_director.dart';
import 'features/game/feedback_service.dart';
import 'features/settings/settings_screen.dart';
import 'features/stats/stats_dialog.dart';
import 'l10n/app_strings.dart';

void main() => runApp(const BlockPlasmaApp());

class BlockPlasmaApp extends StatefulWidget {
  const BlockPlasmaApp({
    super.key,
    this.repository,
    this.settingsRepository,
    this.statsRepository,
    this.feedbackService,
  });

  final GameRepository? repository;
  final SettingsRepository? settingsRepository;
  final StatsRepository? statsRepository;
  final GameFeedbackService? feedbackService;

  @override
  State<BlockPlasmaApp> createState() => _BlockPlasmaAppState();
}

class _BlockPlasmaAppState extends State<BlockPlasmaApp> {
  late final GameFeedbackService _feedback =
      widget.feedbackService ?? GameFeedbackService();
  final ValueNotifier<AppSettings> _settingsNotifier =
      ValueNotifier<AppSettings>(const AppSettings());
  final ValueNotifier<PlayerStats> _statsNotifier =
      ValueNotifier<PlayerStats>(const PlayerStats());
  SettingsRepository? _settingsRepository;
  StatsRepository? _statsRepository;
  AppSettings _settings = const AppSettings();
  PlayerStats _stats = const PlayerStats();
  bool _settingsTouchedInSession = false;
  bool _statsTouchedInSession = false;
  bool _statsLoaded = false;
  int _clearGeneration = 0;
  int _dataVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAppSettings());
    unawaited(_loadPlayerStats());
  }

  @override
  void dispose() {
    _settingsNotifier.dispose();
    _statsNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadAppSettings() async {
    final startGen = _clearGeneration;
    SettingsRepository? settingsRepository;
    AppSettings loaded = const AppSettings();
    try {
      settingsRepository =
          widget.settingsRepository ?? await AppGameStorage.openSettings();
      if (settingsRepository != null) {
        loaded = await settingsRepository.load();
      }
    } catch (_) {
      // Keep default offline settings when storage channel is unavailable.
    }
    if (!mounted) return;
    _settingsRepository = settingsRepository;
    if (startGen != _clearGeneration) {
      if (_settingsTouchedInSession && settingsRepository != null) {
        unawaited(settingsRepository.save(_settings).catchError((Object _) {}));
      }
      return;
    }
    if (!_settingsTouchedInSession) {
      _feedback.updateSettings(loaded);
      _settingsNotifier.value = loaded;
      setState(() => _settings = loaded);
    } else if (settingsRepository != null) {
      unawaited(settingsRepository.save(_settings).catchError((Object _) {}));
    }
  }

  Future<void> _loadPlayerStats() async {
    final startGen = _clearGeneration;
    StatsRepository? statsRepository;
    PlayerStats loaded = const PlayerStats();
    try {
      statsRepository =
          widget.statsRepository ?? await AppGameStorage.openStats();
      if (statsRepository != null) {
        loaded = await statsRepository.load();
      }
    } catch (_) {
      // Keep zeroed offline stats when storage channel is unavailable.
    }
    if (!mounted) return;
    _statsRepository = statsRepository;
    _statsLoaded = true;
    if (startGen != _clearGeneration) {
      if (_statsTouchedInSession && statsRepository != null) {
        unawaited(statsRepository.save(_stats).catchError((Object _) {}));
      }
      return;
    }
    final resolved = _statsTouchedInSession ? loaded.mergeWith(_stats) : loaded;
    _statsNotifier.value = resolved;
    setState(() => _stats = resolved);
    if (_statsTouchedInSession && statsRepository != null) {
      unawaited(statsRepository.save(resolved).catchError((Object _) {}));
    }
  }

  void _updateSettings(AppSettings next) {
    _settingsTouchedInSession = true;
    _feedback.updateSettings(next);
    _settingsNotifier.value = next;
    setState(() => _settings = next);
    final repo = _settingsRepository ?? widget.settingsRepository;
    if (repo != null) {
      unawaited(repo.save(next).catchError((Object _) {}));
    }
  }

  void _updateStats(PlayerStats next) {
    _statsTouchedInSession = true;
    _statsNotifier.value = next;
    setState(() => _stats = next);
    if (!_statsLoaded) return;
    final repo = _statsRepository ?? widget.statsRepository;
    if (repo != null) {
      unawaited(repo.save(next).catchError((Object _) {}));
    }
  }

  Future<bool> _clearAllLocalData() async {
    var gameCleared = true;
    var settingsCleared = true;
    var statsCleared = true;
    final gameRepo = widget.repository ?? await AppGameStorage.open();
    final settingsRepo = _settingsRepository ??
        widget.settingsRepository ??
        await AppGameStorage.openSettings();
    final statsRepo = _statsRepository ??
        widget.statsRepository ??
        await AppGameStorage.openStats();

    if (gameRepo != null) {
      try {
        await gameRepo.clear();
      } catch (_) {
        gameCleared = false;
      }
    }
    if (settingsRepo != null) {
      try {
        await settingsRepo.clear();
      } catch (_) {
        settingsCleared = false;
      }
    }
    if (statsRepo != null) {
      try {
        await statsRepo.clear();
      } catch (_) {
        statsCleared = false;
      }
    }
    if (!mounted) return gameCleared && settingsCleared && statsCleared;
    if (gameCleared || settingsCleared || statsCleared) {
      _clearGeneration++;
      const defaultSettings = AppSettings();
      const emptyStats = PlayerStats();
      if (settingsCleared) {
        _settingsTouchedInSession = false;
        _feedback.updateSettings(defaultSettings);
        _settingsNotifier.value = defaultSettings;
      }
      if (statsCleared) {
        _statsTouchedInSession = false;
        _statsLoaded = true;
        _statsNotifier.value = emptyStats;
      }
      setState(() {
        if (settingsCleared) _settings = defaultSettings;
        if (statsCleared) _stats = emptyStats;
        if (gameCleared) _dataVersion++;
      });
    }
    return gameCleared && settingsCleared && statsCleared;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(_settings.localeCode);
    return MaterialApp(
      title: strings.appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: PlasmaColors.background,
        colorSchemeSeed: PlasmaColors.cyan,
      ),
      home: HomeScreen(
        repository: widget.repository,
        settingsRepository: widget.settingsRepository,
        statsRepository: widget.statsRepository,
        feedbackService: _feedback,
        settings: _settings,
        settingsListenable: _settingsNotifier,
        onSettingsChanged: _updateSettings,
        stats: _stats,
        statsListenable: _statsNotifier,
        onStatsChanged: _updateStats,
        onClearAllData: _clearAllLocalData,
        dataVersion: _dataVersion,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.repository,
    this.settingsRepository,
    this.statsRepository,
    this.feedbackService,
    this.settings = const AppSettings(),
    this.settingsListenable,
    this.onSettingsChanged,
    this.stats = const PlayerStats(),
    this.statsListenable,
    this.onStatsChanged,
    this.onClearAllData,
    this.dataVersion = 0,
  });

  final GameRepository? repository;
  final SettingsRepository? settingsRepository;
  final StatsRepository? statsRepository;
  final GameFeedbackService? feedbackService;
  final AppSettings settings;
  final ValueListenable<AppSettings>? settingsListenable;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final PlayerStats stats;
  final ValueListenable<PlayerStats>? statsListenable;
  final ValueChanged<PlayerStats>? onStatsChanged;
  final Future<bool> Function()? onClearAllData;
  final int dataVersion;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  GameRepository? _resolvedRepository;
  GameState? _savedRun;
  bool _freshStartBusy = false;
  bool _freshStartFailed = false;
  PlayerStats _standaloneStats = const PlayerStats();

  @override
  void initState() {
    super.initState();
    unawaited(_refreshSavedRun());
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataVersion != widget.dataVersion) {
      setState(() => _savedRun = null);
      unawaited(_refreshSavedRun());
    } else if (oldWidget.repository != widget.repository) {
      unawaited(_refreshSavedRun());
    }
  }

  Future<void> _refreshSavedRun() async {
    GameRepository? repo;
    GameState? saved;
    PlayerStats? standaloneStats;
    try {
      repo = widget.repository ?? _resolvedRepository ?? await AppGameStorage.open();
      if (repo != null) {
        final loaded = await repo.load();
        final candidate = loaded.state;
        if (candidate != null &&
            !candidate.gameOver &&
            (candidate.score > 0 || candidate.turnId > 0)) {
          saved = candidate;
        }
      }
      if (widget.onStatsChanged == null && widget.statsListenable == null) {
        final statsRepo =
            widget.statsRepository ?? await AppGameStorage.openStats();
        if (statsRepo != null) {
          standaloneStats = await statsRepo.load();
        }
      }
    } catch (_) {
      saved = null;
    }
    if (!mounted) return;
    setState(() {
      _resolvedRepository = repo;
      _savedRun = saved;
      if (standaloneStats != null) {
        _standaloneStats = standaloneStats;
      }
    });
  }

  Future<void> _openClassic({GameRepository? committedRepository}) async {
    if (_freshStartBusy && committedRepository == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClassicScreen(
          repository: committedRepository ?? widget.repository,
          settingsRepository: widget.settingsRepository,
          statsRepository: widget.statsRepository,
          feedbackService: widget.feedbackService,
          initialSettings: widget.onSettingsChanged == null
              ? null
              : (widget.settingsListenable?.value ?? widget.settings),
          settingsListenable: widget.settingsListenable,
          onSettingsChanged: widget.onSettingsChanged,
          initialStats: widget.onStatsChanged == null
              ? null
              : (widget.statsListenable?.value ?? widget.stats),
          statsListenable: widget.statsListenable,
          onStatsChanged: widget.onStatsChanged,
        ),
      ),
    );
    if (mounted) {
      unawaited(_refreshSavedRun());
    }
  }

  Future<void> _openStats() async {
    final locale = widget.settingsListenable?.value.localeCode ??
        widget.settings.localeCode;
    final currentStats = widget.statsListenable?.value ??
        (widget.onStatsChanged != null ? widget.stats : _standaloneStats);
    await showStatsDialog(
      context,
      stats: currentStats,
      strings: AppStrings.of(locale),
    );
  }

  Future<void> _startFreshFromHome(AppStrings strings) async {
    if (_freshStartBusy || _savedRun == null) return;
    final currentBest = _savedRun!.bestScore;
    setState(() => _freshStartBusy = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(strings.confirmNewGameTitle),
          content: Text(strings.confirmNewGameBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.cancelLabel),
            ),
            FilledButton(
              key: const ValueKey('home-confirm-new-game'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.newGameCta),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      setState(() => _freshStartFailed = false);
      final repo = widget.repository ?? _resolvedRepository;
      if (repo == null) {
        setState(() => _freshStartFailed = true);
        return;
      }
      final fresh = GameEngine.newGame(
        seed: DateTime.now().microsecondsSinceEpoch,
        bestScore: currentBest,
      );
      try {
        await repo.save(fresh);
      } catch (_) {
        // Never open Classic after a failed replacement save. Keep the
        // existing summary and allow a deliberate retry or ordinary PLAY.
        if (mounted) setState(() => _freshStartFailed = true);
        return;
      }
      if (!mounted) return;
      // Load from the same repository that acknowledged the fresh save.
      await _openClassic(committedRepository: repo);
    } finally {
      if (mounted) setState(() => _freshStartBusy = false);
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ReactiveSettingsPage(
          initialSettings: widget.settingsListenable?.value ?? widget.settings,
          settingsListenable: widget.settingsListenable,
          onSettingsChanged: widget.onSettingsChanged,
          initialStats: widget.statsListenable?.value ?? widget.stats,
          statsListenable: widget.statsListenable,
          onClearAllData: widget.onClearAllData,
        ),
      ),
    );
    if (mounted) {
      unawaited(_refreshSavedRun());
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(
      widget.settingsListenable?.value.localeCode ?? widget.settings.localeCode,
    );
    final saved = _savedRun;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            key: const ValueKey('home-stats-button'),
            tooltip: strings.statsTitle,
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: _freshStartBusy ? null : _openStats,
          ),
          IconButton(
            key: const ValueKey('home-settings-button'),
            tooltip: strings.settingsTitle,
            icon: const Icon(Icons.settings_outlined),
            onPressed: _freshStartBusy ? null : _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    strings.brandName,
                    style: const TextStyle(
                      letterSpacing: 5,
                      color: PlasmaColors.secondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Icon(
                    Icons.grid_view_rounded,
                    color: PlasmaColors.cyan,
                    size: 84,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    strings.titleMain,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: PlasmaColors.text,
                    ),
                  ),
                  Text(
                    strings.titleSub,
                    style: const TextStyle(
                      fontSize: 23,
                      letterSpacing: 5,
                      color: PlasmaColors.cyan,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (saved != null) ...[
                    Container(
                      key: const ValueKey('home-continue-card'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: PlasmaColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: PlasmaColors.cyan.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        strings.savedRunSummary(saved.score, saved.bestScore),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: PlasmaColors.cyan,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_freshStartFailed) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        strings.newGameSaveFailedNotice,
                        key: const ValueKey('home-new-game-save-error'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: PlasmaColors.warning),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    key: const ValueKey('home-play-button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 48),
                    ),
                    onPressed: _freshStartBusy ? null : _openClassic,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(strings.playCta),
                  ),
                  if (saved != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const ValueKey('home-new-game-button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(160, 48),
                      ),
                      onPressed: _freshStartBusy
                          ? null
                          : () => _startFreshFromHome(strings),
                      child: Text(strings.newGameCta),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        key: const ValueKey('home-how-to-play-button'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(140, 48),
                        ),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            scrollable: true,
                            title: Text(strings.howToPlayTitle),
                            content: Text(strings.howToPlayBody),
                            actions: [
                              TextButton(
                                key: const ValueKey('home-how-to-play-close'),
                                onPressed: () => Navigator.of(dialogContext).pop(),
                                child: Text(strings.closeLabel),
                              ),
                            ],
                          ),
                        ),
                        child: Text(strings.howToPlayCta),
                      ),
                      TextButton(
                        key: const ValueKey('home-stats-text-button'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(100, 48),
                        ),
                        onPressed: _freshStartBusy ? null : _openStats,
                        child: Text(strings.statsCta),
                      ),
                      TextButton(
                        key: const ValueKey('home-settings-text-button'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(120, 48),
                        ),
                        onPressed: _freshStartBusy ? null : _openSettings,
                        child: Text(strings.settingsCta),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    strings.offlineFooter,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PlasmaColors.secondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReactiveSettingsPage extends StatefulWidget {
  const _ReactiveSettingsPage({
    required this.initialSettings,
    this.settingsListenable,
    required this.onSettingsChanged,
    this.initialStats = const PlayerStats(),
    this.statsListenable,
    this.onClearAllData,
  });

  final AppSettings initialSettings;
  final ValueListenable<AppSettings>? settingsListenable;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final PlayerStats initialStats;
  final ValueListenable<PlayerStats>? statsListenable;
  final Future<bool> Function()? onClearAllData;

  @override
  State<_ReactiveSettingsPage> createState() => _ReactiveSettingsPageState();
}

class _ReactiveSettingsPageState extends State<_ReactiveSettingsPage> {
  late AppSettings _local = widget.initialSettings;
  late PlayerStats _localStats = widget.initialStats;
  bool _editedInPage = false;

  @override
  void initState() {
    super.initState();
    widget.settingsListenable?.addListener(_onExternalChanged);
    widget.statsListenable?.addListener(_onExternalStatsChanged);
  }

  @override
  void didUpdateWidget(covariant _ReactiveSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settingsListenable != widget.settingsListenable) {
      oldWidget.settingsListenable?.removeListener(_onExternalChanged);
      widget.settingsListenable?.addListener(_onExternalChanged);
    }
    if (oldWidget.statsListenable != widget.statsListenable) {
      oldWidget.statsListenable?.removeListener(_onExternalStatsChanged);
      widget.statsListenable?.addListener(_onExternalStatsChanged);
    }
  }

  @override
  void dispose() {
    widget.settingsListenable?.removeListener(_onExternalChanged);
    widget.statsListenable?.removeListener(_onExternalStatsChanged);
    super.dispose();
  }

  void _onExternalChanged() {
    final next = widget.settingsListenable?.value;
    if (next == null || !mounted || _editedInPage || next == _local) return;
    setState(() => _local = next);
  }

  void _onExternalStatsChanged() {
    final next = widget.statsListenable?.value;
    if (next == null || !mounted || next == _localStats) return;
    setState(() => _localStats = next);
  }

  Future<bool> _handleClearAllData() async {
    final fn = widget.onClearAllData;
    if (fn == null) return false;
    final ok = await fn();
    if (mounted) {
      final latestSettings = widget.settingsListenable?.value;
      final latestStats = widget.statsListenable?.value;
      setState(() {
        if (ok || latestSettings == const AppSettings()) {
          _editedInPage = false;
          _local = latestSettings ?? const AppSettings();
        }
        if (latestStats != null) {
          _localStats = latestStats;
        }
      });
    }
    return ok;
  }

  @override
  Widget build(BuildContext context) => SettingsScreen(
        settings: _local,
        stats: _localStats,
        onClearAllData: widget.onClearAllData == null ? null : _handleClearAllData,
        onSettingsChanged: (next) {
          _editedInPage = true;
          setState(() => _local = next);
          widget.onSettingsChanged?.call(next);
        },
      );
}

enum _StorageNoticeKind {
  recovered,
  corrupt,
  unsupportedVersion,
  unavailable,
  saveFailed,
  clearFailed,
}

class ClassicScreen extends StatefulWidget {
  const ClassicScreen({
    super.key,
    this.repository,
    this.settingsRepository,
    this.statsRepository,
    this.feedbackService,
    this.initialSettings,
    this.settingsListenable,
    this.onSettingsChanged,
    this.initialStats,
    this.statsListenable,
    this.onStatsChanged,
  });

  /// Optional injected seams for deterministic widget and integration tests.
  final GameRepository? repository;
  final SettingsRepository? settingsRepository;
  final StatsRepository? statsRepository;
  final GameFeedbackService? feedbackService;
  final AppSettings? initialSettings;
  final ValueListenable<AppSettings>? settingsListenable;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final PlayerStats? initialStats;
  final ValueListenable<PlayerStats>? statsListenable;
  final ValueChanged<PlayerStats>? onStatsChanged;

  @override
  State<ClassicScreen> createState() => _ClassicScreenState();
}

class _ClassicScreenState extends State<ClassicScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late GameState state = GameEngine.newGame(seed: DateTime.now().microsecondsSinceEpoch);
  late final BoardAnimationDirector _animationDirector = BoardAnimationDirector(vsync: this);
  late final GameFeedbackService _feedback =
      widget.feedbackService ?? GameFeedbackService();
  GameRepository? _repository;
  SettingsRepository? _settingsRepository;
  StatsRepository? _statsRepository;
  late AppSettings _settings = widget.initialSettings ?? const AppSettings();
  late PlayerStats _stats =
      widget.statsListenable?.value ?? widget.initialStats ?? const PlayerStats();
  bool _settingsTouchedInSession = false;
  bool _statsTouchedInSession = false;
  bool _gameOverRecordedForRun = false;
  // Ephemeral once per active Classic route, not persisted or replayed.
  bool _recordRewardShown = false;
  List<String> _runUnlockedBadges = const <String>[];
  bool _loading = true;
  bool _needsReset = false;
  bool _pauseOpen = false;
  int? _selectedSlot;
  final Map<int, Offset> _trayTouches = {};
  final GlobalKey _boardKey = GlobalKey();
  Offset? _lastDragFinger;
  int? _activeDragPointer;
  int? _activeDragSlot;
  int? _activeDragTurn;
  bool _dragStarted = false;
  (int, int)? _hoveredCell;
  int _dragUpdateCount = 0;
  int _scorePulseCounter = 0;
  // Once motion is suppressed, never restart that committed HUD pulse.
  bool _hudMotionSuppressedForPulse = false;
  _StorageNoticeKind? _storageNoticeKind;
  MoveResult? _pendingMove;
  bool _moveSaveInFlight = false;
  bool _pendingReduceMotion = false;
  bool get _moveSaveBlocked => _pendingMove != null;

  String? _resolveStorageNotice(AppStrings strings) => switch (_storageNoticeKind) {
        _StorageNoticeKind.recovered => strings.recoveredNotice,
        _StorageNoticeKind.corrupt => strings.corruptNotice,
        _StorageNoticeKind.unsupportedVersion => strings.unsupportedNotice,
        _StorageNoticeKind.unavailable => strings.unavailableNotice,
        _StorageNoticeKind.saveFailed => strings.saveFailedNotice,
        _StorageNoticeKind.clearFailed => strings.clearFailedNotice,
        null => null,
      };

  void _traceGesture(String event) {
    if (kDebugMode) {
      debugPrint('BP-NG-GESTURE $event turn=${state.turnId}');
    }
  }

  (int, int)? _cellFromGlobal(Offset finger) {
    final render = _boardKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return null;
    final local = render.globalToLocal(finger);
    final size = render.size;
    if (size.width <= 0 || size.height <= 0 ||
        local.dx < 0 || local.dy < 0 ||
        local.dx >= size.width || local.dy >= size.height) {
      return null;
    }
    final col = (local.dx * 8 / size.width).floor().clamp(0, 7);
    final row = (local.dy * 8 / size.height).floor().clamp(0, 7);
    return (row, col);
  }

  void _placeFromGlobal(int slot, Offset finger, int? startTurn) {
    if (_loading || _needsReset || state.gameOver || _moveSaveBlocked ||
        _animationDirector.isAnimating ||
        startTurn == null || startTurn != state.turnId) return;
    final cell = _cellFromGlobal(finger);
    if (cell == null) {
      _traceGesture('release-outside slot=$slot');
      return;
    }
    final (row, col) = cell;
    _traceGesture('release-cell slot=$slot row=$row col=$col');
    place(slot, row, col, expectedTurnId: startTurn);
  }

  void _clearDragState() {
    _activeDragPointer = null;
    _activeDragSlot = null;
    _activeDragTurn = null;
    _dragStarted = false;
    _lastDragFinger = null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settingsListenable?.addListener(_onExternalSettingsChanged);
    widget.statsListenable?.addListener(_onExternalStatsChanged);
    _feedback.updateSettings(_settings);
    unawaited(_restore());
  }

  @override
  void didUpdateWidget(covariant ClassicScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settingsListenable != widget.settingsListenable) {
      oldWidget.settingsListenable?.removeListener(_onExternalSettingsChanged);
      widget.settingsListenable?.addListener(_onExternalSettingsChanged);
    }
    if (oldWidget.statsListenable != widget.statsListenable) {
      oldWidget.statsListenable?.removeListener(_onExternalStatsChanged);
      widget.statsListenable?.addListener(_onExternalStatsChanged);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Subscribe to the OS motion preference even when no new move is made.
    _stopMovingEffectIfReduced();
  }

  void _stopMovingEffectIfReduced() {
    final reduceMotion =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        _settings.calmEffects;
    if (!_loading && reduceMotion && _scorePulseCounter > 0) {
      _hudMotionSuppressedForPulse = true;
    }
    if (!_loading && reduceMotion &&
        _animationDirector.isAnimating &&
        !_animationDirector.effect.reduceMotion) {
      // The move is already committed. Settle its presentation immediately,
      // without repeating it, changing the score or extending the input lock.
      _animationDirector.cancel();
    }
  }

  void _onExternalSettingsChanged() {
    final next = widget.settingsListenable?.value;
    if (next == null || !mounted || _settingsTouchedInSession || next == _settings) {
      return;
    }
    _feedback.updateSettings(next);
    setState(() => _settings = next);
    _stopMovingEffectIfReduced();
  }

  void _onExternalStatsChanged() {
    final next = widget.statsListenable?.value;
    if (next == null || !mounted || next == _stats) {
      return;
    }
    if (widget.onStatsChanged == null && _statsTouchedInSession) {
      return;
    }
    setState(() => _stats = next);
  }

  Future<void> _restore() async {
    GameRepository? repository;
    SettingsRepository? settingsRepository;
    StatsRepository? statsRepository;
    final standaloneSettings = widget.onSettingsChanged == null;
    final standaloneStats = widget.onStatsChanged == null;
    AppSettings loadedSettings =
        widget.settingsListenable?.value ?? widget.initialSettings ?? const AppSettings();
    PlayerStats loadedStats =
        widget.statsListenable?.value ?? widget.initialStats ?? const PlayerStats();
    LoadResult result;
    // Optional storage failures must not invalidate an independent game save.
    if (standaloneSettings) {
      try {
        settingsRepository =
            widget.settingsRepository ?? await AppGameStorage.openSettings();
        if (widget.initialSettings == null && settingsRepository != null) {
          loadedSettings = await settingsRepository.load();
        }
      } catch (_) {
        // Retain the initial/default settings; never discard the game snapshot.
      }
    }
    if (standaloneStats) {
      try {
        statsRepository =
            widget.statsRepository ?? await AppGameStorage.openStats();
        if (widget.initialStats == null && statsRepository != null) {
          loadedStats = await statsRepository.load();
        }
      } catch (_) {
        // Retain the initial/default stats independently of game restoration.
      }
    }
    try {
      repository = widget.repository ?? await AppGameStorage.open();
      result = repository == null
          ? const LoadResult(LoadStatus.unavailable)
          : await repository.load();
    } catch (_) {
      result = const LoadResult(LoadStatus.unavailable);
    }
    if (!mounted) return;
    if (standaloneSettings) {
      if (!_settingsTouchedInSession && widget.initialSettings == null) {
        _feedback.updateSettings(loadedSettings);
      } else if (_settingsTouchedInSession && settingsRepository != null) {
        unawaited(settingsRepository.save(_settings).catchError((Object _) {}));
      }
    }
    final resolvedStandaloneStats =
        standaloneStats && widget.initialStats == null
            ? (_statsTouchedInSession ? loadedStats.mergeWith(_stats) : loadedStats)
            : _stats;
    if (standaloneStats && _statsTouchedInSession && statsRepository != null) {
      unawaited(statsRepository.save(resolvedStandaloneStats).catchError((Object _) {}));
    }
    setState(() {
      _repository = repository;
      _settingsRepository = settingsRepository;
      _statsRepository = statsRepository;
      if (standaloneSettings &&
          !_settingsTouchedInSession &&
          widget.initialSettings == null) {
        _settings = loadedSettings;
      }
      if (standaloneStats && widget.initialStats == null) {
        _stats = resolvedStandaloneStats;
      }
      if (result.state != null) {
        final loaded = result.state!;
        state = (!loaded.gameOver && !GameEngine.hasLegalMove(loaded))
            ? GameState(
                board: loaded.board,
                tray: loaded.tray,
                score: loaded.score,
                bestScore: loaded.bestScore,
                combo: loaded.combo,
                rngState: loaded.rngState,
                turnId: loaded.turnId,
                gameOver: true,
              )
            : loaded;
      }
      _gameOverRecordedForRun = state.gameOver;
      _needsReset = result.status == LoadStatus.unsupportedVersion ||
          result.status == LoadStatus.corrupt;
      _storageNoticeKind = switch (result.status) {
        LoadStatus.recovered => _StorageNoticeKind.recovered,
        LoadStatus.corrupt => _StorageNoticeKind.corrupt,
        LoadStatus.unsupportedVersion => _StorageNoticeKind.unsupportedVersion,
        LoadStatus.unavailable => _StorageNoticeKind.unavailable,
        _ => null,
      };
      _loading = false;
    });
    if (result.status == LoadStatus.empty) _saveCommittedSnapshot();
  }

  void _updateSettings(AppSettings next) {
    _settingsTouchedInSession = true;
    _feedback.updateSettings(next);
    setState(() => _settings = next);
    _stopMovingEffectIfReduced();
    if (widget.onSettingsChanged != null) {
      widget.onSettingsChanged!(next);
      return;
    }
    final settingsRepo = _settingsRepository;
    if (settingsRepo != null) {
      unawaited(settingsRepo.save(next).catchError((Object _) {}));
    }
  }

  void _persistStats(PlayerStats next) {
    _statsTouchedInSession = true;
    if (widget.onStatsChanged != null) {
      widget.onStatsChanged!(next);
      return;
    }
    final statsRepo = _statsRepository ?? widget.statsRepository;
    if (statsRepo != null) {
      unawaited(statsRepo.save(next).catchError((Object _) {}));
    }
  }

  void _saveCommittedSnapshot() {
    final repository = _repository;
    if (repository == null || _needsReset || _moveSaveBlocked) return;
    unawaited(repository.save(state).catchError((Object _) {
      if (!mounted) return;
      setState(() {
        _storageNoticeKind = _StorageNoticeKind.saveFailed;
      });
    }));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (!_loading &&
        (lifecycle == AppLifecycleState.inactive ||
            lifecycle == AppLifecycleState.paused ||
            lifecycle == AppLifecycleState.detached)) {
      _animationDirector.cancel();
      _saveCommittedSnapshot();
    }
  }

  Future<void> _discardIncompatibleSave() async {
    setState(() => _loading = true);
    try {
      final repository = _repository;
      if (repository == null) throw StateError('Local storage unavailable');
      await repository.clear();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _needsReset = true;
        _loading = false;
        _storageNoticeKind = _StorageNoticeKind.clearFailed;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      state = GameEngine.newGame(seed: DateTime.now().microsecondsSinceEpoch);
      _gameOverRecordedForRun = false;
      _runUnlockedBadges = const <String>[];
      _needsReset = false;
      _storageNoticeKind = null;
      _loading = false;
    });
    _saveCommittedSnapshot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settingsListenable?.removeListener(_onExternalSettingsChanged);
    widget.statsListenable?.removeListener(_onExternalStatsChanged);
    _animationDirector.dispose();
    super.dispose();
  }

  void place(int slot, int row, int col, {int? expectedTurnId}) {
    if (_loading || _needsReset || _moveSaveBlocked) return;
    if (_animationDirector.isAnimating) {
      _traceGesture('animating-suppressed slot=$slot');
      return;
    }
    if (expectedTurnId != null && expectedTurnId != state.turnId) {
      _traceGesture('duplicate-suppressed slot=$slot');
      return;
    }
    final result = GameEngine.applyMove(state, MoveAction(
        trayIndex: slot, row: row, col: col,
        expectedTurnId: expectedTurnId ?? state.turnId));
    if (result.accepted) {
      final reduceMotion =
          (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
          _settings.calmEffects;
      if (_repository == null) {
        // Preserve the existing unavailable-storage play policy.
        _publishAcceptedMove(result, reduceMotion: reduceMotion);
        return;
      }
      // Stage the immutable candidate before any asynchronous work.
      setState(() {
        _pendingMove = result;
        _pendingReduceMotion = reduceMotion;
        _selectedSlot = null;
        _hoveredCell = null;
        _trayTouches.clear();
        _clearDragState();
      });
      unawaited(_commitPendingMove());
    } else {
      unawaited(_feedback.notifyMove(result));
      final strings = AppStrings.of(_settings.localeCode);
      final message = switch (result.error) {
        MoveError.overlap => strings.errorOverlap,
        MoveError.outOfBounds => strings.errorOutOfBounds,
        MoveError.unavailablePiece => strings.errorUnavailable,
        MoveError.gameOver => strings.errorGameOver,
        MoveError.staleTurn => strings.errorStaleTurn,
        MoveError.invalidPiece => strings.errorInvalid,
        MoveError.none => strings.errorInvalid,
      };
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          duration: const Duration(milliseconds: 600),
          content: Text(message),
        ));
    }
  }

  Future<void> _commitPendingMove() async {
    final result = _pendingMove;
    final repository = _repository;
    if (result == null || repository == null || _moveSaveInFlight) return;
    setState(() => _moveSaveInFlight = true);
    try {
      // Covers synchronous throws and failed Futures.
      await repository.save(result.state);
    } catch (_) {
      if (!mounted || !identical(_pendingMove, result)) return;
      // A partial/ambiguous filesystem commit is a separate recovery risk.
      setState(() => _moveSaveInFlight = false);
      return;
    }
    if (!mounted || !identical(_pendingMove, result)) return;
    _publishAcceptedMove(result, reduceMotion: _pendingReduceMotion);
  }

  void _cancelFailedMove() {
    if (_moveSaveInFlight || _pendingMove == null) return;
    setState(() {
      _pendingMove = null;
      _selectedSlot = null;
      _hoveredCell = null;
      _trayTouches.clear();
      _clearDragState();
    });
  }

  void _publishAcceptedMove(MoveResult result, {required bool reduceMotion}) {
    // This is reached only after ACK for available storage; the explicit
    // unavailable-storage path retains basic feedback without special rewards.
    final reward = classifyBoardReward(state, result,
        durable: _repository != null, recordShown: _recordRewardShown);
    final calmAtPublish = reduceMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        _settings.calmEffects;
    // Use the latest stats, including any root load completed during save.
    var nextStats = _stats.recordMove(
      placedCells: result.placedCellIndices.length,
      clearedLines: result.clearedRows + result.clearedColumns,
      combo: result.state.combo,
      score: result.state.score,
    );
    final recordEnd = result.state.gameOver && !_gameOverRecordedForRun;
    if (recordEnd) {
      nextStats = nextStats.recordGameOver(score: result.state.score);
    }
    final newlyUnlocked = nextStats.newlyUnlockedSince(_stats);
    setState(() {
      _pendingMove = null;
      _moveSaveInFlight = false;
      state = result.state;
      _stats = nextStats;
      if (recordEnd) _gameOverRecordedForRun = true;
      if (reward == BoardRewardKind.record) _recordRewardShown = true;
      if (newlyUnlocked.isNotEmpty) {
        _runUnlockedBadges = <String>{
          ..._runUnlockedBadges,
          ...newlyUnlocked,
        }.toList(growable: false);
      }
      _scorePulseCounter++;
      _hudMotionSuppressedForPulse = calmAtPublish;
      _selectedSlot = null;
      _hoveredCell = null;
    });
    // Independent stats failure cannot undo a committed game or retry it.
    try {
      _persistStats(nextStats);
    } catch (_) {
      if (kDebugMode) debugPrint('BP-NG-STATS save dispatch failed');
    }
    _animationDirector.trigger(result, reduceMotion: calmAtPublish, reward: reward);
    unawaited(_feedback.notifyMove(result));
  }

  void _finishDrag(int slot, DraggableDetails details) {
    final finger = _lastDragFinger;
    final turn = _activeDragTurn;
    if (_activeDragSlot == slot) {
      _clearDragState();
    } else {
      _lastDragFinger = null;
    }
    if (_hoveredCell != null && mounted) {
      setState(() => _hoveredCell = null);
    }
    _traceGesture('drag-end slot=$slot accepted=${details.wasAccepted} updates=$_dragUpdateCount');
    if (details.wasAccepted || finger == null) return;
    _placeFromGlobal(slot, finger, turn);
  }

  void restart() {
    if (_moveSaveBlocked) return;
    _animationDirector.cancel();
    setState(() {
      state = GameEngine.newGame(
          seed: DateTime.now().microsecondsSinceEpoch,
          bestScore: state.bestScore);
      _gameOverRecordedForRun = false;
      _runUnlockedBadges = const <String>[];
      _selectedSlot = null;
      _hoveredCell = null;
      _clearDragState();
    });
    _saveCommittedSnapshot();
  }

  Future<void> _showPause() async {
    if (_pauseOpen || _moveSaveBlocked) return;
    _pauseOpen = true;
    _saveCommittedSnapshot();
    try {
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final strings = AppStrings.of(_settings.localeCode);
            return AlertDialog(
              scrollable: true,
              title: Text(strings.pausedTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.soundLabel),
                    value: _settings.soundEnabled,
                    onChanged: (value) {
                      _updateSettings(_settings.copyWith(soundEnabled: value));
                      setDialogState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.hapticsLabel),
                    value: _settings.hapticsEnabled,
                    onChanged: (value) {
                      _updateSettings(_settings.copyWith(hapticsEnabled: value));
                      setDialogState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.calmEffectsLabel),
                    value: _settings.calmEffects,
                    onChanged: (value) {
                      _updateSettings(_settings.copyWith(calmEffects: value));
                      setDialogState(() {});
                    },
                  ),
                  ListTile(
                    key: const ValueKey('pause-language-toggle'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.languageLabel),
                    trailing: Text(
                      _settings.localeCode.toUpperCase(),
                      style: const TextStyle(color: PlasmaColors.cyan),
                    ),
                    onTap: () {
                      final nextLocale =
                          _settings.localeCode == 'en' ? 'tr' : 'en';
                      _updateSettings(_settings.copyWith(localeCode: nextLocale));
                      setDialogState(() {});
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'continue'),
                  child: Text(strings.continueLabel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'restart'),
                  child: Text(strings.restartLabel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'home'),
                  child: Text(strings.homeLabel),
                ),
              ],
            );
          },
        ),
      );
      if (!mounted) return;
      final strings = AppStrings.of(_settings.localeCode);
      if (choice == 'restart') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            scrollable: true,
            title: Text(strings.confirmRestartTitle),
            content: Text(strings.confirmRestartBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(strings.cancelLabel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(strings.restartGameLabel),
              ),
            ],
          ),
        );
        if (mounted && confirmed == true) restart();
      } else if (choice == 'home' && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _pauseOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(_settings.localeCode);
    return PopScope(
      canPop: !_moveSaveInFlight,
      child: Scaffold(
      appBar: AppBar(
        title: Text(strings.classicTitle),
        backgroundColor: PlasmaColors.background,
        actions: [
          IconButton(
            key: const ValueKey('classic-sound-toggle'),
            icon: Icon(
              _settings.soundEnabled ? Icons.volume_up : Icons.volume_off,
            ),
            tooltip: _settings.soundEnabled
                ? strings.muteTooltip
                : strings.unmuteTooltip,
            onPressed: () => _updateSettings(
              _settings.copyWith(soundEnabled: !_settings.soundEnabled),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.pause),
            tooltip: strings.pauseTooltip,
            onPressed: _moveSaveBlocked ? null : _showPause,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _needsReset
              ? SafeArea(child: Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: PlasmaColors.warning, size: 54),
                    const SizedBox(height: 14),
                    Text(
                        _resolveStorageNotice(strings) ?? strings.corruptFallbackTitle,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _discardIncompatibleSave,
                      child: Text(strings.startNewGameLabel),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(strings.homeLabel),
                    ),
                  ]),
                )))
              : SafeArea(child: LayoutBuilder(builder: (context, constraints) {
        final reduceMotion =
            (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            _settings.calmEffects;
        final hudReduceMotion = reduceMotion || _hudMotionSuppressedForPulse;
        final heightBudget = constraints.maxHeight -
            (state.gameOver ? 325 : 245);
        final boardSize = (constraints.maxWidth - 32).clamp(
          0.0, heightBudget > 0 ? heightBudget : 0.0,
        ).toDouble();
        return SingleChildScrollView(
            child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: boardSize,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(strings.bestLabel(state.bestScore),
                      style: const TextStyle(color: PlasmaColors.secondary)),
                  KeyedSubtree(
                    // Replace the active implicit tween on reduction. A
                    // zero duration alone does not settle an unchanged target.
                    key: ValueKey(('score-hud-motion', hudReduceMotion)),
                    child: TweenAnimationBuilder<double>(
                    key: ValueKey('score-pulse-$_scorePulseCounter'),
                    tween: Tween<double>(
                      begin: (!hudReduceMotion && _scorePulseCounter > 0) ? 1.08 : 1.0,
                      end: 1.0,
                    ),
                    duration: hudReduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: hudReduceMotion ? 1.0 : scale,
                            child: child),
                    child: Text(
                      strings.scoreLabel(state.score),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PlasmaColors.cyan,
                      ),
                    ),
                  ),
                  ),
                ],
              ),
            ),
          ),
          if (_resolveStorageNotice(strings) != null)
            Text(_resolveStorageNotice(strings)!, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12,
                    color: PlasmaColors.warning)),
          if (_moveSaveBlocked)
            Semantics(
              liveRegion: true,
              child: Text(
                _moveSaveInFlight
                    ? strings.moveSavePendingNotice
                    : strings.moveSaveFailedNotice,
                key: ValueKey(_moveSaveInFlight
                    ? 'classic-move-save-pending'
                    : 'classic-move-save-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: PlasmaColors.warning),
              ),
            ),
          if (_moveSaveBlocked && !_moveSaveInFlight)
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  key: const ValueKey('classic-retry-move-save'),
                  onPressed: _commitPendingMove,
                  child: Text(strings.retryMoveSaveLabel),
                ),
                TextButton(
                  key: const ValueKey('classic-cancel-move-save'),
                  onPressed: _cancelFailedMove,
                  child: Text(strings.cancelLabel),
                ),
              ],
            ),
          const SizedBox(height: 12),
          SizedBox(key: _boardKey, width: boardSize, height: boardSize,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: CustomPaint(
                key: const ValueKey('plasma-board-canvas'),
                painter: NeonBoardPainter(
                  cells: state.board,
                  animationDirector: _animationDirector,
                ),
              )),
              GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8),
              itemCount: 64,
              itemBuilder: (context, index) {
                final row = index ~/ 8;
                final col = index % 8;
                return DragTarget<int>(
                  onWillAcceptWithDetails: (_) =>
                      !_moveSaveBlocked && !state.gameOver && !_animationDirector.isAnimating,
                  onMove: (details) {
                    if (_moveSaveBlocked) return;
                    if (_activeDragSlot != details.data || _hoveredCell != (row, col)) {
                      setState(() {
                        _activeDragSlot = details.data;
                        _hoveredCell = (row, col);
                      });
                    }
                  },
                  onLeave: (_) {
                    if (_hoveredCell == (row, col)) {
                      setState(() => _hoveredCell = null);
                    }
                  },
                  onAcceptWithDetails: (details) {
                    if (_moveSaveBlocked) return;
                    _traceGesture('target-accept slot=${details.data} row=$row col=$col');
                    final capturedTurn = _activeDragTurn;
                    if (capturedTurn != null) {
                      place(details.data, row, col, expectedTurnId: capturedTurn);
                    }
                  },
                  builder: (context, candidateData, rejectedData) {
                    final hoverAnchor = _hoveredCell;
                    final hoverSlot = _activeDragSlot ??
                        (candidateData.isEmpty ? null : candidateData.first);
                    final hoverPiece =
                        hoverSlot == null ? null : state.tray[hoverSlot];
                    var isGhostCell = false;
                    var ghostLegal = false;
                    if (hoverPiece != null && hoverAnchor != null) {
                      isGhostCell = hoverPiece.offsets.any(
                        (o) =>
                            hoverAnchor.$1 + o.y == row &&
                            hoverAnchor.$2 + o.x == col,
                      );
                      if (isGhostCell) {
                        ghostLegal = GameEngine.canPlace(
                          state,
                          hoverPiece,
                          hoverAnchor.$1,
                          hoverAnchor.$2,
                        );
                      }
                    } else if (candidateData.isNotEmpty) {
                      final targetPiece = state.tray[candidateData.first!];
                      isGhostCell = targetPiece != null;
                      ghostLegal = targetPiece != null &&
                          GameEngine.canPlace(state, targetPiece, row, col);
                    }
                    return GestureDetector(
                      key: ValueKey('board-tap-$index'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _moveSaveBlocked || _selectedSlot == null || state.gameOver
                          ? null
                          : () => place(_selectedSlot!, row, col),
                      child: Semantics(
                      container: true,
                      button: true,
                      label: 'Drop cell row ${row + 1} column ${col + 1}',
                      child: Container(
                        margin: const EdgeInsets.all(1.5),
                        decoration: !isGhostCell ? null : BoxDecoration(
                          color: ghostLegal
                              ? PlasmaColors.lime.withValues(alpha: 0.45)
                              : PlasmaColors.warning.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: ghostLegal ? PlasmaColors.lime : PlasmaColors.warning,
                            width: 1.5,
                          ),
                        ),
                      ),
                      ),
                    );
                  });
              },
              ),
            ])),
          const SizedBox(height: 18),
          Text(strings.dragHint, style: TextStyle(
            color: PlasmaColors.secondary.withValues(alpha: 0.9), fontSize: 12)),
          const SizedBox(height: 10),
          SizedBox(height: 82, child: Row(
            children: List.generate(3, (index) {
              final piece = state.tray[index];
              final pieceColor = piece == null
                  ? PlasmaColors.cyan
                  : PlasmaColors.block(PieceCatalog.colorIndexForPiece(piece));
              return Expanded(child: Center(
                child: piece == null ? const SizedBox(width: 64, height: 64) :
                Listener(
                  key: ValueKey('tray-select-$index'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (PointerDownEvent event) {
                    if (_moveSaveBlocked || _animationDirector.isAnimating) {
                      _traceGesture('animating-pointer-ignored slot=$index');
                      return;
                    }
                    if (_activeDragPointer != null &&
                        _activeDragPointer != event.pointer) {
                      return;
                    }
                    _activeDragPointer = event.pointer;
                    _activeDragSlot = index;
                    _trayTouches[event.pointer] = event.position;
                    _activeDragTurn = state.turnId;
                    _dragUpdateCount = 0;
                    _dragStarted = false;
                    _lastDragFinger = null;
                    _traceGesture('pointer-down slot=$index');
                  },
                  onPointerUp: (PointerUpEvent event) {
                    final down = _trayTouches.remove(event.pointer);
                    if (down == null) return;
                    final capturedTurn = _activeDragTurn;
                    final wasDragStarted = _dragStarted;
                    if (_activeDragPointer == event.pointer) {
                      _clearDragState();
                    }
                    if (_hoveredCell != null && mounted) {
                      setState(() => _hoveredCell = null);
                    }
                    final distance = (event.position - down).distance;
                    _traceGesture('pointer-up slot=$index drag=${distance >= 16}');
                    if (distance >= 16) {
                      _placeFromGlobal(index, event.position, capturedTurn);
                      return;
                    }
                    if (!wasDragStarted) {
                      setState(() {
                        _selectedSlot = _selectedSlot == index ? null : index;
                      });
                    }
                  },
                  onPointerCancel: (PointerCancelEvent event) {
                    _traceGesture('pointer-cancel slot=$index');
                    if (_trayTouches.remove(event.pointer) != null &&
                        _activeDragPointer == event.pointer) {
                      _clearDragState();
                      if (_hoveredCell != null && mounted) {
                        setState(() => _hoveredCell = null);
                      }
                    }
                  },
                  child: Semantics(
                  container: true,
                  button: true,
                  selected: _selectedSlot == index,
                  label: 'Tray slot ${index + 1}',
                  child: LongPressDraggable<int>(
                  maxSimultaneousDrags: _moveSaveBlocked ? 0 : 1,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  feedbackOffset: Offset.zero,
                  onDragStarted: () {
                    if (_moveSaveBlocked || _animationDirector.isAnimating) {
                      _traceGesture('animating-drag-suppressed slot=$index');
                      return;
                    }
                    _dragStarted = true;
                    _lastDragFinger = null;
                    _activeDragSlot = index;
                    _activeDragTurn ??= state.turnId;
                    _traceGesture('drag-start slot=$index');
                  },
                  onDragUpdate: (details) {
                    if (_moveSaveBlocked) return;
                    _lastDragFinger = details.globalPosition;
                    _dragUpdateCount++;
                    final hovered = _cellFromGlobal(details.globalPosition);
                    if (hovered != _hoveredCell) {
                      setState(() => _hoveredCell = hovered);
                    }
                  },
                  onDragEnd: (details) => _finishDrag(index, details),
                  data: index,
                  feedback: Transform.translate(
                    offset: const Offset(0, -44),
                    child: Material(color: Colors.transparent,
                      child: _PiecePreview(
                        piece: piece,
                        size: (boardSize / 8).clamp(18.0, 32.0),
                        color: pieceColor,
                      ))),
                  childWhenDragging: Opacity(opacity: 0.2,
                    child: _PiecePreview(piece: piece, size: 14, color: pieceColor)),
                  child: _PiecePreview(piece: piece, size: 14, color: pieceColor),
                  ),
                  ),
                ),
              ));
            }),
          )),
          if (state.combo > 0) KeyedSubtree(
            key: ValueKey(('combo-hud-motion', hudReduceMotion)),
            child: TweenAnimationBuilder<double>(
            key: ValueKey('combo-pulse-$_scorePulseCounter'),
            tween: Tween<double>(
              begin: (!hudReduceMotion && _scorePulseCounter > 0) ? 0.92 : 1.0,
              end: 1.0,
            ),
            duration: hudReduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 170),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Transform.scale(
              scale: hudReduceMotion ? 1.0 : t,
              child: Opacity(opacity: hudReduceMotion ? 1.0 : t.clamp(0.0, 1.0),
                  child: child),
            ),
            child: Text(strings.comboLabel(state.combo),
              style: const TextStyle(color: PlasmaColors.lime)),
          ),
          ),
          if (state.gameOver) Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Text(strings.gameOverTitle, style: const TextStyle(
                  color: PlasmaColors.warning, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                strings.badgesProgress(
                  _stats.unlockedBadges.length,
                  AchievementCatalog.all.length,
                ),
                key: const ValueKey('gameover-badges-summary'),
                style: const TextStyle(color: PlasmaColors.cyan, fontSize: 12),
              ),
              for (final badgeId in _runUnlockedBadges)
                Text(
                  strings.newBadgeUnlocked(strings.achievementTitle(badgeId)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: PlasmaColors.lime,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const SizedBox(height: 4),
              FilledButton(onPressed: restart, child: Text(strings.playAgainLabel)),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(strings.homeLabel),
              ),
            ])),
        ])));
      })),
      ),
    );
  }
}

class _PiecePreview extends StatelessWidget {
  const _PiecePreview({
    required this.piece,
    required this.size,
    required this.color,
  });
  final Piece piece;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final width = piece.offsets.map((p) => p.x).reduce((a, b) => a > b ? a : b) + 1;
    final height = piece.offsets.map((p) => p.y).reduce((a, b) => a > b ? a : b) + 1;
    return SizedBox(width: width * size, height: height * size,
      child: Stack(children: piece.offsets.map((offset) => Positioned(
        left: offset.x * size, top: offset.y * size,
        width: size - 1, height: size - 1,
        child: DecoratedBox(decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(3),
          border: Border.all(color: PlasmaColors.text.withValues(alpha: 0.7)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 4)]))))
          .toList()));
  }
}
