// Only loaded by the browser branch of the conditional import.
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:flutter/material.dart';

class ClipPreview extends StatefulWidget {
  final Uint8List bytes;
  const ClipPreview(this.bytes, {super.key});
  @override
  State<ClipPreview> createState() => _BrowserClip();
}

class _BrowserClip extends State<ClipPreview> {
  late final url =
      html.Url.createObjectUrlFromBlob(html.Blob([widget.bytes], 'video/mp4'));
  html.VideoElement? player;
  bool failed = false;
  void attach(Object element) {
    if (!mounted) return;
    final v = element as html.VideoElement;
    player = v;
    v.controls = true;
    v.setAttribute('playsinline', '');
    v.style.width = '100%';
    v.style.height = '100%';
    v.style.backgroundColor = 'black';
    v.onError.first.then((_) {
      if (mounted && player == v) setState(() => failed = true);
    });
    v.src = url;
  }

  @override
  void dispose() {
    player?.pause();
    player?.removeAttribute('src');
    player = null;
    html.Url.revokeObjectUrl(url);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? const Text('This browser could not decode the MP4.')
      : SizedBox(
          width: 440,
          height: 250,
          child: HtmlElementView.fromTagName(
              tagName: 'video', onElementCreated: attach));
}
