import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../dashboard/data/hydration_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../data/auth_service.dart';

/// Clean light-mode Login & Registration screen featuring an animated layered
/// sky-blue floating wave header, pill-shaped inputs, and Firebase Auth.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    @visibleForTesting this.authService,
  });

  /// Optional auth service override for widget tests.
  final AuthService? authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  static const Color _skyTop = Color(0xFFC3E9FD);
  static const Color _skyBottom = Color(0xFFB2E4FC);
  static const Color _waveBack = Color(0xFF8CD8FA);
  static const Color _waveFront = Color(0xFF56C3F5);
  static const Color _buttonBlueStart = Color(0xFF2E78FA);
  static const Color _buttonBlueEnd = Color(0xFF1D5CE6);
  static const Color _primaryBlue = _buttonBlueEnd;
  static const Color _linkBlue = Color(0xFF1D5CE6);
  static const Color _fieldFill = Color(0xFFF4F5F7);
  static const Color _textDark = Color(0xFF111827);
  static const Color _textMuted = Color(0xFF8B929E);

  late final AuthService _authService;
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late final AnimationController _waveController;

  bool _obscurePassword = true;
  bool _isRegisterMode = false;
  bool _isSubmitting = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    if (AuthService.consumeExpiredNotice()) {
      _validationError =
          'Your session expired after 30 days of inactivity. Please sign in again.';
    }
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onPrimarySubmit() async {
    if (_isSubmitting) return;

    final fullName = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_isRegisterMode && fullName.isEmpty) {
      setState(() => _validationError = 'Please enter your full name.');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _validationError = 'Please enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(() {
        _validationError = 'Password must be at least 6 characters.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _validationError = null;
    });

    try {
      if (_isRegisterMode) {
        await _authService.registerWithEmail(
          fullName: fullName,
          email: email,
          password: password,
        );
      } else {
        await _authService.signInWithEmail(
          email: email,
          password: password,
        );
      }

      if (!mounted) return;
      bool skipOnboarding = false;
      int? onboardingGoal;
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        final ob = container.read(onboardingProvider);
        skipOnboarding =
            !_isRegisterMode &&
            ob.hasCompleted &&
            ob.ownerEmail != null &&
            ob.ownerEmail == email.toLowerCase();
        if (skipOnboarding) {
          onboardingGoal = ob.recommendedDailyGoalMl;
        }
        container.read(onboardingProvider.notifier).setOwnerEmail(email);
      } catch (_) {}
      await HydrationService().loadForUser(
        email,
        fallbackGoalMl: onboardingGoal,
      );
      if (!mounted) return;
      context.go(skipOnboarding ? '/dashboard' : '/onboarding/sex');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _validationError = AuthService.friendlyErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _toggleAuthMode() {
    if (_isSubmitting) return;
    setState(() {
      _isRegisterMode = !_isRegisterMode;
      _validationError = null;
    });
  }

  void _openForgotPasswordSheet() {
    final resetController = TextEditingController(
      text: _emailController.text.trim(),
    );
    bool isSending = false;
    bool isSent = false;
    String? sheetError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setSheetState) {
            final bottomInset = MediaQuery.of(modalContext).viewInsets.bottom;
            final sentTarget = resetController.text.trim();
            return Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottomInset),
              child: isSent
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: _primaryBlue.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.mark_email_read_rounded,
                              color: _primaryBlue,
                              size: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Check your email',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: _textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'We sent a password reset link to $sentTarget. '
                          'If it does not open from your mail preview, copy the link into your browser or check Spam.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                            color: _textMuted,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _BlueGradientButton(
                          label: 'DONE',
                          onPressed: () => Navigator.of(modalContext).pop(),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Reset password',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: _textDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Enter your email to receive a reset link',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _textMuted,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _PillInputField(
                          label: 'Email',
                          hintText: 'name@domain.com',
                          controller: resetController,
                          keyboardType: TextInputType.emailAddress,
                        ),
                        if (sheetError != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            sheetError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        _BlueGradientButton(
                          label: 'SEND RESET LINK',
                          isLoading: isSending,
                          onPressed: () async {
                            final target = resetController.text.trim();
                            if (target.isEmpty || !target.contains('@')) {
                              setSheetState(() {
                                sheetError =
                                    'Please enter a valid email address.';
                              });
                              return;
                            }
                            setSheetState(() {
                              isSending = true;
                              sheetError = null;
                            });
                            try {
                              await _authService.sendPasswordResetEmail(
                                email: target,
                              );
                              if (!modalContext.mounted) return;
                              setSheetState(() {
                                isSending = false;
                                isSent = true;
                              });
                            } catch (error) {
                              if (!modalContext.mounted) return;
                              setSheetState(() {
                                isSending = false;
                                sheetError =
                                    AuthService.friendlyErrorMessage(error);
                              });
                            }
                          },
                        ),
                      ],
                    ),
            );
          },
        );
      },
    ).whenComplete(resetController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewportHeight = constraints.maxHeight;
          final waveHeaderHeight = (viewportHeight * 0.41).clamp(190.0, 335.0);

          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: viewportHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    children: [
                      // Top layered sky-blue floating wave banner with arched white cutout
                      SizedBox(
                        width: double.infinity,
                        height: waveHeaderHeight,
                        child: AnimatedBuilder(
                          animation: _waveController,
                          builder: (context, _) {
                            return CustomPaint(
                              painter: _WaterWaveHeaderPainter(
                                progress: _waveController.value,
                                skyTop: _skyTop,
                                skyBottom: _skyBottom,
                                waveBack: _waveBack,
                                waveFront: _waveFront,
                              ),
                            );
                          },
                        ),
                      ),

                      // Main centered white form content
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 6),
                                Text(
                                  _isRegisterMode
                                      ? 'Create Account!'
                                      : 'Welcome to H2O!',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.4,
                                    color: _textDark,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _isRegisterMode
                                      ? 'Start tracking your daily hydration'
                                      : 'Keep your hydration data safe',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                  ),
                                ),
                                const SizedBox(height: 28),

                                if (_isRegisterMode) ...[
                                  _PillInputField(
                                    label: 'Full Name',
                                    hintText: 'Alex Rivera',
                                    controller: _nameController,
                                    enabled: !_isSubmitting,
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                // Email Pill Input
                                _PillInputField(
                                  label: 'Email',
                                  hintText: 'name@domain.com',
                                  controller: _emailController,
                                  enabled: !_isSubmitting,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 16),

                                // Password Pill Input
                                _PillInputField(
                                  label: 'Password',
                                  hintText: '••••••••',
                                  controller: _passwordController,
                                  enabled: !_isSubmitting,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _onPrimarySubmit(),
                                  trailing: IconButton(
                                    onPressed: _isSubmitting
                                        ? null
                                        : () {
                                            setState(() {
                                              _obscurePassword =
                                                  !_obscurePassword;
                                            });
                                          },
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      color: const Color(0xFF6B7280),
                                      size: 22,
                                    ),
                                  ),
                                ),

                                if (_validationError != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _validationError!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFE11D48),
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 24),

                                // Primary Pill Button (LOGIN / REGISTER)
                                _BlueGradientButton(
                                  label: _isRegisterMode ? 'REGISTER' : 'LOGIN',
                                  height: 58,
                                  fontSize: 16,
                                  letterSpacing: 0.9,
                                  isLoading: _isSubmitting,
                                  onPressed: _onPrimarySubmit,
                                ),

                                if (!_isRegisterMode) ...[
                                  const SizedBox(height: 14),
                                  Center(
                                    child: TextButton(
                                      onPressed: _isSubmitting
                                          ? null
                                          : _openForgotPasswordSheet,
                                      style: TextButton.styleFrom(
                                        foregroundColor: _linkBlue,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                      ),
                                      child: const Text(
                                        'Forgot password?',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Bottom Account Switch Link
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 18, 28, 24),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _isRegisterMode
                                ? 'Already have an account? '
                                : "Don't have an account? ",
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF374151),
                            ),
                          ),
                          GestureDetector(
                            onTap: _toggleAuthMode,
                            child: Text(
                              _isRegisterMode ? 'Login!' : 'Register!',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: _linkBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Soft grey pill-shaped input container with internal top caption label.
class _PillInputField extends StatefulWidget {
  const _PillInputField({
    required this.label,
    required this.controller,
    this.hintText,
    this.enabled = true,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.trailing,
  });

  final String label;
  final String? hintText;
  final TextEditingController controller;
  final bool enabled;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;

  @override
  State<_PillInputField> createState() => _PillInputFieldState();
}

class _PillInputFieldState extends State<_PillInputField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? () => _focusNode.requestFocus() : null,
      child: Container(
        height: 68,
        padding: const EdgeInsets.only(left: 26, right: 14),
        decoration: BoxDecoration(
          color: _LoginScreenState._fieldFill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6B7280),
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  TextField(
                    focusNode: _focusNode,
                    controller: widget.controller,
                    enabled: widget.enabled,
                    obscureText: widget.obscureText,
                    obscuringCharacter: '•',
                    keyboardType: widget.keyboardType,
                    textInputAction: widget.textInputAction,
                    onSubmitted: widget.onSubmitted,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: _LoginScreenState._textDark,
                      height: 1.2,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      filled: false,
                      hintText: widget.hintText,
                      hintStyle: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFA3AAB6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
      ),
    );
  }
}

