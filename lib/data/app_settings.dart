import 'dart:convert';
import 'dart:io';

/// Immutable user preferences for audio, haptics, reduced motion, and locale.
class AppSettings {
  const AppSettings({
    this.schemaVersion = currentSchemaVersion,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.calmEffects = false,
    this.localeCode = defaultLocaleCode,
  });

  static const int currentSchemaVersion = 1;
  static const String defaultLocaleCode = 'en';
  static const List<String> supportedLocales = <String>['en', 'tr'];

  final int schemaVersion;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final bool calmEffects;
  final String localeCode;

  AppSettings copyWith({
    bool? soundEnabled,
    bool? hapticsEnabled,
    bool? calmEffects,
    String? localeCode,
  }) =>
      AppSettings(
        schemaVersion: schemaVersion,
        soundEnabled: soundEnabled ?? this.soundEnabled,
        hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
        calmEffects: calmEffects ?? this.calmEffects,
        localeCode: localeCode ?? this.localeCode,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': schemaVersion,
        'soundEnabled': soundEnabled,
        'hapticsEnabled': hapticsEnabled,
        'calmEffects': calmEffects,
        'localeCode': localeCode,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version is! int) {
      throw const FormatException('Invalid settings schemaVersion');
    }
    if (version != currentSchemaVersion) {
      throw const FormatException('Unsupported settings version');
    }
    final sound = json['soundEnabled'];
    final haptics = json['hapticsEnabled'];
    final calm = json['calmEffects'];
    if (sound is! bool || haptics is! bool || calm is! bool) {
      throw const FormatException('Invalid settings flags');
    }
    final rawLocale = json['localeCode'];
    late final String locale;
    if (rawLocale == null) {
      locale = defaultLocaleCode;
    } else if (rawLocale is String && supportedLocales.contains(rawLocale)) {
      locale = rawLocale;
    } else {
      throw const FormatException('Unsupported localeCode');
    }
    return AppSettings(
      schemaVersion: version,
      soundEnabled: sound,
      hapticsEnabled: haptics,
      calmEffects: calm,
      localeCode: locale,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          other.schemaVersion == schemaVersion &&
          other.soundEnabled == soundEnabled &&
          other.hapticsEnabled == hapticsEnabled &&
          other.calmEffects == calmEffects &&
          other.localeCode == localeCode;

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        soundEnabled,
        hapticsEnabled,
        calmEffects,
        localeCode,
      );
}

abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
  Future<void> clear();
}

/// Atomic local JSON settings store with backup fallback. Never throws on load.
class FileSettingsRepository implements SettingsRepository {
  FileSettingsRepository(this.directory);

  static const primaryName = 'app-settings.json';
  static const backupName = 'app-settings.backup.json';
  static const pendingName = 'app-settings.pending.json';
  static const maxSettingsBytes = 4 * 1024;

  final Directory directory;
  Future<void> _tail = Future<void>.value();

  File get _primary => File('${directory.path}/$primaryName');
  File get _backup => File('${directory.path}/$backupName');
  File get _pending => File('${directory.path}/$pendingName');

  Future<AppSettings?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      if (await file.length() > maxSettingsBytes) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return AppSettings.fromJson(decoded);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<AppSettings> load() async {
    await _tail;
    final primary = await _read(_primary);
    if (primary != null) return primary;
    final backup = await _read(_backup);
    if (backup != null) return backup;
    return const AppSettings();
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final pending = _tail.then((_) => operation());
    _tail = pending.then((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  @override
  Future<void> save(AppSettings settings) => _enqueue(() async {
        await directory.create(recursive: true);
        final primaryValid = await _read(_primary) != null;
        await _pending.writeAsString(jsonEncode(settings.toJson()), flush: true);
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
