import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_barta/services/auth/login_or_register.dart';

void main() {
  testWidgets('registration validates credentials before Firebase requests', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginOrRegister()));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.text('Enter your email address.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'sample@example.test');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.textContaining('matching passwords'), findsOneWidget);
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot password?'), findsOneWidget);
  });
}