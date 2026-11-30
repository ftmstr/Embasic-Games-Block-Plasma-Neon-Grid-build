import 'dart:io';

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppSettings round-trip preserves toggles and tolerates extra keys', () {
    const original = AppSettings(
      soundEnabled: false,
      hapticsEnabled: true,
      calmEffects: true,
      localeCode: 'tr',
    );
    final decoded = AppSettings.fromJson({
      ...original.toJson(),
      'futureFlag': 'ignored',
    });
    expect(decoded, equals(original));
  });

  test('AppSettings defaults missing localeCode to en for v1 compatibility', () {
    final decoded = AppSettings.fromJson({
      'schemaVersion': 1,
      'soundEnabled': true,
      'hapticsEnabled': false,
      'calmEffects': true,
    });
    expect(decoded.localeCode, 'en');
    expect(decoded.hapticsEnabled, isFalse);
    expect(decoded.calmEffects, isTrue);
  });

  test('AppSettings rejects unsupported schema versions', () {
    expect(
      () => AppSettings.fromJson({'schemaVersion': 99}),
      throwsA(isA<FormatException>()),
    );
  });

  test('AppSettings rejects unsupported localeCode values', () {
    expect(
      () => AppSettings.fromJson({
        'schemaVersion': 1,
        'soundEnabled': true,
        'hapticsEnabled': true,
        'calmEffects': false,
        'localeCode': 'fr',
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('FileSettingsRepository persists, recovers backup, and survives corruption', () async {
    final dir = await Directory.systemTemp.createTemp('bp_settings_test_');
    addTearDown(() => dir.delete(recursive: true));
    final repo = FileSettingsRepository(dir);

    expect(await repo.load(), equals(const AppSettings()));

    const updated = AppSettings(
      soundEnabled: false,
      hapticsEnabled: false,
      calmEffects: true,
      localeCode: 'tr',
    );
    await repo.save(updated);
    expect(await repo.load(), equals(updated));

    const latest = AppSettings(
      soundEnabled: true,
      hapticsEnabled: false,
      calmEffects: true,
      localeCode: 'en',
    );
    await repo.save(latest);

    await File('${dir.path}/${FileSettingsRepository.primaryName}')
        .writeAsString('{corrupt json', flush: true);
    expect(await repo.load(), equals(updated));

    await File('${dir.path}/${FileSettingsRepository.backupName}')
        .writeAsString('[]', flush: true);
    expect(await repo.load(), equals(const AppSettings()));
  });
}
