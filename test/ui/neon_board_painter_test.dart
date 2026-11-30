import 'dart:math' as math;

import 'package:block_plasma_neon_grid/design/neon_board_painter.dart';
import 'package:block_plasma_neon_grid/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _relativeLuminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final bright = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (bright + 0.05) / (dark + 0.05);
}

void main() {
  test('shouldRepaint returns false for identical cells snapshot', () {
    final cells = List<int?>.filled(64, null);
    final a = NeonBoardPainter(cells: cells);
    final b = NeonBoardPainter(cells: cells);
    expect(b.shouldRepaint(a), isFalse);

    final next = List<int?>.of(cells)..[0] = 1;
    final c = NeonBoardPainter(cells: next);
    expect(c.shouldRepaint(a), isTrue);
  });

  test('gridStroke meets non-text 3:1 contrast against board and empty cell', () {
    expect(_contrastRatio(PlasmaColors.gridStroke, PlasmaColors.empty),
        greaterThanOrEqualTo(3.0));
    expect(_contrastRatio(PlasmaColors.gridStroke, PlasmaColors.board),
        greaterThanOrEqualTo(3.0));
    final blockColors = {for (var i = 1; i <= 5; i++) PlasmaColors.block(i)};
    expect(blockColors, hasLength(5));
  });
}
