import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError('Register this platform on the new Firebase project first.');
  }

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyCOR3AQ1Qa6sQSVJFDnn4YnmLQQrGmWf-o',
    appId: '1:951128041911:web:016e75f97af63fd2a42032',
    messagingSenderId: '951128041911',
    projectId: 'kotha-barta-rafiul79',
    authDomain: 'kotha-barta-rafiul79.firebaseapp.com',
  );
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyCCsIfWDPAaKpK1wkFtxa0E7JfzVxTbpmk',
    appId: '1:951128041911:android:42d6eb173998e829a42032',
    messagingSenderId: '951128041911',
    projectId: 'kotha-barta-rafiul79',
  );
}
