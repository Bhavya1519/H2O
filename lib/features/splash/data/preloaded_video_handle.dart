import 'dart:ui';

import 'package:video_player/video_player.dart';

/// Holds a prepared [VideoPlayerController] along with optional cleanup logic
/// (such as revoking an in-memory browser Blob URL on web).
class PreloadedVideoHandle {
  const PreloadedVideoHandle({
    required this.controller,
    this.onDispose,
  });

  final VideoPlayerController controller;
  final VoidCallback? onDispose;
}
