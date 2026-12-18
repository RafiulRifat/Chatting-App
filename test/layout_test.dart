import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_barta/components/conversation_art.dart';
import 'package:kotha_barta/services/auth/login_or_register.dart';
import 'package:kotha_barta/themes/chat_theme.dart';

void main() {
  for (final width in [320.0, 1024.0, 1440.0]) {
    testWidgets('Sign in and registration at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: chatTheme(width == 1024 ? Brightness.dark : Brightness.light),
        home: const LoginOrRegister(),
      ));
      expect(find.byType(ConversationArt),
          width >= 930 ? findsOneWidget : findsNothing);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide password'), findsOneWidget);
      await tester.ensureVisible(find.text('Create an account'));
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  }
}
