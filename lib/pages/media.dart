import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, compute;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart' hide Source;
import 'package:file_selector/file_selector.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import '../services/chat/chat_service.dart';
import 'tools.dart';
import 'clip.dart' if (dart.library.html) 'clip_web.dart';

const maxFile = 240 * 1024;
Uint8List photoEncode((Uint8List, bool) args) {
  final bytes = args.$1;
  final decoder = img.findDecoderForData(bytes);
  final meta = decoder?.startDecode(bytes);
  if (meta == null ||
      meta.width * meta.height > 16000000 ||
      meta.numFrames != 1) throw const FormatException();
  final source = decoder!.decodeFrame(0)!;
  final size = args.$2 ? 520 : 1080;
  final rotated = img.bakeOrientation(source);
  final result = rotated.width <= size && rotated.height <= size
      ? rotated
      : img.copyResize(rotated,
          width: rotated.width >= rotated.height ? size : null,
          height: rotated.height > rotated.width ? size : null);
  result.exif.clear();
  final jpg = img.encodeJpg(result, quality: 80);
  return jpg.length <= maxFile ? jpg : img.encodeJpg(result, quality: 52);
}

Future<Attachment?> pick(bool lite) async {
  final f = await openFile(acceptedTypeGroups: [
    const XTypeGroup(
        label: 'Photos, MP4 or PDF',
        extensions: ['png', 'jpeg', 'jpg', 'pdf', 'mp4'],
        mimeTypes: ['image/png', 'image/jpeg', 'application/pdf', 'video/mp4'])
  ]);
  if (f == null) return null;
  if (await f.length() > 8 * 1024 * 1024) throw const FormatException();
  final bytes = await f.readAsBytes();
  if (f.name.toLowerCase().endsWith('.mp4')) {
    if (bytes.length > maxUpload ||
        bytes.length < 12 ||
        String.fromCharCodes(bytes.sublist(4, 8)) != 'ftyp') {
      throw const FormatException();
    }
    return (kind: 'video', bytes: bytes, name: 'Video');
  }
  if (f.name.toLowerCase().endsWith('.pdf')) {
    if (bytes.length > maxUpload ||
        String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      throw const FormatException();
    }
    return (kind: 'pdf', bytes: bytes, name: 'PDF · ${f.name}');
  }
  final photo = await compute(photoEncode, (bytes, lite));
  if (photo.length > maxFile) throw const FormatException();
  return (kind: 'photo', bytes: photo, name: 'Photo');
}

class VoiceNote extends StatefulWidget {
  const VoiceNote({super.key});
  @override
  State<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<VoiceNote> {
  final recorder = AudioRecorder();
  Timer? ticker;
  int seconds = 0;
  bool recording = false, working = false;
  String? error;
  @override
  void dispose() {
    ticker?.cancel();
    recorder.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (working) return;
    setState(() => working = true);
    try {
      if (!await recorder.hasPermission()) throw StateError('No permission');
      final path =
          kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/kb_voice.m4a';
      if (!mounted) return;
      await recorder.start(
          const RecordConfig(
              encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
              bitRate: 48000,
              numChannels: 1),
          path: path);
      if (!mounted) return;
      setState(() {
        recording = true;
        working = false;
      });
      ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => seconds++);
        if (seconds >= 15) finish();
      });
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'Microphone unavailable. Check permission and device support.');
      }
    }
  }

  Future<void> finish() async {
    if (working) return;
    ticker?.cancel();
    setState(() => working = true);
    try {
      final path = await recorder.stop();
      final file = XFile(path!);
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > maxFile) {
        throw const FormatException();
      }
      if (mounted) {
        Navigator.pop(context,
            (kind: 'audio', bytes: bytes, name: 'Voice note · ${seconds}s'));
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not save recording. Try a shorter note.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Voice note'),
          content: Text(error ??
              (recording
                  ? 'Recording  ${seconds}s / 15s'
                  : 'Record up to 15 seconds. Review before sending.')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            if (error == null)
              FilledButton(
                  onPressed: working
                      ? null
                      : recording
                          ? finish
                          : start,
                  child: Text(recording ? 'Finish' : 'Record'))
          ]);
}

