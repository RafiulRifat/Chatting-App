import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_barta/models/thread.dart';

void main() {
  test('both people keep the original conversation path', () {
    expect(threadId('b', 'a'), 'a_b');
    expect(threadId('a', 'b'), threadId('b', 'a'));
    expect(() => threadId('a', 'a'), throwsArgumentError);
  });
  test('messages retain Bangla and emoji and reject empty or oversized input',
      () {
    expect(validatedText('  হ্যালো 🌿 '), 'হ্যালো 🌿');
    expect(validatedText('  '), isNull);
    expect(validatedText('a' * 2001), isNull);
  });
  test('unread applies to incoming messages until opened', () {
    expect(hasUnread('b', 'a', 'new', 'old'), isTrue);
    expect(hasUnread('a', 'a', 'new', 'old'), isFalse);
    expect(hasUnread('b', 'a', 'new', 'new'), isFalse);
  });
}
