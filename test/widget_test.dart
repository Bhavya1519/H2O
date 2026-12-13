import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_flutter_app/features/auth/data/auth_service.dart';
import 'package:my_flutter_app/features/auth/presentation/login_screen.dart';
import 'package:my_flutter_app/features/ble/presentation/ble_scan_screen.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/onboarding/presentation/current_weight_screen.dart';
import 'package:my_flutter_app/features/onboarding/presentation/height_screen.dart';
import 'package:my_flutter_app/features/onboarding/presentation/sex_screen.dart';
import 'package:my_flutter_app/features/onboarding/presentation/target_weight_screen.dart';
import 'package:my_flutter_app/features/splash/presentation/splash_screen.dart';
import 'package:my_flutter_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

class _FakeVideoPlayerController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  _FakeVideoPlayerController(super.value);

  @override
  int get playerId => VideoPlayerController.kUninitializedPlayerId;

  @override
  Future<void> setVolume(double volume) async {
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> dispose() async {
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserCredential implements UserCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeAuthService extends AuthService {
  String? lastSignedInEmail;
  String? lastRegisteredName;
  String? lastRegisteredEmail;
  String? lastResetEmail;
  Object? errorToThrow;

  @override
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastSignedInEmail = email;
    return _FakeUserCredential();
  }

  @override
  Future<UserCredential> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastRegisteredName = fullName;
    lastRegisteredEmail = email;
    return _FakeUserCredential();
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastResetEmail = email;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.resetSessionCacheForTest();
  });

  testWidgets(
    'SplashScreen plays silent video on white without audio UI, then shows white Get Started button with black text',
    (WidgetTester tester) async {
      final controller = _FakeVideoPlayerController(
        const VideoPlayerValue(
          duration: Duration(seconds: 10),
          size: Size(720, 1280),
          isInitialized: false,
          isPlaying: false,
        ),
      );
      addTearDown(controller.dispose);

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => SplashScreen(controllerOverride: controller),
          ),
          GoRoute(
            path: '/login',
            builder: (_, __) => const Scaffold(
              body: Center(child: Text('Welcome to H2O!')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.pump();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Colors.white,
      );
      expect(find.text('Preparing the app...'), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_rounded), findsNothing);
      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
      expect(find.text('H2O'), findsOneWidget);
      expect(find.byIcon(Icons.water_drop_rounded), findsNothing);
      expect(find.text('Get Started'), findsNothing);

      controller.value = controller.value.copyWith(
        isInitialized: true,
        isPlaying: true,
      );
      await tester.pumpAndSettle();

      expect(find.text('Preparing the app...'), findsNothing);
      expect(find.text('H2O'), findsNothing);
      expect(find.byIcon(Icons.water_drop_rounded), findsNothing);
      expect(find.text('Get Started'), findsNothing);

      controller.value = controller.value.copyWith(
        position: const Duration(seconds: 10),
        isPlaying: false,
        isCompleted: true,
      );
      await tester.pumpAndSettle();

      expect(find.text('H2O'), findsNothing);
      expect(find.byIcon(Icons.water_drop_rounded), findsNothing);
      final buttonFinder = find.text('Get Started');
      expect(buttonFinder, findsOneWidget);
      final labelWidget = tester.widget<Text>(buttonFinder);
      expect(labelWidget.style?.color, Colors.white);

      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(find.text('Welcome to H2O!'), findsOneWidget);
    },
  );

  testWidgets('H2OApp fallback renders Get Started and navigates to login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const H2OApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    expect(find.text('H2O'), findsOneWidget);
    expect(find.text('SMART IoT HYDRATION ECOSYSTEM'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));

    expect(find.text('Welcome to H2O'), findsOneWidget);
    expect(find.text('Keep your hydration data safe'), findsOneWidget);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets(
    'LoginScreen validates inputs, surfaces Firebase errors, and navigates to onboarding sex',
    (WidgetTester tester) async {
      final fakeAuth = _FakeAuthService();
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, __) => LoginScreen(authService: fakeAuth),
          ),
          GoRoute(
            path: '/onboarding/sex',
            builder: (_, __) => const SexSelectionScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Empty email triggers client-side validation.
      await tester.ensureVisible(find.text('LOGIN'));
      await tester.tap(find.text('LOGIN'));
      await tester.pump();
      expect(find.text('Please enter a valid email address.'), findsOneWidget);

      // Fill credentials and simulate Firebase invalid-credential error.
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'alex@h2o.app');
      await tester.enterText(textFields.at(1), 'secret123');
      fakeAuth.errorToThrow = FirebaseAuthException(code: 'invalid-credential');

      await tester.ensureVisible(find.text('LOGIN'));
      await tester.tap(find.text('LOGIN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Incorrect email or password.'), findsOneWidget);

      // Clear error and verify successful Firebase sign-in navigates to onboarding sex.
      fakeAuth.errorToThrow = null;
      await tester.tap(find.text('LOGIN'));
      await tester.pumpAndSettle();

      expect(fakeAuth.lastSignedInEmail, 'alex@h2o.app');
      expect(find.text('Your Sex'), findsOneWidget);
    },
  );

  testWidgets('LoginScreen supports Register flow with AuthService and routes to onboarding sex', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService();
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, __) => LoginScreen(authService: fakeAuth),
        ),
        GoRoute(
          path: '/onboarding/sex',
          builder: (_, __) => const SexSelectionScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Create Account'), findsOneWidget);
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Alex Rivera');
    await tester.enterText(textFields.at(1), 'alex@h2o.app');
    await tester.enterText(textFields.at(2), 'secret123');

    await tester.ensureVisible(find.text('REGISTER'));
    await tester.tap(find.text('REGISTER'));
    await tester.pumpAndSettle();

    expect(fakeAuth.lastRegisteredName, 'Alex Rivera');
    expect(fakeAuth.lastRegisteredEmail, 'alex@h2o.app');
    expect(find.text('Your Sex'), findsOneWidget);
  });

  testWidgets(
    '4-screen white/blue onboarding flow adapts height figure by Sex and updates daily hydration goal',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: '/onboarding/sex',
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, __) => const Scaffold(
              body: Center(child: Text('Welcome to H2O!')),
            ),
          ),
          GoRoute(
            path: '/onboarding/sex',
            builder: (_, __) => const SexSelectionScreen(),
          ),
          GoRoute(
            path: '/onboarding/height',
            builder: (_, __) => const HeightSelectionScreen(),
          ),
          GoRoute(
            path: '/onboarding/weight',
            builder: (_, __) => const CurrentWeightScreen(),
          ),
          GoRoute(
            path: '/onboarding/target-weight',
            builder: (_, __) => const TargetWeightScreen(),
          ),
          GoRoute(
            path: '/ble-scan',
            builder: (_, __) => const Scaffold(
              body: Center(child: Text('BLE Scan')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.pumpAndSettle();

      // Step 1: Your Sex (white background theme)
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xFFFFFFFF),
      );
      expect(find.text('Your Sex'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('Other'), findsOneWidget);

      // Select Male -> verifies roller-only Height screen (no figure)
      await tester.tap(find.text('Male'));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Your Height'), findsOneWidget);
      expect(find.byKey(const ValueKey('height_figure_male')), findsNothing);

      // Go back, select Other -> verifies neutral/no figure in Height screen
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Other'));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('height_figure_other')), findsNothing);

      // Go back, select Female -> verifies height unit toggle
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Female'));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('height_figure_female')), findsNothing);
      expect(find.text('5 ft 2 in'), findsOneWidget);
      await tester.tap(find.text('cm'));
      await tester.pumpAndSettle();
      expect(find.text('158 cm'), findsOneWidget);
      await tester.tap(find.text('ft'));
      await tester.pumpAndSettle();
      expect(find.text('5 ft 2 in'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      // Step 3: Your current weight
      expect(find.text('Your current weight'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      await tester.tap(find.text('lbs'));
      await tester.pumpAndSettle();
      expect(find.text('132'), findsOneWidget);
      await tester.tap(find.text('kg'));
      await tester.pumpAndSettle();
      expect(find.text('60'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      // Step 4: Your Target weight -> applies daily hydration goal and opens BLE scan
      expect(find.text('Your Target weight'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('BLE Scan'), findsOneWidget);
      expect(HydrationService().targetGoalMl, 2100);
    },
  );

  testWidgets(
    'BleScanScreen shows honest BLE status without fake connection and allows Continue without BLE',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      HydrationService().resetForTest();

      final router = GoRouter(
        initialLocation: '/ble-scan',
        routes: [
          GoRoute(
            path: '/onboarding/target-weight',
            builder: (_, __) => const Scaffold(
              body: Center(child: Text('Your Target weight')),
            ),
          ),
          GoRoute(
            path: '/ble-scan',
            builder: (_, __) => const BleScanScreen(),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (_, __) => const Scaffold(
              body: Center(child: Text('Dashboard')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Pairing Device'), findsOneWidget);
      expect(find.text('H2O Pearl Gold 750ml'), findsOneWidget);
      expect(find.text('Continue without BLE'), findsOneWidget);

      // Swipe horizontally to Sky Alpine edition visual preview
      await tester.fling(find.byType(PageView), const Offset(-320, 0), 800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('H2O Sky Alpine 750ml'), findsOneWidget);

      // Continue without BLE routes to dashboard without faking a BLE connection
      await tester.tap(find.text('Continue without BLE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Dashboard'), findsOneWidget);
      expect(HydrationService().isConnected, isFalse);
      expect(HydrationService().connectedDeviceName, isNull);
      expect(
        HydrationService().homeBottleAsset,
        'assets/images/home_bottle_sky_alpine.png',
      );
    },
  );
}
