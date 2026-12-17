import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kotha_barta/pages/media.dart';

void main() {
  for (final lite in [true, false]) {
    test('portrait photo retains proportions with data saver $lite', () {
      final bytes = img.encodePng(img.Image(width: 600, height: 1200));
      final encoded = photoEncode((bytes, lite));
      final decoded = img.decodeJpg(encoded)!;
      expect(decoded.height, lite ? 520 : 1080);
      expect(decoded.width * 2, decoded.height);
      expect(encoded.length, lessThanOrEqualTo(maxFile));
    });
  }

  test('small photos are not upscaled', () {
    final bytes = img.encodeJpg(img.Image(width: 96, height: 64));
    final decoded = img.decodeJpg(photoEncode((bytes, false)))!;
    expect((decoded.width, decoded.height), (96, 64));
  });

  test('rejects non-image input', () {
    final bytes = Uint8List.fromList('not an image'.codeUnits);
    expect(() => photoEncode((bytes, true)), throwsFormatException);
  });
}
