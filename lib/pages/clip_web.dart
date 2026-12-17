import 'dart:html' as html;
import 'dart:typed_data';
import 'package:video_player/video_player.dart';

Future<(VideoPlayerController, Future<void> Function())> openClip(
    Uint8List bytes) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], 'video/mp4'));
  return (
    VideoPlayerController.networkUrl(Uri.parse(url)),
    () async {
      html.Url.revokeObjectUrl(url);
    }
  );
}
