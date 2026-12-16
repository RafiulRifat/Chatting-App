import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final auth = FirebaseAuth.instance;
  User? getCurrentUser() => auth.currentUser;
  Future<UserCredential> signInWithEmailPassword(
          String email, String password) =>
      auth.signInWithEmailAndPassword(email: email.trim(), password: password);
  Future<UserCredential> signUpWithEmailPassword(
          String email, String password) =>
      auth.createUserWithEmailAndPassword(
          email: email.trim(), password: password);
  Future<void> signOut() => auth.signOut();
  Future<void> reset(String email) =>
      auth.sendPasswordResetEmail(email: email.trim());
  Future<void> profile(String name) {
    final uid = auth.currentUser!.uid;
    return FirebaseFirestore.instance
        .collection('profiles')
        .doc(uid)
        .set({'name': name.trim()});
  }
}
