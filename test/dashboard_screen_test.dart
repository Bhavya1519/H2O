import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/core/theme/app_theme.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:my_flutter_app/features/dashboard/presentation/widgets/ios27_liquid_nav_bar.dart';
import 'package:my_flutter_app/features/dashboard/presentation/widgets/water_bottle_stage.dart';
import 'package:my_flutter_app/features/water_tracker/presentation/water_provider.dart';

void main() {
  testWidgets(
      'DashboardScreen displays selected paired bottle in water stage, minimal goal UI, and iOS 27 nav bar',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    HydrationService().updateTelemetry(
      deviceName: 'H2O Pearl Gold 750ml',
      homeBottleAsset: 'assets/images/home_bottle_pearl_gold.png',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          waterBottleProvider.overrideWith(
            () => _FakeWaterBottleNotifier(
              const WaterBottleState(
                connectionStatus: BottleConnectionStatus.connected,
                currentVolumeMl: 550,
                totalCapacityMl: 750,
                batteryPercent: 94,
                lastSipAmount: 50,
                todayTotalConsumedMl: 1450,
                dailyTargetMl: 2500,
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

    // 1. Minimal header + summary pill
    expect(find.text('H\u2082O'), findsOneWidget);
    expect(find.text('Drink Smart. Live Better.'), findsOneWidget);
    expect(find.text('1450'), findsOneWidget);
    expect(find.text('of 2500 ml \u2022 58%'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    // 2. Center WaterBottleStage displays user's selected high-res bottle
    final stageFinder = find.byType(WaterBottleStage);
    expect(stageFinder, findsOneWidget);
    final stageWidget = tester.widget<WaterBottleStage>(stageFinder);
    expect(
      stageWidget.bottleAssetPath,
      'assets/images/home_bottle_pearl_gold.png',
    );

    // 3. Today's Goal + tip strip (unwanted dashboard clutter removed)
    expect(find.text("Today's Goal"), findsOneWidget);
    expect(find.text('2500'), findsOneWidget);
    expect(find.text('58%'), findsOneWidget);
    expect(find.text("Great! Keep going, you're on track!"), findsOneWidget);
    expect(find.text('+150'), findsNothing);
    expect(find.text('+250'), findsNothing);
    expect(find.text('+500'), findsNothing);

    // 4. iOS 27 Liquid Glass Bottom Navigation switches across all 4 tabs
    expect(find.byType(Ios27LiquidNavBar), findsOneWidget);
    await tester.tap(find.text('Stats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hydration Stats'), findsOneWidget);

    await tester.tap(find.text('Reminders'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Smart Reminders'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Profile & Bottle'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WaterBottleStage), findsOneWidget);
  });

  testWidgets(
      'DashboardScreen displays live load-cell reading, BLE badge, and live telemetry sheet',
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
                currentVolumeMl: 420,
                totalCapacityMl: 1000,
                batteryPercent: 87,
                lastSipAmount: 30,
                todayTotalConsumedMl: 250,
                dailyTargetMl: 2000,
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

    expect(find.text('ESP32 Live'), findsOneWidget);
    expect(find.text('Live Load Cell'), findsOneWidget);
    expect(find.text('87%'), findsOneWidget);
    expect(find.text('420 ml • 42%'), findsOneWidget);

    // Open Hardware Telemetry bottom sheet and verify live readout
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('LIVE BLE'), findsOneWidget);
    expect(find.text('420'), findsOneWidget);
    expect(find.text('ml / g'), findsOneWidget);
    expect(find.text('42% full • 4 pkts'), findsOneWidget);
  });
}

class _FakeWaterBottleNotifier extends WaterBottleNotifier {
  final WaterBottleState _initialState;

  _FakeWaterBottleNotifier(this._initialState);

  @override
  WaterBottleState build() => _initialState;
}
