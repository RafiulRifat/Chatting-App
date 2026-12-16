import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kotha_barta/services/auth/auth_gate.dart';
import 'package:kotha_barta/firebase_options.dart';
import 'package:kotha_barta/themes/theme_provider.dart';
import 'package:provider/provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const host = String.fromEnvironment('EMULATOR_HOST');
  await Firebase.initializeApp(
    options: host.isEmpty
        ? DefaultFirebaseOptions.currentPlatform
        : const FirebaseOptions(
            apiKey: 'demo-key',
            appId: '1:123456789:web:abc123',
            messagingSenderId: '123456789',
            projectId: 'demo-kotha',
          ),
  );
  if (host.isNotEmpty) {
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8086);
  }
  runApp(
    ChangeNotifierProvider(
      create: (context) => ThemeProvider(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kotha Barta',
      debugShowCheckedModeBanner: false,
      home: const AuthGate(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('bn')],
      locale: Locale(context.watch<ThemeProvider>().bangla ? 'bn' : 'en'),
      theme: Provider.of<ThemeProvider>(context).themeData,
    );
  }
}
