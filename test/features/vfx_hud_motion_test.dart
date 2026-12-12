import 'dart:io';
import 'dart:ui' as ui;

import 'package:block_plasma_neon_grid/data/app_settings.dart';
import 'package:block_plasma_neon_grid/design/tokens.dart';
import 'package:block_plasma_neon_grid/features/game/feedback_service.dart';
import 'package:block_plasma_neon_grid/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/startup_fixtures.dart';
import '../ui/classic_move_durability_test.dart' as h;

const _screen = ValueKey('vfx04-hud-screen');
final _capture = Platform.environment['BP_VFX_HUD_CAPTURE'] == '1';

Finder _pulse(String kind) => find.byKey(ValueKey('$kind-pulse-1'));
double _scale(WidgetTester t, String kind) {
  final f = find.descendant(of: _pulse(kind), matching: find.byType(Transform));
  expect(f, findsOneWidget);
  final matrix = t.widget<Transform>(f).transform;
  expect(matrix.entry(0,0),closeTo(matrix.entry(1,1),0.000001));
  return matrix.entry(0,0);
}
double _opacity(WidgetTester t) {
  final f = find.descendant(of: _pulse('combo'), matching: find.byType(Opacity));
  expect(f, findsOneWidget);
  return t.widget<Opacity>(f).opacity;
}
void _still(WidgetTester t, String label) {
  final score = _scale(t,'score'), combo = _scale(t,'combo'), opacity = _opacity(t);
  debugPrint('VFX04-HUD-SAMPLE $label score=$score combo=$combo opacity=$opacity');
  expect([score,combo,opacity],everyElement(closeTo(1,0.000001)),
      reason: 'both HUD transforms and combo opacity must settle immediately: $label');
}
Future<void> _frame(WidgetTester t, String name) async {
  if (!_capture) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_screen));
  expect(boundary.debugNeedsPaint,isFalse);
  final image = boundary.toImageSync(pixelRatio:1);
  try {
    await t.runAsync(() async {
      final png = (await image.toByteData(format:ui.ImageByteFormat.png))!;
      Directory('vfx-hud-frames').createSync(recursive:true);
      File('vfx-hud-frames/$name.png').writeAsBytesSync(
          png.buffer.asUint8List(png.offsetInBytes,png.lengthInBytes));
    });
  } finally { image.dispose(); }
}
Future<void> _mount(WidgetTester t,h.Harness game,ValueNotifier<bool> os,
    ValueNotifier<AppSettings> settings) async {
  // Explicit dark palette, matching production colors. The widget test font
  // remains the test font; do not mistake this for physical typography.
  await t.pumpWidget(MaterialApp(
    theme: ThemeData(brightness:Brightness.dark,
      scaffoldBackgroundColor:PlasmaColors.background,
      colorScheme:ColorScheme.fromSeed(seedColor:PlasmaColors.cyan,
        brightness:Brightness.dark)),
    builder: (context,child) => ValueListenableBuilder<bool>(
      valueListenable:os,builder:(context,reduce,_) => MediaQuery(
        data:MediaQuery.of(context).copyWith(disableAnimations:reduce),
        child:RepaintBoundary(key:_screen,child:child!))),
    home:ClassicScreen(repository:game.repo,
      settingsRepository:StartupSettingsFixture(settings.value),
      statsRepository:game.stats,feedbackService:game.feedback,
      initialSettings:settings.value,settingsListenable:settings),
  ));
  await t.pumpAndSettle();
}
void main() {
  for(final channel in ['os','calm']) {
    testWidgets('VFX04 HUD01 $channel mid-pulse settles both HUD transforms immediately',
      (t) async {
      h.screen(t);
      final game=h.Harness(h.lineClear());
      final os=ValueNotifier(false), settings=ValueNotifier(const AppSettings());
      await _mount(t,game,os,settings);
      await h.move(t,7);
      await t.pump();
      await t.pump(const Duration(milliseconds:30));
      final s=_scale(t,'score'), c=_scale(t,'combo'), a=_opacity(t);
      debugPrint('VFX04-HUD-SAMPLE $channel before30 score=$s combo=$c opacity=$a');
      expect(s,greaterThan(1));
      expect(c,isNot(closeTo(1,0.000001)));
      expect(h.painter(t).effect!.isIdle,isFalse);
      await _frame(t,'$channel-before-030ms');
      if(channel=='os'){os.value=true;}else{
        settings.value=settings.value.copyWith(calmEffects:true);
      }
      await t.pump();
      expect(h.painter(t).effect!.isIdle,isTrue);
      _still(t,'$channel next');
      await _frame(t,'$channel-next');
      await t.pump(const Duration(milliseconds:16));
      _still(t,'$channel plus16');
      os.value=false;
      settings.value=settings.value.copyWith(calmEffects:false);
      await t.pump();
      _still(t,'$channel disabled');
      await t.pump(const Duration(milliseconds:200));
      _still(t,'$channel settled');
      await _frame(t,'$channel-settled');
      h.committed(t,game,game.candidate(7),cue:GameFeedbackEvent.lineClear);
      await h.unmount(t);
      os.dispose();settings.dispose();
    });
  }
}
