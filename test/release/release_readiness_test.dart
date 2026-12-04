import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Directory _findProjectRoot() {
  var current = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${current.path}/pubspec.yaml').existsSync()) {
      return current;
    }
    final parent = current.parent;
    if (parent.path == current.path) break;
    current = parent;
  }
  return Directory.current.absolute;
}

String _readRootFile(String relativePath) {
  final root = _findProjectRoot();
  final file = File('${root.path}/$relativePath');
  expect(file.existsSync(), isTrue, reason: 'Missing required file: $relativePath');
  return file.readAsStringSync();
}

String _stripComments(String source) {
  final withoutBlock = source.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return withoutBlock.replaceAll(RegExp(r'//.*'), '');
}

void main() {
  test('AndroidManifest declares zero network, ad, or tracking permissions', () {
    final manifest = _readRootFile('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:label="Block Plasma: Neon Grid"'));
    expect(manifest, contains('android:name=".MainActivity"'));

    const forbiddenPermissions = <String>[
      'android.permission.INTERNET',
      'android.permission.ACCESS_NETWORK_STATE',
      'android.permission.ACCESS_WIFI_STATE',
      'com.google.android.gms.permission.AD_ID',
      'android.permission.ACCESS_COARSE_LOCATION',
      'android.permission.ACCESS_FINE_LOCATION',
      'android.permission.READ_EXTERNAL_STORAGE',
      'android.permission.WRITE_EXTERNAL_STORAGE',
      'android.permission.CAMERA',
      'android.permission.RECORD_AUDIO',
    ];
    for (final perm in forbiddenPermissions) {
      expect(manifest, isNot(contains(perm)), reason: 'Forbidden permission: $perm');
    }
  });

  test('build.gradle.kts enforces Java 17, applicationId, and keeps signing secrets out of repo', () {
    final gradle = _readRootFile('android/app/build.gradle.kts');
    expect(gradle, contains('applicationId = "com.embasicgames.block_plasma_neon_grid"'));
    expect(gradle, contains('JavaVersion.VERSION_17'));
    expect(gradle, contains('Production release signing intentionally NOT configured'));
    expect(gradle, isNot(contains('storePassword')));
    expect(gradle, isNot(contains('keyPassword')));
  });

  test('pubspec.yaml keeps clean-room offline dependencies without third-party tracking SDKs', () {
    final pubspec = _readRootFile('pubspec.yaml');
    expect(pubspec, contains('name: block_plasma_neon_grid'));
    expect(pubspec, contains('publish_to: none'));
    expect(RegExp(r'version:\s+\d+\.\d+\.\d+\+\d+').hasMatch(pubspec), isTrue);
    expect(pubspec, isNot(contains('firebase_')));
    expect(pubspec, isNot(contains('google_mobile_ads')));
    expect(pubspec, isNot(contains('http:')));
    expect(pubspec, isNot(contains('shared_preferences')));
  });

  test('lib/ runtime sources make zero network socket or HTTP client calls', () {
    final libDir = Directory('${_findProjectRoot().path}/lib');
    expect(libDir.existsSync(), isTrue);
    final dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(dartFiles, isNotEmpty);

    const forbiddenApis = <String>[
      'HttpClient',
      'WebSocket',
      'Socket.connect',
      'ServerSocket',
      'RawSocket',
      'RawDatagramSocket',
      'Uri.http',
      'Uri.https',
      'http://',
      'https://',
    ];

    for (final file in dartFiles) {
      final code = _stripComments(file.readAsStringSync());
      for (final token in forbiddenApis) {
        expect(code, isNot(contains(token)), reason: '${file.path} contains $token');
      }
    }
  });

  test('MainActivity.kt Android host remains strictly offline with no network or WebView APIs', () {
    final kt = _stripComments(
      _readRootFile(
        'android/app/src/main/kotlin/com/embasicgames/block_plasma_neon_grid/MainActivity.kt',
      ),
    );
    const forbiddenKotlin = <String>[
      'HttpURLConnection',
      'URL(',
      'Socket(',
      'ServerSocket',
      'OkHttp',
      'Retrofit',
      'WebView',
      'http://',
      'https://',
    ];
    for (final token in forbiddenKotlin) {
      expect(kt, isNot(contains(token)), reason: 'MainActivity.kt contains $token');
    }
  });

  test('.gitignore protects release keystore and signing properties from commits', () {
    final gitignore = _readRootFile('.gitignore');
    for (final pattern in <String>[
      'android/key.properties',
      '*.keystore',
      '*.jks',
      '*.p12',
      '*.pem',
      '*.key',
    ]) {
      expect(gitignore, contains(pattern));
    }
  });

  test('PRIVACY_POLICY.md and DATA_SAFETY.md document exact offline storage, backup parity, and zero collection', () {
    final privacy = _readRootFile('PRIVACY_POLICY.md');
    expect(privacy, contains('Block Plasma: Neon Grid'));
    expect(privacy, contains('Embasic Games'));
    expect(privacy, contains('game-state.json'));
    expect(privacy, contains('app-settings.json'));
    expect(privacy, contains('player-stats.json'));
    expect(privacy, contains('Türkçe'));
    expect(privacy, contains('English'));
    expect(privacy, contains('OS-level backup'));
    expect(privacy, contains('işletim sistemi'));

    final dataSafety = _readRootFile('docs/play_store/DATA_SAFETY.md');
    expect(dataSafety, contains('Data collected: None'));
    expect(dataSafety, contains('Data shared: None'));
    expect(dataSafety, contains('Clear All Local Data'));
    expect(dataSafety, contains('allowBackup'));
  });

  test('Play Store listing EN/TR respects character limits and RELEASE_CHECKLIST.md covers full CI & AAB', () {
    final listing = _readRootFile('docs/play_store/LISTING_EN_TR.md');
    final titleMatch = RegExp(r'^TITLE:\s*(.+)$', multiLine: true).firstMatch(listing);
    final shortEnMatch =
        RegExp(r'^SHORT_EN:\s*(.+)$', multiLine: true).firstMatch(listing);
    final shortTrMatch =
        RegExp(r'^SHORT_TR:\s*(.+)$', multiLine: true).firstMatch(listing);

    expect(titleMatch, isNotNull);
    expect(shortEnMatch, isNotNull);
    expect(shortTrMatch, isNotNull);
    expect(titleMatch!.group(1)!.trim().length, lessThanOrEqualTo(30));
    expect(shortEnMatch!.group(1)!.trim().length, lessThanOrEqualTo(80));
    expect(shortTrMatch!.group(1)!.trim().length, lessThanOrEqualTo(80));
    expect(shortTrMatch.group(1)!, contains('Reklamsız'));
    expect(shortTrMatch.group(1)!, contains('bulmacası'));
    expect(listing, contains('CONTENT_RATING:'));
    expect(listing, contains('MONETIZATION:'));

    final checklist = _readRootFile('docs/RELEASE_CHECKLIST.md');
    expect(checklist, contains('flutter build appbundle --release'));
    expect(checklist, contains('android/key.properties'));
    expect(checklist, contains('android_emulator_smoke.sh'));
    expect(checklist, contains('tool/capture_gameplay_test.dart'));
    expect(checklist, contains('allowBackup'));
  });

  test('CHANGELOG.md documents version 0.1.0+1 and core offline milestones', () {
    final changelog = _readRootFile('CHANGELOG.md');
    expect(changelog, contains('0.1.0+1'));
    expect(changelog, contains('GameEngine'));
    expect(changelog, contains('Atomic'));
    expect(changelog, contains('AudioTrack'));
    expect(changelog, contains('Reduce Motion'));
    expect(changelog, contains('Türkçe'));
    expect(changelog, contains('PlayerStats'));
    expect(changelog, contains('PRIVACY_POLICY.md'));
    expect(changelog, contains('scripts/verify_local_ci.sh'));
  });

  test('README.md reflects current offline features, architecture, and verification workflow', () {
    final readme = _readRootFile('README.md');
    expect(readme, contains('Portrait 8×8'));
    expect(readme, contains('GameEngine'));
    expect(readme, contains('3.47.7'));
    expect(readme, contains('001-clean-build.md'));
    expect(readme, contains('SettingsScreen'));
    expect(readme, contains('PlayerStats'));
    expect(readme, contains('AudioTrack'));
    expect(readme, contains('Reduce Motion'));
    expect(readme, contains('Türkçe'));
    expect(readme, contains('PRIVACY_POLICY.md'));
    expect(readme, contains('scripts/verify_local_ci.sh'));
  });

  test('scripts/verify_local_ci.sh enforces safe bash checks matching CI offline gates', () {
    final script = _readRootFile('scripts/verify_local_ci.sh');
    expect(script.startsWith('#!/usr/bin/env bash'), isTrue);
    expect(script, contains('set -euo pipefail'));
    expect(script, contains('command -v'));
    expect(script, contains('-x android/gradlew'));
    expect(script, contains('git rev-parse --is-inside-work-tree'));
    expect(script, contains('flutter pub get'));
    expect(script, contains('git diff --exit-code -- pubspec.lock'));
    expect(script, contains('flutter analyze'));
    expect(script, contains('flutter test --reporter expanded'));
    expect(
      script,
      contains('flutter test --update-goldens --reporter expanded tool/capture_gameplay_test.dart'),
    );
    expect(script, contains('tool/goldens'));
    expect(script, contains('-ne 4'));
    expect(script, contains('--clean-goldens'));
    expect(script, contains('flutter build apk --debug'));
    expect(script, contains('sha256sum'));
    expect(script, isNot(contains('flutter create')));
    expect(script, isNot(contains('storePassword')));
  });

  test('README.md and CI workflow maintain matching pinned Flutter version and patch instructions', () {
    final workflow = _readRootFile('.github/workflows/android-debug.yml');
    expect(workflow, contains("flutter-version: '3.47.7'"));

    final readme = _readRootFile('README.md');
    expect(readme, contains('3.47.7'));
    expect(readme, contains('CUMULATIVE_PATCH.diff.gz.b64'));
    expect(readme, contains('base64 -d'));
    expect(readme, contains('gzip -dc'));
    expect(readme, contains('android_emulator_smoke.sh'));
    expect(readme, contains('downloaded-apk'));
    expect(readme, contains('--clean-goldens'));
  });

  test('Release documentation files avoid trailing whitespace and CI scripts remain valid', () {
    const docs = <String>[
      'PRIVACY_POLICY.md',
      'docs/play_store/DATA_SAFETY.md',
      'docs/play_store/LISTING_EN_TR.md',
      'docs/RELEASE_CHECKLIST.md',
      'CHANGELOG.md',
      'README.md',
    ];
    for (final path in docs) {
      final lines = _readRootFile(path).split('\n');
      for (var i = 0; i < lines.length; i++) {
        expect(
          lines[i],
          equals(lines[i].trimRight()),
          reason: '$path line ${i + 1} has trailing whitespace',
        );
      }
    }

    for (final scriptPath in <String>[
      'scripts/android_emulator_smoke.sh',
      'scripts/verify_local_ci.sh',
    ]) {
      final script = _readRootFile(scriptPath);
      expect(script.startsWith('#!/usr/bin/env bash'), isTrue);
      expect(script, contains('set -euo pipefail'));
    }
  });
}
