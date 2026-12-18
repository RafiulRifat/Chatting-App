import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_barta/services/auth/auth_feedback.dart';

void main() {
  test('duplicate registrations point to sign-in and recovery', () {
    for (final code in [
      'email-already-in-use',
      'auth/email-already-in-use',
      'email-exists'
    ]) {
      expect(authFeedback(code), contains('already registered'));
      expect(authFeedback(code), contains('Forgot password?'));
    }
  });
  test('reset and login failures avoid revealing account status', () {
    expect(authFeedback('user-not-found', reset: true), resetFeedback);
    expect(authFeedback('wrong-password'), authFeedback('user-not-found'));
    expect(authFeedback('network-request-failed'), contains('connection'));
    expect(authFeedback('too-many-requests'), contains('Wait'));
  });
}
