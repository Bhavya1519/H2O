import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

/// Real Health Connect (Android) and HealthKit (iOS) synchronization service.
/// Requests runtime OS permissions, reads today's steps, active calories,
/// workouts, and latest weight/height, and exposes honest nullable telemetry
/// with zero hardcoded fallback numbers.
class HealthSyncService extends ChangeNotifier {
  HealthSyncService._internal();
  static final HealthSyncService _instance = HealthSyncService._internal();
  factory HealthSyncService() => _instance;

  final Health _health = Health();

  bool _isConnected = false;
  bool _isSyncing = false;
  String? _statusMessage;
  DateTime? _lastSyncedAt;

  int? _todaySteps;
  double? _todayActiveKcal;
  int? _todayWorkoutMinutes;
  String? _latestWorkoutLabel;
  double? _latestWeightKg;
  double? _latestHeightCm;

  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get isConnected => _isConnected;
  bool get isSyncing => _isSyncing;
  String? get statusMessage => _statusMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  int? get todaySteps => _todaySteps;
  double? get todayActiveKcal => _todayActiveKcal;
  int? get todayWorkoutMinutes => _todayWorkoutMinutes;
  String? get latestWorkoutLabel => _latestWorkoutLabel;
  double? get latestWeightKg => _latestWeightKg;
  double? get latestHeightCm => _latestHeightCm;

  /// Requests OS Health Connect / HealthKit permissions and fetches today's
  /// activity + recent body metrics. Returns `true` if authorized & synced.
  Future<bool> requestAndSync() async {
    if (_isSyncing) return _isConnected;

    if (!isSupportedPlatform) {
      _statusMessage = 'Available on Android Health Connect / iOS';
      notifyListeners();
      return false;
    }

    _isSyncing = true;
    _statusMessage = 'Requesting Health permission...';
    notifyListeners();

    try {
      await _health.configure();

      if (defaultTargetPlatform == TargetPlatform.android) {
        final sdkStatus = await _health.getHealthConnectSdkStatus();
        if (sdkStatus ==
            HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired) {
          _statusMessage = 'Install Health Connect to sync';
          _isSyncing = false;
          notifyListeners();
          await _health.installHealthConnect();
          return false;
        }
        if (sdkStatus == HealthConnectSdkStatus.sdkUnavailable) {
          _statusMessage = 'Health Connect unavailable on this device';
          _isSyncing = false;
          notifyListeners();
          return false;
        }
      }

      const types = <HealthDataType>[
        HealthDataType.STEPS,
        HealthDataType.ACTIVE_ENERGY_BURNED,
        HealthDataType.WORKOUT,
        HealthDataType.WEIGHT,
        HealthDataType.HEIGHT,
      ];
      final permissions = List<HealthDataAccess>.filled(
        types.length,
        HealthDataAccess.READ,
      );

      final granted = await _health.requestAuthorization(
        types,
        permissions: permissions,
      );
      if (!granted) {
        _isConnected = false;
        _statusMessage = 'Health permission denied';
        _isSyncing = false;
        notifyListeners();
        return false;
      }

      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);

      // 1. Steps today
      try {
        _todaySteps = await _health.getTotalStepsInInterval(startOfDay, now);
      } catch (_) {}

      // 2. Active energy & workouts today
      try {
        final activityPoints = await _health.getHealthDataFromTypes(
          types: const [
            HealthDataType.ACTIVE_ENERGY_BURNED,
            HealthDataType.WORKOUT,
          ],
          startTime: startOfDay,
          endTime: now,
        );

        double kcalSum = 0;
        bool hasKcal = false;
        int workoutMins = 0;
        String? workoutLabel;

        for (final p in activityPoints) {
          if (p.type == HealthDataType.ACTIVE_ENERGY_BURNED &&
              p.value is NumericHealthValue) {
            kcalSum += (p.value as NumericHealthValue).numericValue.toDouble();
            hasKcal = true;
          } else if (p.type == HealthDataType.WORKOUT) {
            final mins = p.dateTo.difference(p.dateFrom).inMinutes;
            if (mins > 0) workoutMins += mins;
            if (p.value is WorkoutHealthValue) {
              final wv = p.value as WorkoutHealthValue;
              workoutLabel = _formatWorkoutName(wv.workoutActivityType.name);
              if (!hasKcal && (wv.totalEnergyBurned ?? 0) > 0) {
                kcalSum += wv.totalEnergyBurned!.toDouble();
                hasKcal = true;
              }
            }
          }
        }

        _todayActiveKcal = hasKcal ? kcalSum : null;
        _todayWorkoutMinutes = workoutMins > 0 ? workoutMins : null;
        _latestWorkoutLabel = workoutLabel;
      } catch (_) {}

      // 3. Latest Weight & Height (last 30 days)
      try {
        final bodyPoints = await _health.getHealthDataFromTypes(
          types: const [HealthDataType.WEIGHT, HealthDataType.HEIGHT],
          startTime: now.subtract(const Duration(days: 30)),
          endTime: now,
        );
        bodyPoints.sort((a, b) => b.dateTo.compareTo(a.dateTo));

        for (final p in bodyPoints) {
          if (p.value is! NumericHealthValue) continue;
          final val = (p.value as NumericHealthValue).numericValue.toDouble();
          if (p.type == HealthDataType.WEIGHT && _latestWeightKg == null) {
            _latestWeightKg = val;
          } else if (p.type == HealthDataType.HEIGHT &&
              _latestHeightCm == null) {
            _latestHeightCm = val < 3.0 ? val * 100.0 : val;
          }
        }
      } catch (_) {}

      _isConnected = true;
      _lastSyncedAt = now;
      _statusMessage = defaultTargetPlatform == TargetPlatform.android
          ? 'Synced via Health Connect'
          : 'Synced via Apple Health';
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isConnected = false;
      _statusMessage = 'Health sync unavailable';
      _isSyncing = false;
      notifyListeners();
      return false;
    }
  }

  void disconnect() {
    _isConnected = false;
    _todaySteps = null;
    _todayActiveKcal = null;
    _todayWorkoutMinutes = null;
    _latestWorkoutLabel = null;
    _latestWeightKg = null;
    _latestHeightCm = null;
    _lastSyncedAt = null;
    _statusMessage = null;
    notifyListeners();
  }

  static String _formatWorkoutName(String raw) {
    final spaced = raw.replaceAll('_', ' ').toLowerCase();
    if (spaced.isEmpty) return 'Workout';
    return spaced
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
