import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/features/auth/data/auth_service.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/onboarding/presentation/onboarding_provider.dart';
import 'package:my_flutter_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.resetSessionCacheForTest();
    HydrationService().resetForTest();
  });

  test('AuthService retains session when inactive <= 30 days and updates activity', () async {
    var now = DateTime(2026, 12, 7, 10, 0);
    final auth = AuthService(clock: () => now);

    await auth.markSessionActive(
      email: 'alex@h2o.app',
      displayName: 'Alex Rivera',
    );
    expect(auth.hasActiveSession, isTrue);

    // 29 days later: still within 30-day inactivity timeout.
    now = now.add(const Duration(days: 29));
    AuthService.resetSessionCacheForTest();
    final status = await auth.restoreAndValidateSession();

    expect(status, SessionRestoreStatus.authenticated);
    expect(auth.hasActiveSession, isTrue);
    expect(auth.savedEmail, 'alex@h2o.app');
    expect(auth.savedDisplayName, 'Alex Rivera');
    expect(AuthService.consumeExpiredNotice(), isFalse);
  });

  test('AuthService expires session and logs out after > 30 days of inactivity', () async {
    var now = DateTime(2026, 12, 7, 10, 0);
    final auth = AuthService(clock: () => now);

    await auth.markSessionActive(
      email: 'alex@h2o.app',
      displayName: 'Alex Rivera',
    );

    // 30 days + 1 minute later: exceeded 1-month inactivity window.
    now = now.add(const Duration(days: 30, minutes: 1));
    AuthService.resetSessionCacheForTest();
    final status = await auth.restoreAndValidateSession();

    expect(status, SessionRestoreStatus.expired);
    expect(auth.hasActiveSession, isFalse);
    expect(auth.savedEmail, isNull);
    expect(AuthService.consumeExpiredNotice(), isTrue);
    expect(AuthService.consumeExpiredNotice(), isFalse);
  });

  test('OnboardingState persists metrics and completion status across restarts', () async {
    const saved = OnboardingState(
      sex: OnboardingSex.male,
      heightCm: 178.0,
      useFeet: false,
      currentWeightKg: 74.0,
      targetWeightKg: 70.0,
      useLbs: false,
      hasCompleted: true,
      ownerEmail: 'alex@h2o.app',
    );
    await saved.saveToPrefs();

    final loaded = await OnboardingState.loadFromPrefs();
    expect(loaded.sex, OnboardingSex.male);
    expect(loaded.heightCm, 178.0);
    expect(loaded.currentWeightKg, 74.0);
    expect(loaded.hasCompleted, isTrue);
    expect(loaded.ownerEmail, 'alex@h2o.app');
  });

  testWidgets(
    'H2OApp opens directly to Dashboard when initialRoute is /dashboard',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const H2OApp(
          initialRoute: '/dashboard',
          initialOnboarding: OnboardingState(
            currentWeightKg: 70.0,
            hasCompleted: true,
            ownerEmail: 'alex@h2o.app',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.bySemanticsLabel(RegExp(r'\d+ ml today')), findsOneWidget);
      expect(find.text('Welcome to H2O!'), findsNothing);
    },
  );
}
