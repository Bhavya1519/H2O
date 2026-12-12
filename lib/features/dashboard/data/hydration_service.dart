import 'dart:async';
import 'package:flutter/foundation.dart';

/// Hourly intake data point for analytics
class HourlyIntake {
  final int hour; // 24-hour format
  final int amountMl;

  const HourlyIntake({required this.hour, required this.amountMl});

  String get label {
    if (hour == 0) return '12A';
    if (hour < 12) return '${hour}A';
    if (hour == 12) return '12P';
    return '${hour - 12}P';
  }
}

/// Central state and service managing IoT bottle telemetry and hydration metrics
class HydrationService extends ChangeNotifier {
  static final HydrationService _instance = HydrationService._internal();
  factory HydrationService() => _instance;
  HydrationService._internal();

  // === Hydration Target & Current Intake ===
  int _currentIntakeMl = 2150;
  int _targetGoalMl = 2800;
  int _streakDays = 14;

  int get currentIntakeMl => _currentIntakeMl;
  int get targetGoalMl => _targetGoalMl;
  int get streakDays => _streakDays;
  double get progress => (_currentIntakeMl / _targetGoalMl).clamp(0.0, 1.0);
  int get remainingMl => (_targetGoalMl - _currentIntakeMl).clamp(0, _targetGoalMl);

  // === IoT Bottle Telemetry ===
  String _connectedDeviceName = 'H2O Sky Alpine 750ml';
  String _homeBottleAsset = 'assets/images/home_bottle_sky_alpine.png';
  String _firmwareVersion = 'v2.4.1';
  int _batteryPercent = 92;
  bool _isBatteryCharging = false;
  double _waterTempCelsius = 16.5;
  bool _isConnected = false;
  int _bottleCapacityMl = 750;
  int _bottleCurrentWaterMl = 550;

  String get connectedDeviceName => _connectedDeviceName;
  String get homeBottleAsset => _homeBottleAsset;
  String get firmwareVersion => _firmwareVersion;
  int get batteryPercent => _batteryPercent;
  bool get isBatteryCharging => _isBatteryCharging;
  double get waterTempCelsius => _waterTempCelsius;
  bool get isConnected => _isConnected;
  int get bottleCapacityMl => _bottleCapacityMl;
  int get bottleCurrentWaterMl => _bottleCurrentWaterMl;

  /// Maps a paired bottle name/identifier to its high-res home cutout asset.
  static String resolveHomeBottleAsset(String value) {
    final lower = value.toLowerCase();
    if (lower.contains('pearl') || lower.contains('gold')) {
      return 'assets/images/home_bottle_pearl_gold.png';
    }
    if (lower.contains('onyx') ||
        lower.contains('obsidian') ||
        lower.contains('black')) {
      return 'assets/images/home_bottle_obsidian.png';
    }
    if (lower.contains('midnight') || lower.contains('navy')) {
      return 'assets/images/home_bottle_navy_alpine.png';
    }
    return 'assets/images/home_bottle_sky_alpine.png';
  }

  /// Update bottle water level when a sip is recorded or mock sip occurs
  void onBottleVolumeUpdated(int newVolumeMl) {
    final diff = _bottleCurrentWaterMl - newVolumeMl;
    _bottleCurrentWaterMl = newVolumeMl;
    if (diff > 0) {
      logIntake(diff);
    }
    notifyListeners();
  }

  /// Manually or automatically refill the physical bottle
  void refillBottle() {
    _bottleCurrentWaterMl = _bottleCapacityMl;
    notifyListeners();
  }

  // === UV-C Sterilization Feature ===
  bool _isSterilizing = false;
  int _sterilizationSecondsRemaining = 0;
  Timer? _sterilizationTimer;

  bool get isSterilizing => _isSterilizing;
  int get sterilizationSecondsRemaining => _sterilizationSecondsRemaining;

  // === Reminder Settings ===
  int _reminderIntervalMinutes = 45;
  bool _remindersEnabled = true;
  int get reminderIntervalMinutes => _reminderIntervalMinutes;
  bool get remindersEnabled => _remindersEnabled;

  void setRemindersEnabled(bool enabled) {
    _remindersEnabled = enabled;
    notifyListeners();
  }

  // === Hourly Log ===
  final List<HourlyIntake> _hourlyHistory = [
    const HourlyIntake(hour: 8, amountMl: 350),
    const HourlyIntake(hour: 10, amountMl: 400),
    const HourlyIntake(hour: 12, amountMl: 550),
    const HourlyIntake(hour: 14, amountMl: 300),
    const HourlyIntake(hour: 16, amountMl: 350),
    const HourlyIntake(hour: 18, amountMl: 200),
  ];

  List<HourlyIntake> get hourlyHistory => List.unmodifiable(_hourlyHistory);

  /// Log additional hydration intake (from manual button or BLE sip detection)
  void logIntake(int amountMl) {
    _currentIntakeMl = (_currentIntakeMl + amountMl).clamp(0, 6000);
    if (_currentIntakeMl >= _targetGoalMl && _streakDays == 14) {
      _streakDays = 15;
    }
    notifyListeners();
  }

  /// Update hydration daily goal
  void setTargetGoal(int goalMl) {
    _targetGoalMl = goalMl.clamp(1000, 5000);
    notifyListeners();
  }

  /// Update reminder interval
  void setReminderInterval(int minutes) {
    _reminderIntervalMinutes = minutes;
    notifyListeners();
  }

  /// Trigger UV-C bottle self-cleaning sterilization cycle (60 seconds)
  void startUvcSterilization() {
    if (_isSterilizing) return;
    _isSterilizing = true;
    _sterilizationSecondsRemaining = 60;
    notifyListeners();

    _sterilizationTimer?.cancel();
    _sterilizationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_sterilizationSecondsRemaining > 1) {
        _sterilizationSecondsRemaining--;
        notifyListeners();
      } else {
        _isSterilizing = false;
        _sterilizationSecondsRemaining = 0;
        timer.cancel();
        notifyListeners();
      }
    });
  }

  /// Update live telemetry received from bottle BLE GATT characteristics
  void updateTelemetry({
    int? battery,
    bool? isCharging,
    double? waterTemp,
    String? deviceName,
    String? homeBottleAsset,
    String? firmware,
    int? capacity,
    bool? isConnected,
    int? currentWaterMl,
    int? currentIntakeMl,
  }) {
    if (battery != null) _batteryPercent = battery;
    if (isCharging != null) _isBatteryCharging = isCharging;
    if (waterTemp != null) _waterTempCelsius = waterTemp;
    if (deviceName != null) {
      _connectedDeviceName = deviceName;
      if (homeBottleAsset == null) {
        _homeBottleAsset = resolveHomeBottleAsset(deviceName);
      }
    }
    if (homeBottleAsset != null) _homeBottleAsset = homeBottleAsset;
    if (firmware != null) _firmwareVersion = firmware;
    if (capacity != null) _bottleCapacityMl = capacity;
    if (isConnected != null) _isConnected = isConnected;
    if (currentWaterMl != null) _bottleCurrentWaterMl = currentWaterMl;
    if (currentIntakeMl != null) {
      _currentIntakeMl = currentIntakeMl.clamp(0, 6000);
    }
    notifyListeners();
  }

  /// Toggle device connection simulation
  void toggleConnection() {
    _isConnected = !_isConnected;
    notifyListeners();
  }

  @override
  void dispose() {
    _sterilizationTimer?.cancel();
    super.dispose();
  }
}
