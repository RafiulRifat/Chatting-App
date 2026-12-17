import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_barta/pages/sealed.dart';
import 'package:kotha_barta/services/chat/chat_service.dart';
import 'dart:typed_data';

void main() {
  test('notes use distinct nonces and authenticate the document path',
      () async {
    final k = await makeKey();
    final a = await seal('ঢাকা', k, 'room/1');
    expect(a, isNot(contains('ঢাকা')));
    expect(await seal('ঢাকা', k, 'room/1'), isNot(a));
    expect(await unseal(a, k, 'room/1'), 'ঢাকা');
    await expectLater(unseal(a, k, 'room/2'), throwsA(anything));
    await expectLater(unseal(a, await makeKey(), 'room/1'), throwsA(anything));
    await expectLater(seal('x' * 1401, k, 'room/2'), throwsFormatException);
  });
  test('split uploads stay within the 4 part cap', () {
    expect(splitFile(Uint8List(partSize + 1)).last.length, 1);
    expect(splitFile(Uint8List(maxUpload)).length, 4);
    expect(() => splitFile(Uint8List(maxUpload + 1)), throwsFormatException);
  });
}
