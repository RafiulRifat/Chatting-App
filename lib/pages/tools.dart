import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/chat/chat_service.dart';

const palettes = [
  Color(0xff007569),
  Color(0xff6155af),
  Color(0xffab482e),
  Color(0xff245995),
  Color(0xffa33270)
];
Widget avatar(Data person, {double radius = 25}) => CircleAvatar(
    radius: radius,
    foregroundImage: person['photo'] is Blob
        ? ResizeImage(MemoryImage((person['photo'] as Blob).bytes), width: 128)
        : null,
    onForegroundImageError: person['photo'] is Blob ? (_, __) {} : null,
    backgroundColor: palettes[(person['avatar'] ?? 0) % palettes.length],
    foregroundColor: Colors.white,
    child: Text(
        (person['name'] as String? ?? '?').characters.first.toUpperCase()));
void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
bool recent(dynamic t, int minutes) =>
    t is Timestamp &&
    DateTime.now().difference(t.toDate()).inSeconds < 60 * minutes;
String clock(BuildContext c, dynamic t) {
  if (t is! Timestamp) return '';
  final d = t.toDate();
  return DateUtils.isSameDay(d, DateTime.now())
      ? TimeOfDay.fromDateTime(d).format(c)
      : MaterialLocalizations.of(c).formatShortDate(d);
}

Future<String?> prompt(BuildContext context, String title, int max) async {
  String value = '';
  return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text(title),
              content: TextField(
                  autofocus: true,
                  maxLength: max,
                  maxLines: max > 80 ? 3 : 1,
                  onChanged: (s) => value = s.trim()),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () {
                      if (value.isNotEmpty) Navigator.pop(ctx, value);
                    },
                    child: const Text('Continue'))
              ]));
}

Future<bool> confirm(BuildContext c, String title) async =>
    await showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(title: Text(title), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Confirm'))
            ])) ??
    false;
