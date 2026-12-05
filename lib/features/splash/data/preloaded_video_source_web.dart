import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

import 'preloaded_video_handle.dart';

/// Web implementation: preloads the full video asset bytes into an in-memory
/// Blob URL so playback never pauses or stutters on partial HTTP chunks.
Future<PreloadedVideoHandle> createPreloadedAssetVideo(String assetPath) async {
  try {
    final byteData = await rootBundle.load(assetPath);
    final bytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final blob = web.Blob(
      <web.BlobPart>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'video/mp4'),
    );
    final objectUrl = web.URL.createObjectURL(blob);
    return PreloadedVideoHandle(
      controller: VideoPlayerController.networkUrl(Uri.parse(objectUrl)),
      onDispose: () => web.URL.revokeObjectURL(objectUrl),
    );
  } catch (_) {
    return PreloadedVideoHandle(
      controller: VideoPlayerController.asset(assetPath),
    );
  }
}
