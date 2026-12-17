import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

Future<(VideoPlayerController, Future<void> Function())> openClip(
    Uint8List bytes) async {
  final dir = await getTemporaryDirectory();
  final file =
      File('${dir.path}/kb-${DateTime.now().microsecondsSinceEpoch}.mp4');
  await file.writeAsBytes(bytes);
  return (
    VideoPlayerController.file(file),
    () async {
      if (await file.exists()) await file.delete();
    }
  );
}