class MediaButton extends StatelessWidget {
  final Doc doc;
  const MediaButton(this.doc, {super.key});
  @override
  Widget build(BuildContext context) {
    final kind = doc.data()['kind'];
    return OutlinedButton.icon(
        icon: Icon(kind == 'photo'
            ? Icons.image_outlined
            : kind == 'audio'
                ? Icons.play_arrow
                : Icons.download),
        label: Text(kind == 'photo'
            ? 'View photo'
            : kind == 'audio'
                ? 'Listen'
                : kind == 'video'
                    ? 'Watch video'
                    : 'Save PDF'),
        onPressed: () async {
          try {
            final file = await doc.reference.parent.parent!
                .collection('files')
                .doc(doc.id)
                .get(const GetOptions(source: Source.server));
            final buffer = BytesBuilder(copy: false)
              ..add((file.data()!['bytes'] as Blob).bytes);
            final n = doc.data()['parts'] ?? 1;
            for (int i = 1; i < n && i <= 3; i++) {
              final part = await file.reference
                  .collection('parts')
                  .doc('$i')
                  .get(const GetOptions(source: Source.server));
              buffer.add((part.data()!['bytes'] as Blob).bytes);
            }
            final bytes = buffer.takeBytes();
            if (!context.mounted) return;
            if (kind == 'pdf') {
              if (String.fromCharCodes(bytes.take(5)) != '%PDF-') {
                throw const FormatException();
              }
              final f = XFile.fromData(bytes,
                  mimeType: 'application/pdf', name: 'document.pdf');
              if (kIsWeb) {
                await f.saveTo('document.pdf');
              } else {
                await Share.shareXFiles([f]);
              }
            } else {
              await preview(
                  context,
                  (
                    kind: kind as String,
                    bytes: bytes,
                    name: doc.data()['message'] as String
                  ),
                  false);
            }
          } catch (_) {
            if (context.mounted) {
              toast(context, 'Attachment unavailable. Check your connection.');
            }
          }
        });
  }
}

Future<bool> preview(BuildContext context, Attachment f, bool sending) async =>
    await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title:
                    Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (f.kind == 'photo')
                    Flexible(
                        child: InteractiveViewer(
                            maxScale: 5,
                            child: Image.memory(f.bytes,
                                cacheWidth: 960,
                                errorBuilder: (_, __, ___) =>
                                    const Text('Unsupported photo')))),
                  if (f.kind == 'audio') AudioNote(f.bytes),
                  if (f.kind == 'video') Flexible(child: ClipPreview(f.bytes)),
                  Text('${(f.bytes.length / 1024).ceil()} KB')
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(sending ? 'Cancel' : 'Close')),
                  if (sending)
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Send'))
                ])) ??
    false;

class AudioNote extends StatefulWidget {
  final Uint8List bytes;
  const AudioNote(this.bytes, {super.key});
  @override
  State<AudioNote> createState() => _AudioNoteState();
}

class _AudioNoteState extends State<AudioNote> {
  final player = AudioPlayer();
  double speed = 1;
  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: player.onPlayerStateChanged,
      builder: (_, s) => Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: 'Play or pause',
                icon: Icon(s.data == PlayerState.playing
                    ? Icons.pause
                    : Icons.play_arrow),
                onPressed: () async {
                  try {
                    if (player.state == PlayerState.playing) {
                      await player.pause();
                    } else if (player.state == PlayerState.paused) {
                      await player.resume();
                    } else {
                      await player.play(BytesSource(widget.bytes,
                          mimeType: widget.bytes.first == 0x1a
                              ? 'audio/webm'
                              : 'audio/mp4'));
                      await player.setPlaybackRate(speed);
                    }
                  } catch (_) {
                    if (context.mounted) {
                      toast(context, 'Playback unavailable on this device.');
                    }
                  }
                }),
            StreamBuilder(
                stream: player.onPositionChanged,
                builder: (_, s) => Text('${s.data?.inSeconds ?? 0}s')),
            TextButton(
                onPressed: () async {
                  setState(() => speed = speed == 2 ? 1 : speed + .5);
                  if (player.state == PlayerState.playing) {
                    await player.setPlaybackRate(speed);
                  }
                },
                child: Text('$speed×'))
          ]));
}

Future<Uint8List?> profileImage() async {
  final f = await pick(true);
  if (f == null || f.kind != 'photo') return null;
  final square = img.copyResizeCropSquare(img.decodeJpg(f.bytes)!, size: 128);
  final bytes = img.encodeJpg(square, quality: 68);
  if (bytes.length > 16384) throw const FormatException();
  return bytes;
}
