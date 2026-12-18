import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/core/theme/app_theme.dart';
import 'package:my_flutter_app/features/auth/data/auth_service.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:my_flutter_app/features/dashboard/presentation/widgets/ios27_liquid_nav_bar.dart';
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

    // 1. Centered intake readout + In Bottle + Battery + Bluetooth cards
    expect(find.bySemanticsLabel('1350 ml today'), findsOneWidget);
    expect(find.text('1350'), findsOneWidget);
    expect(find.text('ml today'), findsOneWidget);
    expect(find.text('In Bottle'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);
    expect(find.text(' /750 ml'), findsOneWidget);
    expect(find.text('Bottle Battery'), findsOneWidget);
    expect(find.text('--%'), findsOneWidget);
    expect(find.text('Bluetooth'), findsOneWidget);
    expect(find.text('Standby'), findsNWidgets(2));
    expect(find.text('Pair bottle for live fill'), findsOneWidget);
    expect(find.text('Ready to pair'), findsOneWidget);
    expect(find.text('Tap to pair'), findsOneWidget);
    expect(find.text('Not Connected'), findsNothing);
    expect(find.text('BLE not connected'), findsNothing);
    expect(find.textContaining('UV-C'), findsNothing);

    // 2. Top-right info icon opens About Bottle Hydration Tracking sheet (and In Bottle does NOT open Quick Log Intake)
    await tester.tap(find.text('In Bottle'));
    await tester.pump();
    expect(find.text('Quick Log Intake'), findsNothing);

    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('About Bottle Hydration Tracking'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('About Bottle Hydration Tracking'), findsNothing);

    // 2b. Insights month selector navigates to previous month and back
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump();
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1);
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final prevLabel = '${months[prevMonth.month - 1]} ${prevMonth.year}';
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pump();
    expect(find.text(prevLabel), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();

    // 3. 3-tab Pill Navigation Bar switches to Sharing & Profile with haptic feedback
    final hapticCalls = <dynamic>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    expect(find.byType(Ios27LiquidNavBar), findsOneWidget);
    await tester.tap(find.text('Sharing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Share Bottle'), findsOneWidget);
    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('1350 ml'), findsOneWidget);
    expect(hapticCalls, ['HapticFeedbackType.lightImpact']);

    // Tapping the already-active tab should not fire another vibration
    await tester.tap(find.text('Sharing').last);
    await tester.pump();
    expect(hapticCalls.length, 1);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(hapticCalls.length, 2);
    expect(find.text('Viswas C Patil'), findsOneWidget);
    expect(find.text('viswas@h2o.app'), findsOneWidget);
    expect(find.text('Plan My Water Intake'), findsOneWidget);
    expect(find.text('Recalibrate Empty Sensor'), findsOneWidget);
    expect(find.text('Firmware Updates'), findsOneWidget);
    expect(find.textContaining('UV-C'), findsNothing);

    // 4. Inline Body Metrics steppers toggle via Edit / Done
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    await tester.tap(find.text('Edit'));
    await tester.pump();
    expect(find.text('Done'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.remove_rounded), findsNWidgets(3));
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.byIcon(Icons.add_rounded), findsNothing);

    // 5. Plan My Water Intake opens as an in-shell sub-page with nav bar visible
    await tester.tap(find.text('Plan My Water Intake'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tailored from your activity & body metrics'), findsOneWidget);
    expect(find.byType(Ios27LiquidNavBar), findsOneWidget);
    await tester.tap(find.text('Profile').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('BODY METRICS'), findsOneWidget);

    // 6. Log Out opens confirmation sheet
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();
    await tester.tap(find.text('Log Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Log Out of Viswas C Patil?'), findsOneWidget);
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

  testWidgets(
      'DashboardScreen shows Charging indicator when bottle battery is charging',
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
              const WaterBottleState(
                connectionStatus: BottleConnectionStatus.connected,
                currentVolumeMl: 500,
                totalCapacityMl: 750,
                batteryPercent: 78,
                hasBatteryReading: true,
                isBatteryCharging: true,
                isLiveBle: true,
                hasLiveReading: true,
                connectedDeviceName: 'H2O-Bottle',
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

    expect(find.text('Charging'), findsOneWidget);
    expect(find.text('78%'), findsOneWidget);
  });

  testWidgets(
      'DashboardScreen shows calm Standby state and previous synced values after BLE disconnects',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await HydrationService().initialize(userEmail: 'viswas@h2o.app');
    HydrationService().updateTelemetry(
      isConnected: true,
      currentWaterMl: 420,
      battery: 67,
      deviceName: 'H2O-Bottle',
    );
    HydrationService().clearLiveBleTelemetry();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          waterBottleProvider.overrideWith(
            () => _FakeWaterBottleNotifier(
              const WaterBottleState(
                connectionStatus: BottleConnectionStatus.disconnected,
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

    expect(find.text('420'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget);
    expect(find.text('Standby'), findsOneWidget);
    expect(find.text('Last sync'), findsOneWidget);
    expect(find.textContaining('Last sync •'), findsOneWidget);
    expect(find.text('BLE not connected'), findsNothing);
    expect(find.text('Not Connected'), findsNothing);
  });

  testWidgets(
      'DashboardScreen Firmware Updates sheet reports USB setup required when connected bottle lacks 0xFF20 OTA service',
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
                firmwareVersion: '1.0.0',
                isLiveBle: true,
                hasLiveReading: true,
                isOtaSupported: false,
                connectedDeviceName: 'H2O-Bottle',
                lastReadingTimestamp: DateTime.now(),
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

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Firmware Updates'), findsOneWidget);
    expect(
      find.text('Current 1.0.0 • USB OTA setup needed'),
      findsOneWidget,
    );

    await tester.tap(find.text('Firmware Updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Bottle Firmware Update'), findsOneWidget);
    expect(find.text('USB Once'), findsOneWidget);
  });
}

class _FakeWaterBottleNotifier extends WaterBottleNotifier {
  final WaterBottleState _initialState;

  _FakeWaterBottleNotifier(this._initialState);

  @override
  WaterBottleState build() => _initialState;
}
