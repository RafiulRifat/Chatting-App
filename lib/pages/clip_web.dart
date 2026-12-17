// Only loaded by the browser branch of the conditional import.
// ignore: avoid_web_libraries_in_flutter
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
