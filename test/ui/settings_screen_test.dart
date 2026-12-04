import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/features/settings/settings_screen.dart';
import 'package:block_plasma_neon_grid/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SettingsScreen updates audio/haptics/calm toggles and notifies parent',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 873);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    var current = const AppSettings();
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => SettingsScreen(
          settings: current,
          onSettingsChanged: (next) => setState(() => current = next),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-sound-switch')));
    await tester.pumpAndSettle();
    expect(current.soundEnabled, isFalse);

    await tester.tap(find.byKey(const ValueKey('settings-haptics-switch')));
    await tester.pumpAndSettle();
    expect(current.hapticsEnabled, isFalse);

    await tester.tap(find.byKey(const ValueKey('settings-calm-switch')));
    await tester.pumpAndSettle();
    expect(current.calmEffects, isTrue);
  });

  testWidgets('SettingsScreen switches locale between English and Turkish live',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 873);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    var current = const AppSettings();
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => SettingsScreen(
          settings: current,
          onSettingsChanged: (next) => setState(() => current = next),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.of('en').settingsTitle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lang-tr')));
    await tester.pumpAndSettle();
    expect(current.localeCode, 'tr');
    expect(find.text(AppStrings.of('tr').settingsTitle), findsOneWidget);
  });

  testWidgets('SettingsScreen info dialogs render without overflow on 320x640 at 2.0x text scale',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: MaterialApp(
        home: SettingsScreen(
          settings: const AppSettings(),
          onSettingsChanged: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final keyId in [
      'settings-how-to-play',
      'settings-privacy',
      'settings-credits',
    ]) {
      final item = find.byKey(ValueKey(keyId));
      final settingsList = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(ListView),
      );
      final scrollable = find.descendant(
        of: settingsList,
        matching: find.byType(Scrollable),
      );
      expect(scrollable, findsOneWidget);
      await tester.scrollUntilVisible(
        item, 160, scrollable: scrollable, maxScrolls: 20,
      );
      await tester.pumpAndSettle();
      expect(item.hitTestable(), findsOneWidget);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byKey(const ValueKey('info-dialog-close')).hitTestable(),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('info-dialog-close')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    }
  });
}
