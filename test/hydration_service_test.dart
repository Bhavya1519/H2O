import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HydrationService().resetForTest(
      clock: () => DateTime(2026, 12, 13, 11, 30),
    );
  });

  test('HydrationService initializes with zero hardcoded intake, streak, or BLE telemetry',
      () async {
    final service = HydrationService();
    await service.initialize(
      userEmail: 'alex@h2o.app',
      clock: () => DateTime(2026, 12, 13, 11, 30),
    );

    expect(service.currentIntakeMl, 0);
    expect(service.yesterdayIntakeMl, 0);
    expect(service.streakDays, 0);
    expect(service.hourlyHistory, isEmpty);
    expect(service.todaySips, isEmpty);
    expect(service.isConnected, isFalse);
    expect(service.connectedDeviceName, isNull);
    expect(service.batteryPercent, isNull);
    expect(service.waterTempCelsius, isNull);
    expect(service.firmwareVersion, isNull);
    expect(service.bottleCurrentWaterMl, isNull);
  });

  test('Logging and removing sips updates today total, hourly buckets, and persists across reload',
      () async {
    final now = DateTime(2026, 12, 13, 10, 15);
    final service = HydrationService();
    await service.initialize(
      userEmail: 'user@h2o.app',
      clock: () => now,
    );

    service.logIntake(250, at: DateTime(2026, 12, 13, 9, 0));
    service.logIntake(350, at: DateTime(2026, 12, 13, 10, 15));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(service.currentIntakeMl, 600);
    expect(service.hourlyHistory.length, 2);
    expect(service.hourlyHistory[0].hour, 9);
    expect(service.hourlyHistory[0].amountMl, 250);
    expect(service.hourlyHistory[1].hour, 10);
    expect(service.hourlyHistory[1].amountMl, 350);
    expect(service.todaySips.length, 2);

    // Simulate app restart for same user
    service.resetForTest(clock: () => now);
    await service.initialize(
      userEmail: 'user@h2o.app',
      clock: () => now,
    );

    expect(service.currentIntakeMl, 600);
    expect(service.hourlyHistory.length, 2);
    expect(service.todaySips.length, 2);

    // Remove one sip entry cleanly
    final entryId = service.todaySips.first.id;
    service.removeSipEntry(entryId);
    expect(service.currentIntakeMl, 250);
    expect(service.hourlyHistory.length, 1);
  });

  test('Dynamic streakDays counts consecutive days meeting goal and tracks real yesterday total',
      () async {
    final today = DateTime(2026, 12, 13, 14, 0);
    final service = HydrationService();
    await service.initialize(
      userEmail: 'streak@h2o.app',
      clock: () => today,
    );
    service.setTargetGoal(2000);

    service.setDayRecordForTest(DateTime(2026, 12, 11), 2200);
    service.setDayRecordForTest(DateTime(2026, 12, 12), 2100);

    expect(service.yesterdayIntakeMl, 2100);
    expect(service.streakDays, 2);

    service.logIntake(2000, at: today);
    expect(service.streakDays, 3);
  });

  test('Quiet hours and reminder evaluation trigger cleanly and respect snooze',
      () async {
    var clockTime = DateTime(2026, 12, 13, 14, 0);
    final service = HydrationService();
    await service.initialize(
      userEmail: 'rem@h2o.app',
      clock: () => clockTime,
    );
    service.setRemindersEnabled(true);
    service.setReminderInterval(30);
    service.setQuietHours(startMinutes: 22 * 60, endMinutes: 7 * 60);

    expect(service.isInQuietHours, isFalse);
    expect(service.evaluateReminderTick(), isFalse);

    // Advance 31 minutes past interval
    clockTime = clockTime.add(const Duration(minutes: 31));
    expect(service.evaluateReminderTick(), isTrue);
    expect(service.activeReminderMessage, isNotNull);

    // Snooze clears active banner
    service.snoozeReminder(15);
    expect(service.activeReminderMessage, isNull);
    expect(service.evaluateReminderTick(), isFalse);

    // Quiet hours blocks reminders at 23:00
    clockTime = DateTime(2026, 12, 13, 23, 0);
    expect(service.isInQuietHours, isTrue);
    expect(service.evaluateReminderTick(), isFalse);
  });
}
