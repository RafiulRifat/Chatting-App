import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/thread.dart';

typedef Data = Map<String, dynamic>;
typedef Doc = QueryDocumentSnapshot<Data>;

typedef Attachment = ({String kind, Uint8List bytes, String name});
const partSize = 768 * 1024;
const maxUpload = partSize * 4;
List<Uint8List> splitFile(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxUpload) throw const FormatException();
  return [
    for (int i = 0; i < bytes.length; i += partSize)
      Uint8List.sublistView(bytes, i, (i + partSize).clamp(0, bytes.length))
  ];
}

bool isGroup(String id) => id.startsWith('g-');

class ChatService {
  DocumentReference<Data> get profile => profiles.doc(me);
  DocumentReference<Data> get prefs =>
      profile.collection('preferences').doc('inbox');
  Future<void> preference(String field, String id, bool on) => prefs.set({
        field: on ? FieldValue.arrayUnion([id]) : FieldValue.arrayRemove([id])
      }, SetOptions(merge: true));
  Future<void> updateProfile(
      String name, String bio, String handle, int avatar) async {
    await db.runTransaction((tx) async {
      final old = (await tx.get(profile)).data()?['handle'] ?? '';
      if (old != handle) {
        if (handle.isNotEmpty) {
          final ref = db.collection('handles').doc(handle);
          if ((await tx.get(ref)).exists) throw StateError('Username taken');
          tx.set(ref, {'uid': me});
        }
        if (old != '') tx.delete(db.collection('handles').doc(old));
      }
      tx.set(
          profile,
          {
            'name': name,
            'bio': bio,
            'avatar': avatar,
            if (handle.isNotEmpty) 'handle': handle,
            if (old != '' && handle.isEmpty) 'handle': FieldValue.delete()
          },
          SetOptions(merge: true));
    });
  }

  Future<void> postStatus(String? text, [Attachment? media]) {
    final batch = db.batch();
    final ref = profile.collection('status').doc('current');
    if (text == null) {
      batch.delete(ref);
    } else {
      batch.set(ref, {
        'text': text,
        'created': FieldValue.serverTimestamp(),
        if (media != null) ...{'kind': media.kind, 'bytes': Blob(media.bytes)}
      });
    }
    batch.update(profile, {
      'statusAt':
          text == null ? FieldValue.delete() : FieldValue.serverTimestamp()
    });
    return batch.commit();
  }

  Future<String> createGroup(String title) async {
    final id = 'g-${rooms.doc().id}';
    await rooms.doc(id).set({
      'title': title,
      'owner': me,
      'members': [me],
      'updated': FieldValue.serverTimestamp()
    });
    return id;
  }

  Future<void> typing(String peer, bool on) {
    final ref = room(peer).collection('typing').doc(me);
    return on
        ? ref.set({'peer': peer, 'at': FieldValue.serverTimestamp()})
        : ref.delete();
  }

  Future<void> report(String subject, String reason, [String excerpt = '']) =>
      db.collection('reports').doc().set({
        'author': me,
        'subject': subject,
        'reason': reason,
        'excerpt': excerpt,
        'created': FieldValue.serverTimestamp()
      });

  final db = FirebaseFirestore.instance;
  final me = FirebaseAuth.instance.currentUser!.uid;
  CollectionReference<Data> get profiles => db.collection('profiles');
  CollectionReference<Data> get rooms => db.collection('chat_rooms');
  CollectionReference<Data> get blocked =>
      profiles.doc(me).collection('blocked');
  DocumentReference<Data> room(String peer) =>
      rooms.doc(isGroup(peer) ? peer : threadId(me, peer));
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
  Future<void> send(String peer, String id, String text, String? reply,
      [Attachment? file]) {
    final body = validatedText(text);
    if (body == null) throw ArgumentError('Invalid message');
    final batch = db.batch();
    batch.set(
        room(peer),
        {
          if (!isGroup(peer)) 'members': [me, peer]..sort(),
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
      if (reply != null) 'reply': reply,
      if (file != null) 'kind': file.kind,
      if (file != null && file.bytes.length > partSize)
        'parts': (file.bytes.length / partSize).ceil(),
    });
    if (file != null) {
      final ref = room(peer).collection('files').doc(id);
      final pieces = splitFile(file.bytes);
      batch.set(ref, {'bytes': Blob(pieces.first)});
      for (int i = 1; i < pieces.length; i++) {
        batch
            .set(ref.collection('parts').doc('$i'), {'bytes': Blob(pieces[i])});
      }
    }
    return batch.commit();
  }

  Future<void> edit(Doc doc, String? text) {
    final batch = db.batch();
    batch.update(doc.reference, {
      'message': text ?? '',
      'deleted': text == null,
      'edited': FieldValue.serverTimestamp()
    });
    if (text == null && doc.data().containsKey('kind')) {
      final ref = doc.reference.parent.parent!.collection('files').doc(doc.id);
      batch.delete(ref);
      for (int i = 1; i < (doc.data()['parts'] ?? 1); i++) {
        batch.delete(ref.collection('parts').doc('$i'));
      }
    }
    return batch.commit();
  }

  Future<void> react(Doc doc, String? emoji) =>
      doc.reference.update({'reactions.$me': emoji ?? FieldValue.delete()});
}
