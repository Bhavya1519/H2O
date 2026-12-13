import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/mobile_preview_frame.dart';
import 'features/auth/data/auth_service.dart';
import 'features/dashboard/data/hydration_service.dart';
import 'features/onboarding/presentation/onboarding_provider.dart';
import 'features/water_tracker/presentation/water_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization skipped or failed: $e');
  }

  final sessionStatus = await AuthService().restoreAndValidateSession(
    waitForFirebaseRestore: true,
  );
  final restoredOnboarding = await OnboardingState.loadFromPrefs();
  await HydrationService().initialize(
    userEmail: AuthService().savedEmail ?? restoredOnboarding.ownerEmail,
    fallbackGoalMl: restoredOnboarding.hasCompleted
        ? restoredOnboarding.recommendedDailyGoalMl
        : null,
  );

  final initialRoute = switch (sessionStatus) {
    SessionRestoreStatus.authenticated => restoredOnboarding.hasCompleted
        ? AppRoute.dashboard.path
        : AppRoute.onboardingSex.path,
    SessionRestoreStatus.expired => AppRoute.login.path,
    SessionRestoreStatus.signedOut => AppRoute.splash.path,
  };

  final rootWidget = H2OApp(
    initialRoute: initialRoute,
    initialOnboarding: restoredOnboarding,
  );

  runApp(
    (kIsWeb && !kReleaseMode)
        ? MobilePreviewFrame(child: rootWidget)
        : rootWidget,
  );
}

class H2OApp extends StatelessWidget {
  const H2OApp({
    super.key,
    this.initialRoute,
    this.initialOnboarding,
  });

  final String? initialRoute;
  final OnboardingState? initialOnboarding;

  @override
  Widget build(BuildContext context) {
    final onboarding = initialOnboarding;
    return ProviderScope(
      overrides: [
        if (onboarding != null)
          onboardingProvider.overrideWith(() => OnboardingNotifier(onboarding)),
      ],
      child: _H2ORouterApp(
        initialRoute: initialRoute,
        initialGoalMl:
            (onboarding != null && onboarding.hasCompleted)
                ? onboarding.recommendedDailyGoalMl
                : null,
      ),
    );
  }
}

class _H2ORouterApp extends ConsumerStatefulWidget {
  const _H2ORouterApp({
    this.initialRoute,
    this.initialGoalMl,
  });

  final String? initialRoute;
  final int? initialGoalMl;

  @override
  ConsumerState<_H2ORouterApp> createState() => _H2ORouterAppState();
}

class _H2ORouterAppState extends ConsumerState<_H2ORouterApp>
    with WidgetsBindingObserver {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _router = widget.initialRoute != null
        ? createAppRouter(initialLocation: widget.initialRoute!)
        : appRouter;

    final goal = widget.initialGoalMl;
    if (goal != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final hydration = HydrationService();
        final resolvedGoal =
            hydration.isInitialized ? hydration.targetGoalMl : goal;
        if (!hydration.isInitialized) {
          hydration.setTargetGoal(goal);
        }
        ref.read(waterBottleProvider.notifier).setDailyTarget(resolvedGoal);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.initialRoute != null) {
      _router.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = AuthService();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      auth.recordActivity();
    } else if (state == AppLifecycleState.resumed) {
      auth.restoreAndValidateSession().then((status) {
        if (!mounted) return;
        if (status == SessionRestoreStatus.expired) {
          _router.go(AppRoute.login.path);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'H2O',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routerConfig: _router,
    );
  }
}
