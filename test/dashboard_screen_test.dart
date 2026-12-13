import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/core/theme/app_theme.dart';
import 'package:my_flutter_app/features/auth/data/auth_service.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:my_flutter_app/features/dashboard/presentation/widgets/ios27_liquid_nav_bar.dart';
import 'package:my_flutter_app/features/dashboard/presentation/widgets/wavy_hydration_blob.dart';
import 'package:my_flutter_app/features/water_tracker/presentation/water_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.resetSessionCacheForTest();
    HydrationService().resetForTest();
  });

  testWidgets(
      'DashboardScreen matches Apple Health iOS 27 UI with honest BLE-not-connected state, registration email in Profile, and no UV-C',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await AuthService().markSessionActive(
      email: 'viswas@h2o.app',
      displayName: 'Viswas C Patil',
    );
    await HydrationService().initialize(userEmail: 'viswas@h2o.app');
    HydrationService().setTargetGoal(2500);
    HydrationService().logIntake(1350);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          waterBottleProvider.overrideWith(
            () => _FakeWaterBottleNotifier(
              const WaterBottleState(
                connectionStatus: BottleConnectionStatus.disconnected,
                todayTotalConsumedMl: 1350,
                dailyTargetMl: 2500,
                totalCapacityMl: 750,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DashboardScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 1. Wavy blob hero gauge + In Bottle + Battery + Bluetooth cards
    expect(find.byType(WavyHydrationBlob), findsOneWidget);
    expect(find.text('1350'), findsOneWidget);
    expect(find.text('ml today'), findsOneWidget);
    expect(find.text('In Bottle'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);
    expect(find.text(' /750 ml'), findsOneWidget);
    expect(find.text('Bottle Battery'), findsOneWidget);
    expect(find.text('--%'), findsOneWidget);
    expect(find.text('Bluetooth'), findsOneWidget);
    expect(find.text('Not Connected'), findsOneWidget);
    expect(find.text('BLE not connected'), findsNWidgets(2));
    expect(find.textContaining('UV-C'), findsNothing);

    // 2. Quick-log sheet adds 250 ml dynamically
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Quick Log Intake'), findsOneWidget);

    await tester.tap(find.text('+250'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('1600'), findsOneWidget);

    // 3. 3-tab Pill Navigation Bar switches to Sharing & Profile
    expect(find.byType(Ios27LiquidNavBar), findsOneWidget);
    await tester.tap(find.text('Sharing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Share Bottle'), findsOneWidget);
    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('1600 ml'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Viswas C Patil'), findsOneWidget);
    expect(find.text('viswas@h2o.app'), findsOneWidget);
    expect(find.text('Plan My Water Intake'), findsOneWidget);
    expect(find.text('Recalibrate Empty Sensor'), findsOneWidget);
    expect(find.text('Firmware Updates'), findsOneWidget);
    expect(find.textContaining('UV-C'), findsNothing);
  });

  testWidgets(
      'DashboardScreen displays live BLE bottle volume, battery, and Connected status',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          waterBottleProvider.overrideWith(
            () => _FakeWaterBottleNotifier(
              WaterBottleState(
                connectionStatus: BottleConnectionStatus.connected,
                currentVolumeMl: 480,
                totalCapacityMl: 750,
                batteryPercent: 84,
                hasBatteryReading: true,
                firmwareVersion: 'v2.5.0',
                lastSipAmount: 30,
                todayTotalConsumedMl: 1350,
                dailyTargetMl: 2500,
                isLiveBle: true,
                hasLiveReading: true,
                connectedDeviceName: 'H2O-Bottle',
                lastReadingTimestamp: DateTime.now(),
                packetCount: 4,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DashboardScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('480'), findsOneWidget);
    expect(find.text(' /750 ml'), findsOneWidget);
    expect(find.text('84%'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Live bottle sync'), findsOneWidget);
  });
}

class _FakeWaterBottleNotifier extends WaterBottleNotifier {
  final WaterBottleState _initialState;

  _FakeWaterBottleNotifier(this._initialState);

  @override
  WaterBottleState build() => _initialState;
}
