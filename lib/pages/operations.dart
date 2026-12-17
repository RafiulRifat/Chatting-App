import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/chat/chat_service.dart';
import 'tools.dart';

bool get androidPush =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<void> signOutSafely() async {
  final auth = FirebaseAuth.instance;
  if (androidPush && auth.currentUser != null) {
    try {
      await FirebaseMessaging.instance
          .deleteToken()
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    try {
      await FirebaseFirestore.instance
          .collection('devices')
          .doc(auth.currentUser!.uid)
          .delete()
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }
  await auth.signOut();
}

class Operations extends StatefulWidget {
  const Operations({super.key});
  @override
  State<Operations> createState() => _Ops();
}

class _Ops extends State<Operations> {
  final chat = ChatService();
  late final device = chat.db.collection('devices').doc(chat.me);
  late final worker = chat.db.doc('operations/worker').snapshots();
  bool busy = false;
  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (_) {
      if (mounted) {
        toast(context, 'Request failed. Check credentials and connection.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggle(bool enabled) async {
    final fcm = FirebaseMessaging.instance;
    if (enabled) {
      final permission = await fcm.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized) {
        throw StateError('Permission required');
      }
      final token = await fcm.getToken();
      if (token == null) throw StateError('Unavailable');
      await device.set({'token': token});
    } else {
      await device.delete();
      await fcm.deleteToken();
    }
  }

  Future<void> erase() async {
    String password = '';
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Permanently close account?'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'This cannot be undone. Your account, profile and your posts in current chats will be removed. Group ownership transfers to another member. Reports, identifiers, other people’s copies, prior groups and local data may remain.'),
                  TextField(
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: true,
                      decoration:
                          const InputDecoration(labelText: 'Confirm password'),
                      onChanged: (v) => password = v)
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete permanently'))
                ]));
    if (confirmed != true || password.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser!;
    await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password));
    await user.getIdToken(true);
    await chat.db
        .collection('erase_jobs')
        .doc(chat.me)
        .set({'confirm': true, 'at': FieldValue.serverTimestamp()});
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext c) => StreamBuilder<DocumentSnapshot<Data>>(
      stream: worker,
      builder: (c, s) {
        final at = s.data?.data()?['at'];
        final online = at is Timestamp &&
            DateTime.now().difference(at.toDate()).inMinutes < 5 &&
            !s.data!.metadata.isFromCache;
        return Column(children: [
          if (androidPush)
            StreamBuilder<DocumentSnapshot<Data>>(
                stream: device.snapshots(),
                builder: (c, d) => SwitchListTile(
                    title: const Text('Android message notifications'),
                    subtitle: Text(online
                        ? 'One registered phone per account. No message previews.'
                        : 'Delivery service offline'),
                    value: d.data?.exists == true,
                    onChanged: busy || (!online && d.data?.exists != true)
                        ? null
                        : (v) => run(() => toggle(v)))),
          if (online)
            ListTile(
                leading: const Icon(Icons.delete_forever),
                title: const Text('Permanently close account'),
                onTap: busy ? null : () => run(erase))
        ]);
      });
}
