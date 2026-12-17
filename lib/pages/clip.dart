import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'clip_native.dart' if (dart.library.html) 'clip_web.dart';

class ClipPreview extends StatefulWidget {
  final Uint8List bytes;
  const ClipPreview(this.bytes, {super.key});
  @override
  State<ClipPreview> createState() => _Clip();
}

class _Clip extends State<ClipPreview> {
  VideoPlayerController? video;
  Future<void> Function()? clear;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final (v, cleanup) = await openClip(widget.bytes);
      if (!mounted) {
        await v.dispose();
        await cleanup();
        return;
      }
      video = v;
      clear = cleanup;
      await v.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> release() async {
    await video?.dispose();
    await clear?.call();
  }

  @override
  void dispose() {
    release();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final v = video;
    if (failed) return const Text('Cannot play this MP4 on this device.');
    if (v == null || !v.value.isInitialized) {
      return const CircularProgressIndicator();
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
          child: AspectRatio(
              aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
      VideoProgressIndicator(v, allowScrubbing: true),
      ValueListenableBuilder(
          valueListenable: v,
          builder: (_, state, __) => IconButton(
              tooltip: 'Play or pause',
              icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: () => state.isPlaying ? v.pause() : v.play()))
    ]);
  }
}
