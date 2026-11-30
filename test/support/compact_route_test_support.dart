import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verify the effective route/widget MediaQuery, not just a wrapper.
void expectCompactScale(WidgetTester tester, Finder target, double scale) {
  expect(target, findsOneWidget);
  final context = tester.element(target);
  expect(MediaQuery.sizeOf(context), const Size(320, 640));
  expect(MediaQuery.textScalerOf(context).scale(16), closeTo(16 * scale, 0.001));
}

/// Scroll a materialized control into the actual hit-test region with gestures.
/// Select the outer SingleChildScrollView, not the nested board GridView.
Future<void> revealCompactTarget(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  final screen = Offset.zero & const Size(320, 640);
  bool visible() => target.hitTestable().evaluate().length == 1 &&
      screen.contains(tester.getCenter(target));
  if (!visible()) {
    final outer = find.ancestor(
      of: target, matching: find.byType(SingleChildScrollView),
    );
    expect(outer, findsOneWidget);
    final scroll = find.descendant(
      of: outer, matching: find.byType(Scrollable),
    ).first;
    expect(scroll, findsOneWidget);
    for (var i = 0; i < 20 && !visible(); i++) {
      final rect = tester.getRect(scroll).intersect(screen);
      expect(rect.isEmpty, isFalse);
      final center = tester.getCenter(target);
      final delta = (rect.center.dy - center.dy).clamp(-160.0, 160.0).toDouble();
      final dy = delta.abs() < 35 ? (delta < 0 ? -40.0 : 40.0) : delta;
      // Use the side gutter, away from the board and draggable tray.
      await tester.dragFrom(Offset(rect.left + 6, rect.center.dy), Offset(0, dy));
      await tester.pumpAndSettle();
    }
  }
  expect(target.hitTestable(), findsOneWidget);
  expect(screen.contains(tester.getCenter(target)), isTrue);
}
