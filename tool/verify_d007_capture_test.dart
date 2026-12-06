// Independent, lossless verification of the archived PNGs. The four
// direct captures must still be byte-identical; the golden encoder may differ.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _rgba(String path) async {
  final bytes = File(path).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      expect(image.width, 393);
      expect(image.height, 873);
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return Uint8List.fromList(rgba.buffer.asUint8List(
          rgba.offsetInBytes, rgba.lengthInBytes));
    } finally { image.dispose(); }
  } finally { codec.dispose(); }
}
void main() {
  testWidgets('D007 canonical golden has identical unmasked RGBA pixels', (t) async {
    await t.runAsync(() async {
      const a = 'd007-evidence/process-a/start-1.png';
      const b = 'd007-evidence/canonical-start.png';
      final x = await _rgba(a), y = await _rgba(b);
      expect(x.length, 393*873*4);
      expect(y.length, x.length);
      var pixels = 0;
      var channels = 0;
      var minX = 393, minY = 873, maxX = -1, maxY = -1;
      for (var i=0; i<x.length; i+=4) {
        var changed = false;
        for (var c=0; c<4; c++) {
          if (x[i+c]!=y[i+c]) { channels++; changed=true; }
        }
        if (changed) {
          pixels++;
          final px=(i~/4)%393, py=(i~/4)~/393;
          if(px<minX)minX=px; if(px>maxX)maxX=px;
          if(py<minY)minY=py; if(py>maxY)maxY=py;
        }
      }
      final result = {'width':393,'height':873,'channels':4,
        'differentPixels':pixels,'differentChannels':channels,
        'bbox':pixels==0?null:[minX,minY,maxX+1,maxY+1],
        'directPngBytes':File(a).lengthSync(),
        'canonicalPngBytes':File(b).lengthSync()};
      File('d007-evidence/canonical-comparison.json').writeAsStringSync(
          jsonEncode(result));
      print('D007-CANONICAL-RGBA ${jsonEncode(result)}');
      expect(pixels,0,reason:'No crop, mask, rescale or pixel normalization');
    });
  });
}
