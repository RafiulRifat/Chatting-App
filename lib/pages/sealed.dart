import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';

const sealedPrefix = '🔒 KB1 ';
final _cipher = AesGcm.with256bits();
Future<String> makeKey() async =>
    base64UrlEncode(await (await _cipher.newSecretKey()).extractBytes());
SecretKey _key(String value) {
  final bytes = base64Url.decode(value.trim());
  if (bytes.length != 32) throw const FormatException();
  return SecretKey(bytes);
}

Future<String> seal(String input, String key, String path) async {
  final bytes = utf8.encode(input);
  if (bytes.length > 1400 || input.trim().isEmpty) {
    throw const FormatException();
  }
  final box = await _cipher.encrypt(bytes,
      secretKey: _key(key), aad: utf8.encode(path));
  return sealedPrefix + base64UrlEncode(box.concatenation());
}

Future<String> unseal(String value, String key, String path) async {
  final box = SecretBox.fromConcatenation(
      base64Url.decode(value.substring(sealedPrefix.length)),
      nonceLength: 12,
      macLength: 16);
  return utf8.decode(
      await _cipher.decrypt(box, secretKey: _key(key), aad: utf8.encode(path)));
}

class PrivateNote extends StatefulWidget {
  final String path;
  final String? message;
  const PrivateNote(this.path, {super.key, this.message});
  @override
  State<PrivateNote> createState() => _Note();
}

class _Note extends State<PrivateNote> {
  final keyInput = TextEditingController(), text = TextEditingController();
  String? result, error;
  bool show = false, busy = false;
  @override
  void dispose() {
    keyInput.dispose();
    text.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.message == null) {
        final value = await seal(text.text, keyInput.text, widget.path);
        if (mounted) Navigator.pop(context, value);
      } else {
        final value = await unseal(widget.message!, keyInput.text, widget.path);
        if (mounted) setState(() => result = value);
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            error = 'Check the key and message. Maximum 1,400 UTF-8 bytes.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
          title: const Text('Encrypted note'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (result != null)
              SelectableText(result!)
            else ...[
              const Text(
                  'Only this note is encrypted. Share the random key in person or through a separate secure channel. Save it securely. The app cannot recover it.'),
              TextField(
                  controller: keyInput,
                  obscureText: !show,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                      labelText: 'Shared key',
                      suffixIcon: IconButton(
                          tooltip: 'Show or hide key',
                          onPressed: () => setState(() => show = !show),
                          icon: Icon(show
                              ? Icons.visibility_off
                              : Icons.visibility)))),
              if (widget.message == null) ...[
                TextButton(
                    onPressed: () async {
                      final s = await makeKey();
                      if (mounted) {
                        setState(() {
                          keyInput.text = s;
                          show = true;
                        });
                      }
                    },
                    child: const Text('Generate new key')),
                TextField(
                    controller: text,
                    minLines: 2,
                    maxLines: 4,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Note'))
              ],
              if (error != null) Text(error!)
            ]
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text('Close')),
            if (result == null)
              FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(
                      widget.message == null ? 'Encrypt and send' : 'Decrypt'))
          ]);
}