/// Pill CTA button matching the electric blue gradient used on `ble-scan`.
class _BlueGradientButton extends StatelessWidget {
  const _BlueGradientButton({
    required this.label,
    required this.onPressed,
    this.height = 54,
    this.fontSize = 15,
    this.letterSpacing = 0.8,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final double letterSpacing;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final disabled = isLoading || onPressed == null;
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: disabled
              ? [
                  _LoginScreenState._buttonBlueStart.withValues(alpha: 0.72),
                  _LoginScreenState._buttonBlueEnd.withValues(alpha: 0.72),
                ]
              : const [
                  _LoginScreenState._buttonBlueStart,
                  _LoginScreenState._buttonBlueEnd,
                ],
        ),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x471D5CE6),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: const StadiumBorder(),
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: letterSpacing,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }
}

/// Paints the soft light-blue sky gradient, two floating animated wave ribbons,
/// and the convex white sheet arch at the bottom.
class _WaterWaveHeaderPainter extends CustomPainter {
  const _WaterWaveHeaderPainter({
    required this.progress,
    required this.skyTop,
    required this.skyBottom,
    required this.waveBack,
    required this.waveFront,
  });

  final double progress;
  final Color skyTop;
  final Color skyBottom;
  final Color waveBack;
  final Color waveFront;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final phase = progress * 2 * math.pi;

