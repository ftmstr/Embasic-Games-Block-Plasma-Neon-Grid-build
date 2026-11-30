import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/data/player_stats.dart';

/// Explicit in-memory auxiliary storage for widget tests. No platform channel.
class StartupSettingsFixture implements SettingsRepository {
  StartupSettingsFixture([this.current = const AppSettings()]);
  AppSettings current;
  @override
  Future<AppSettings> load() async => current;
  @override
  Future<void> save(AppSettings settings) async { current = settings; }
  @override
  Future<void> clear() async { current = const AppSettings(); }
}

class StartupStatsFixture implements StatsRepository {
  StartupStatsFixture([this.current = const PlayerStats()]);
  PlayerStats current;
  @override
  Future<PlayerStats> load() async => current;
  @override
  Future<void> save(PlayerStats stats) async { current = stats; }
  @override
  Future<void> clear() async { current = const PlayerStats(); }
}
