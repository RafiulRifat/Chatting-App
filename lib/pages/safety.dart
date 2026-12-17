import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'tools.dart';
import 'operations.dart';
import '../services/chat/chat_service.dart';

class SafetyCenter extends StatefulWidget {
  const SafetyCenter({super.key});
  @override
  State<SafetyCenter> createState() => _SafetyState();
}

class _SafetyState extends State<SafetyCenter> {
  final chat = ChatService();
  late final request = chat.db.collection('deletion_requests').doc(chat.me);
  late final pending = request.snapshots();
  late final token = FirebaseAuth.instance.currentUser!.getIdTokenResult();
  Future<void> deletion(bool cancel) async {
    if (!await confirm(
        context,
        cancel
            ? 'Cancel the pending request?'
            : 'Request removal of your account and associated data? A moderator must process this request.')) {
      return;
    }
    try {
      if (cancel) {
        await request.delete();
      } else {
        await request.set({'at': FieldValue.serverTimestamp()});
      }
    } catch (_) {
      if (mounted) toast(context, 'Request could not be saved.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Safety & privacy')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text(
            'Kotha Barta is a portfolio beta. Use a unique password. Avoid personal, confidential or financial information.'),
        const ListTile(
            leading: Icon(Icons.people_outline),
            title: Text('Who sees my profile?'),
            subtitle: Text(
                'Signed-in users can find your name, username, photo and bio. Activity sharing is optional. Friend requests are optional and do not restrict who can message you.')),
        const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Message storage'),
            subtitle: Text(
                'Encrypted notes require a separate key. Ordinary text, metadata and attachments are readable by the backend. Group codes grant access to earlier messages. Share them privately.')),
        const ListTile(
            leading: Icon(Icons.flag_outlined),
            title: Text('Reporting and blocking'),
            subtitle: Text(
                'Spam, harassment, impersonation and illegal material are prohibited. Use the message menu to submit an excerpt for review. Block people to prevent direct messages. Shared groups remain visible.')),
        const ListTile(
            leading: Icon(Icons.schedule),
            title: Text('Retention'),
            subtitle: Text(
                'Updates stop displaying after 24 hours. The stored text stays until replaced or removed. Messages remain until deleted. Drafts, hidden messages and stars are device preferences.')),
        StreamBuilder(
            stream: pending,
            builder: (_, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              final exists = snap.data!.exists;
              return ListTile(
                  leading: const Icon(Icons.person_remove_outlined),
                  title: Text(exists
                      ? 'Deletion requested'
                      : 'Request account deletion'),
                  subtitle: Text(exists
                      ? 'Tap to cancel before review'
                      : 'Submit a request for manual review.'),
                  onTap: () => deletion(exists));
            }),
        const Operations(),
        FutureBuilder(
            future: token,
            builder: (_, s) => s.data?.claims?['moderator'] == true
                ? FilledButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const Moderation())),
                    child: const Text('Moderation queue'))
                : const SizedBox.shrink())
      ]));
}

class Moderation extends StatelessWidget {
  const Moderation({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
      length: 2,
      child: Scaffold(
          appBar: AppBar(
              title: const Text('Moderation'),
              bottom: const TabBar(tabs: [
                Tab(text: 'Reports'),
                Tab(text: 'Deletion requests')
              ])),
          body: TabBarView(children: [
            for (final collection in ['reports', 'deletion_requests'])
              StreamBuilder(
                  stream: FirebaseFirestore.instance
                      .collection(collection)
                      .orderBy(collection == 'reports' ? 'created' : 'at',
                          descending: true)
                      .limit(80)
                      .snapshots(),
                  builder: (ctx, s) {
                    if (s.hasError) {
                      return const Center(child: Text('Access unavailable'));
                    }
                    if (!s.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (s.data!.docs.isEmpty) {
                      return const Center(child: Text('No requests'));
                    }
                    return ListView(children: [
                      for (final doc in s.data!.docs)
                        if (collection == 'reports')
                          Card(
                              child: ExpansionTile(
                                  title: Text(doc.data()['reason']),
                                  subtitle: Text(doc.data()['subject']),
                                  children: [
                                SelectableText(doc.data()['excerpt']),
                                TextButton(
                                    onPressed: () async {
                                      try {
                                        await doc.reference.update({
                                          'resolved':
                                              doc.data()['resolved'] != true
                                        });
                                      } catch (_) {
                                        if (ctx.mounted) {
                                          toast(ctx, 'Update failed');
                                        }
                                      }
                                    },
                                    child: Text(doc.data()['resolved'] == true
                                        ? 'Reopen'
                                        : 'Mark resolved'))
                              ]))
                        else
                          ListTile(
                              title: SelectableText(doc.id),
                              subtitle: Text(clock(ctx, doc.data()['at'])))
                    ]);
                  })
          ])));
}