    // 1. Soft sky gradient background
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [skyTop, skyBottom],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    // 2. Upper softer floating wave band arching smoothly across the horizon
    _drawWaveBand(
      canvas: canvas,
      width: w,
      height: h,
      baseY: h * 0.77,
      archLift: h * 0.14,
      amplitude: 9.0,
      cycles: 1.2,
      phaseShift: phase,
      color: waveBack.withValues(alpha: 0.65),
    );

    // 3. Deeper vibrant cyan floating wave band underneath
    _drawWaveBand(
      canvas: canvas,
      width: w,
      height: h,
      baseY: h * 0.85,
      archLift: h * 0.12,
      amplitude: 8.0,
      cycles: 1.05,
      phaseShift: -phase + 1.0,
      color: waveFront,
    );

    // 4. Crisp white arch rising from the bottom to form the white sheet edge
    final whiteArchPath = Path()
      ..moveTo(0, h)
      ..quadraticBezierTo(w * 0.50, h * 0.77, w, h)
      ..close();
    canvas.drawPath(whiteArchPath, Paint()..color = Colors.white);
  }

  void _drawWaveBand({
    required Canvas canvas,
    required double width,
    required double height,
    required double baseY,
    required double archLift,
    required double amplitude,
    required double cycles,
    required double phaseShift,
    required Color color,
  }) {
    final path = Path()..moveTo(0, height);
    const steps = 48;
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * width;
      final arch = math.sin(t * math.pi) * archLift;
      final ripple = math.sin(t * cycles * 2 * math.pi + phaseShift) * amplitude;
      path.lineTo(x, baseY - arch + ripple);
    }
    path
      ..lineTo(width, height)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WaterWaveHeaderPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.skyTop != skyTop ||
        oldDelegate.skyBottom != skyBottom ||
        oldDelegate.waveBack != waveBack ||
        oldDelegate.waveFront != waveFront;
  }
}
