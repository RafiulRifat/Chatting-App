import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/thread.dart';

typedef Data = Map<String, dynamic>;
typedef Doc = QueryDocumentSnapshot<Data>;

class ChatService {
  final db = FirebaseFirestore.instance;
  final me = FirebaseAuth.instance.currentUser!.uid;
  CollectionReference<Data> get profiles => db.collection('profiles');
  CollectionReference<Data> get rooms => db.collection('chat_rooms');
  CollectionReference<Data> get blocked =>
      profiles.doc(me).collection('blocked');
  DocumentReference<Data> room(String peer) => rooms.doc(threadId(me, peer));
  CollectionReference<Data> messages(String peer) =>
      room(peer).collection('messages');
  Stream<QuerySnapshot<Data>> history(String peer, int count) => messages(peer)
      .orderBy('timestamp', descending: true)
      .limit(count)
      .snapshots(includeMetadataChanges: true);
  Stream<QuerySnapshot<Data>> get inbox =>
      rooms.where('members', arrayContains: me).snapshots();
  Future<void> setBlocked(String peer, bool block) => block
      ? blocked.doc(peer).set({'blocked': true})
      : blocked.doc(peer).delete();
  Future<void> seen(String peer, String id) =>
      room(peer).update({'seen.$me': id});
  Future<void> send(String peer, String id, String text, String? reply) {
    final body = validatedText(text);
    if (body == null) throw ArgumentError('Invalid message');
    final batch = db.batch();
    batch.set(
        room(peer),
        {
          'members': [me, peer]..sort(),
          'last': id,
          'sender': me,
          'updated': FieldValue.serverTimestamp()
        },
        SetOptions(merge: true));
    batch.set(messages(peer).doc(id), {
      'senderID': me,
      'receiverID': peer,
      'message': body,
      'timestamp': FieldValue.serverTimestamp(),
      if (reply != null) 'reply': reply
    });
    return batch.commit();
  }

  Future<void> edit(Doc doc, String? text) => doc.reference.update({
        'message': text ?? '',
        'deleted': text == null,
        'edited': FieldValue.serverTimestamp()
      });
  Future<void> react(Doc doc, String? emoji) =>
      doc.reference.update({'reactions.$me': emoji ?? FieldValue.delete()});
}
