import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../data/preloaded_video_source.dart';

/// Get Started / Splash screen that preloads the silent H2O intro video
/// behind a "Preparing the app..." screen on pure white, plays the untouched
/// video on a pure white background, slowly shades down on completion, and
/// reveals a large glossy white Get Started button with black text.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    @visibleForTesting this.controllerOverride,
  });

  /// Optional controller override for widget testing without platform channels.
  final VideoPlayerController? controllerOverride;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const String _introVideoAsset = 'assets/videos/h2o_intro.mp4';

  VideoPlayerController? _controller;
  VoidCallback? _onVideoHandleDispose;
  bool _ownsController = false;
  bool _isInitialized = false;
  bool _isVideoReady = false;
  bool _isVideoCompleted = false;
  bool _hasVideoError = false;

  late final AnimationController _completionController;
  late final Animation<double> _shadeOpacity;
  late final Animation<double> _ctaOpacity;
  late final Animation<Offset> _ctaSlide;

  @override
  void initState() {
    super.initState();
    _completionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _shadeOpacity = CurvedAnimation(
      parent: _completionController,
      curve: const Interval(0.0, 0.85, curve: Curves.easeInOutCubic),
    );
    _ctaOpacity = CurvedAnimation(
      parent: _completionController,
      curve: const Interval(0.25, 1.0, curve: Curves.easeOut),
    );
    _ctaSlide = Tween<Offset>(
      begin: const Offset(0, 0.55),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _completionController,
        curve: const Interval(0.25, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    final override = widget.controllerOverride;
    if (override != null) {
      _ownsController = false;
      _controller = override;
      _isVideoReady = override.value.isInitialized;
      override.addListener(_handleVideoStateChanged);
      _syncStateFromController(override.value);
      return;
    }

    try {
      final handle = await createPreloadedAssetVideo(_introVideoAsset);
      if (!mounted) {
        await handle.controller.dispose();
        handle.onDispose?.call();
        return;
      }

      final controller = handle.controller;
      _ownsController = true;
      _onVideoHandleDispose = handle.onDispose;
      _controller = controller;
      controller.addListener(_handleVideoStateChanged);

      await controller.initialize();
      if (!mounted) return;

      await controller.setLooping(false);
      // Play video only (silent) with no audio or mute controls.
      await controller.setVolume(0.0);
      await controller.play();
      if (!mounted) return;

      await _waitForSmoothStart(controller);
      if (!mounted) return;

      setState(() {
        _isInitialized = controller.value.isInitialized;
        _isVideoReady = true;
      });
      _syncStateFromController(controller.value);
    } catch (_) {
      if (!mounted) return;
      _markCompleted(hasError: true);
    }
  }

  /// Waits briefly until decoded frames advance so playback starts smoothly.
  Future<void> _waitForSmoothStart(VideoPlayerController controller) async {
    if (controller.value.position > Duration.zero &&
        !controller.value.isBuffering) {
      return;
    }

    final completer = Completer<void>();
    void checkFrame() {
      if (completer.isCompleted || !mounted) return;
      final value = controller.value;
      if (value.hasError ||
          value.isCompleted ||
          (value.position > Duration.zero && !value.isBuffering)) {
        completer.complete();
      }
    }

    controller.addListener(checkFrame);
    try {
      await completer.future.timeout(
        const Duration(milliseconds: 350),
        onTimeout: () {},
      );
    } finally {
      controller.removeListener(checkFrame);
    }
  }

  void _handleVideoStateChanged() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    _syncStateFromController(controller.value);
  }

  void _syncStateFromController(VideoPlayerValue value) {
    if (value.hasError) {
      _markCompleted(hasError: true);
      return;
    }

    final reachedEnd = value.isInitialized &&
        value.duration > Duration.zero &&
        !value.isPlaying &&
        value.position >= value.duration - const Duration(milliseconds: 50);
    final completed = value.isCompleted || reachedEnd;

    if (completed) {
      _markCompleted(isInitialized: value.isInitialized);
    } else if (value.isInitialized != _isInitialized) {
      setState(() {
        _isInitialized = value.isInitialized;
        if (widget.controllerOverride != null && value.isInitialized) {
          _isVideoReady = true;
        }
      });
    }
  }

  void _markCompleted({bool hasError = false, bool? isInitialized}) {
    final needsStateUpdate = (hasError && !_hasVideoError) ||
        (isInitialized != null && isInitialized != _isInitialized) ||
        !_isVideoReady ||
        !_isVideoCompleted;
    if (!needsStateUpdate) return;

    final shouldAnimate = !_isVideoCompleted;
    setState(() {
      if (hasError) {
        _hasVideoError = true;
      }
      if (isInitialized != null) {
        _isInitialized = isInitialized;
      }
      _isVideoReady = true;
      _isVideoCompleted = true;
    });

    if (shouldAnimate) {
      _completionController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _completionController.dispose();
    final controller = _controller;
    final onHandleDispose = _onVideoHandleDispose;
    if (controller != null) {
      controller.removeListener(_handleVideoStateChanged);
      if (_ownsController) {
        controller.dispose().whenComplete(() {
          onHandleDispose?.call();
        });
      }
    } else {
      onHandleDispose?.call();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Untouched video or fallback on pure white background
          _hasVideoError
              ? SafeArea(child: _buildFallbackBranding())
              : _buildVideoStage(controller),

          // Pure white "Preparing the app..." loader until video plays smoothly
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchOutCurve: Curves.easeOut,
            child: (!_isVideoReady && !_hasVideoError)
                ? const _PreparingAppOverlay(
                    key: ValueKey('preparing_app_overlay'),
                  )
                : const SizedBox.shrink(
                    key: ValueKey('preparing_app_done'),
                  ),
          ),

          // Slowly shade down the video once playback completes
          if (_isVideoCompleted)
            IgnorePointer(
              child: FadeTransition(
                opacity: _shadeOpacity,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xFF060B18).withValues(alpha: 0.34),
                        const Color(0xFF070E1F).withValues(alpha: 0.58),
                        const Color(0xFF050A17).withValues(alpha: 0.86),
                        const Color(0xFF030712).withValues(alpha: 0.94),
                      ],
                      stops: const [0.0, 0.42, 0.74, 1.0],
                    ),
                  ),
                ),
              ),
            ),

          // Large glossy white Get Started button rises from bottom on completion
          if (_isVideoCompleted)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: FadeTransition(
                      opacity: _ctaOpacity,
                      child: SlideTransition(
                        position: _ctaSlide,
                        child: _GlossyGetStartedButton(
                          key: const ValueKey('get_started_button'),
                          onPressed: () {
                            final isSignedIn = AuthService().currentUser != null;
                            if (!isSignedIn) {
                              context.go('/login');
                              return;
                            }
                            final done = ref
                                .read(onboardingProvider)
                                .hasCompleted;
                            context.go(
                              done ? '/ble-scan' : '/onboarding/sex',
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static const ColorFilter _nativeWhiteLevelsFilter = ColorFilter.matrix(<double>[
    1.30, 0, 0, 0, -19.2,
    0, 1.30, 0, 0, -19.2,
    0, 0, 1.30, 0, -19.2,
    0, 0, 0, 1, 0,
  ]);

  Widget _buildVideoStage(VideoPlayerController? controller) {
    if (controller == null) {
      return const ColoredBox(color: Colors.white);
    }

    final videoSize = controller.value.size;
    final aspectRatio =
        (_isInitialized && videoSize.width > 0 && videoSize.height > 0)
            ? videoSize.aspectRatio
            : (9 / 16);

    Widget player = VideoPlayer(controller);
    if (!kIsWeb) {
      // Web applies equivalent brightness/contrast via CSS filter in index.html
      // because HtmlElementView platform views bypass CanvasKit ColorFiltered.
      player = ColorFiltered(
        colorFilter: _nativeWhiteLevelsFilter,
        child: player,
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: player,
        ),
      ),
    );
  }

  Widget _buildFallbackBranding() {
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.liquidGradient,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.cyanAccent.withValues(alpha: 0.35),
                      blurRadius: 32,
                      spreadRadius: 6,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.water_drop_rounded,
                  size: 64,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'H2O',
                style: TextStyle(
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'SMART IoT HYDRATION ECOSYSTEM',
                textAlign: TextAlign.center,
                style: AppTypography.metricCaption.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                  letterSpacing: 2.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreparingAppOverlay extends StatelessWidget {
  const _PreparingAppOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.liquidGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.cyanAccent.withValues(alpha: 0.25),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Icon(
                Icons.water_drop_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Preparing the app...',
              style: AppTypography.titleSmall.copyWith(
                color: AppColors.midnightNavy,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Large iOS 27-style glossy white pill button with black label and icon.
class _GlossyGetStartedButton extends StatefulWidget {
  const _GlossyGetStartedButton({
    super.key,
    required this.onPressed,
  });

  final VoidCallback onPressed;

  @override
  State<_GlossyGetStartedButton> createState() =>
      _GlossyGetStartedButtonState();
}

class _GlossyGetStartedButtonState extends State<_GlossyGetStartedButton> {
  static const Color _inkBlack = Color(0xFF09090B);

  bool _isPressed = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final scale = _isPressed ? 0.965 : (_isHovered ? 1.015 : 1.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedScale(
        scale: scale,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Container(
          width: double.infinity,
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.36),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: Colors.white.withValues(
                  alpha: _isHovered ? 0.36 : 0.22,
                ),
                blurRadius: 22,
                spreadRadius: -2,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: CustomPaint(
              foregroundPainter: const _GlossyWhiteBorderPainter(),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Crisp glossy white pill body
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white,
                          _isPressed
                              ? const Color(0xFFE9EEF5)
                              : const Color(0xFFF3F6FA),
                          Colors.white,
                        ],
                        stops: const [0.0, 0.56, 1.0],
                      ),
                    ),
                  ),

                  // Top domed glossy reflection sheen
                  Positioned(
                    top: 1.5,
                    left: 12,
                    right: 12,
                    height: 29,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(999),
                            bottom: Radius.circular(24),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white,
                              Colors.white.withValues(alpha: 0.55),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Subtle bottom glass rim sheen
                  Positioned(
                    bottom: 2,
                    left: 28,
                    right: 28,
                    height: 10,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.white,
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Interactive tap target & bold black text/icon
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      splashColor: Colors.black.withValues(alpha: 0.08),
                      highlightColor: Colors.black.withValues(alpha: 0.04),
                      onHighlightChanged: (highlighted) {
                        if (_isPressed != highlighted) {
                          setState(() => _isPressed = highlighted);
                        }
                      },
                      onTap: widget.onPressed,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Get Started',
                            style: AppTypography.labelLarge.copyWith(
                              color: _inkBlack,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 22,
                            color: _inkBlack,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlossyWhiteBorderPainter extends CustomPainter {
  const _GlossyWhiteBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 1.5;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(size.height / 2),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white,
          const Color(0xFFE2E8F0),
          Colors.white.withValues(alpha: 0.9),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
