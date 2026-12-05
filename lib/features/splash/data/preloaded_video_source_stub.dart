import 'package:video_player/video_player.dart';

import 'preloaded_video_handle.dart';

/// Native fallback: creates an asset-backed [VideoPlayerController].
Future<PreloadedVideoHandle> createPreloadedAssetVideo(String assetPath) async {
  return PreloadedVideoHandle(
    controller: VideoPlayerController.asset(assetPath),
  );
}
