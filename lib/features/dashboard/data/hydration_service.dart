import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hourly intake data point for analytics and rhythm curves.
class HourlyIntake {
  final int hour; // 24-hour format (0..23)
  final int amountMl;

  const HourlyIntake({required this.hour, required this.amountMl});

  String get label {
    if (hour == 0) return '12A';
    if (hour < 12) return '${hour}A';
    if (hour == 12) return '12P';
    return '${hour - 12}P';
  }
}

/// Individual recorded hydration event (from live BLE sip detection or manual log).
class SipLogEntry {
  final String id;
  final DateTime timestamp;
  final int amountMl;
  final String source; // 'ble' or 'manual'

  const SipLogEntry({
    required this.id,
    required this.timestamp,
    required this.amountMl,
    required this.source,
  });

  bool get isFromBle => source == 'ble';

  Map<String, dynamic> toJson() => {
        'id': id,
        'ts': timestamp.millisecondsSinceEpoch,
        'ml': amountMl,
        'src': source,
      };

  factory SipLogEntry.fromJson(Map<String, dynamic> json) {
    return SipLogEntry(
      id: (json['id'] as String?) ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (json['ts'] as num?)?.toInt() ?? 0,
      ),
      amountMl: (json['ml'] as num?)?.toInt() ?? 0,
      source: (json['src'] as String?) ?? 'manual',
    );
  }
}

/// Daily summary used for 7-day history and streak calculation.
class DailyHydrationSummary {
  final DateTime date;
  final int totalMl;
  final int goalMl;

  const DailyHydrationSummary({
    required this.date,
    required this.totalMl,
    required this.goalMl,
  });

  bool get metGoal => goalMl > 0 && totalMl >= goalMl;
  double get ratio => goalMl > 0 ? (totalMl / goalMl).clamp(0.0, 1.0) : 0.0;
}

/// Central dynamic state & persistence service for H2O hydration tracking,
/// real BLE telemetry, historical analytics, and smart reminders.
class HydrationService extends ChangeNotifier {
  static final HydrationService _instance = HydrationService._internal();
  factory HydrationService() => _instance;
  HydrationService._internal();

  static const String _defaultScope = 'local';
  static const int maxDailyIntakeMl = 10000;

  DateTime Function() _clock = DateTime.now;
  String _userScope = _defaultScope;
  bool _initialized = false;

  // === Persisted User Preferences & Goals ===
  int _targetGoalMl = 2500;
  int _bottleCapacityMl = 750;
  String _homeBottleAsset = 'assets/images/home_bottle_sky_alpine.png';
  String? _lastPairedDeviceName;
  String? _lastPairedDeviceId;

  // === Persisted Hydration Logs (Zero Hardcoded Initial Intake) ===
  final Map<String, int> _dailyTotals = {};
  final Map<String, Map<int, int>> _hourlyByDate = {};
  final List<SipLogEntry> _todaySips = [];

  // === Live BLE Hardware Telemetry (Strict Nullable — Never Fabricated) ===
  bool _isConnected = false;
  String? _connectedDeviceName;
  String? _firmwareVersion;
  int? _batteryPercent;
  bool _isBatteryCharging = false;
  double? _waterTempCelsius;
  int? _bottleCurrentWaterMl;
  int? _rssi;
  int? _previousSyncedWaterMl;
  int? _previousSyncedBatteryPercent;
  DateTime? _previousSyncedAt;

  // === Reminder Preferences & Live Scheduling State ===
  bool _remindersEnabled = true;
  int _reminderIntervalMinutes = 60;
  int _quietStartMinutes = 22 * 60; // 10:00 PM
  int _quietEndMinutes = 7 * 60; // 7:00 AM
  DateTime _reminderAnchorTime = DateTime.now();
  DateTime? _snoozeUntil;
  String? _activeReminderMessage;

  // === Keys ===
  String get _scopePrefix => 'h2o_hs_${_userScope}_';
  String get _kTargetGoal => '${_scopePrefix}goal_ml';
  String get _kCapacity => '${_scopePrefix}cap_ml';
  String get _kAsset => '${_scopePrefix}asset';
  String get _kLastPairedName => '${_scopePrefix}last_dev_name';
  String get _kLastPairedId => '${_scopePrefix}last_dev_id';
  String get _kPrevSyncedWater => '${_scopePrefix}prev_water_ml';
  String get _kPrevSyncedBattery => '${_scopePrefix}prev_battery';
  String get _kPrevSyncedAt => '${_scopePrefix}prev_sync_ms';
  String get _kDailyTotals => '${_scopePrefix}daily_totals';
  String get _kHourlyMap => '${_scopePrefix}hourly_map';
  String get _kTodaySipsDate => '${_scopePrefix}sips_date';
  String get _kTodaySips => '${_scopePrefix}sips';
  String get _kRemindersEnabled => '${_scopePrefix}rem_on';
  String get _kReminderInterval => '${_scopePrefix}rem_min';
  String get _kQuietStart => '${_scopePrefix}rem_q_start';
  String get _kQuietEnd => '${_scopePrefix}rem_q_end';

  static String _normalizeScope(String? email) {
    if (email == null || email.trim().isEmpty) return _defaultScope;
    return email
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._-]'), '_');
  }

  static String dateKeyFor(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String get _todayKey => dateKeyFor(_clock());
  String get _yesterdayKey =>
      dateKeyFor(_clock().subtract(const Duration(days: 1)));

  // === Public Hydration Getters ===
  bool get isInitialized => _initialized;
  int get currentIntakeMl => _dailyTotals[_todayKey] ?? 0;
  int get yesterdayIntakeMl => _dailyTotals[_yesterdayKey] ?? 0;
  int get targetGoalMl => _targetGoalMl;
  double get progress =>
      _targetGoalMl > 0 ? (currentIntakeMl / _targetGoalMl).clamp(0.0, 1.0) : 0.0;
  int get remainingMl => (_targetGoalMl - currentIntakeMl).clamp(0, _targetGoalMl);

  /// Consecutive days ending today (or yesterday if today is still in progress)
  /// where daily intake met [targetGoalMl]. Returns 0 if none.
  int get streakDays {
    if (_targetGoalMl <= 0) return 0;
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    int streak = 0;

    final todayTotal = _dailyTotals[dateKeyFor(today)] ?? 0;
    DateTime cursor;
    if (todayTotal >= _targetGoalMl) {
      streak = 1;
      cursor = today.subtract(const Duration(days: 1));
    } else {
      cursor = today.subtract(const Duration(days: 1));
    }

    for (int i = 0; i < 365; i++) {
      final total = _dailyTotals[dateKeyFor(cursor)] ?? 0;
      if (total >= _targetGoalMl) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  List<HourlyIntake> get hourlyHistory => _sortedHourlyForKey(_todayKey);
  List<HourlyIntake> get yesterdayHourlyHistory =>
      _sortedHourlyForKey(_yesterdayKey);

  List<HourlyIntake> _sortedHourlyForKey(String key) {
    final buckets = _hourlyByDate[key];
    if (buckets == null || buckets.isEmpty) return const [];
    final hours = buckets.keys.toList()..sort();
    return [
      for (final h in hours)
        if ((buckets[h] ?? 0) > 0)
          HourlyIntake(hour: h, amountMl: buckets[h]!),
    ];
  }

  List<SipLogEntry> get todaySips {
    final today = _todayKey;
    return List.unmodifiable(
      _todaySips.where((e) => dateKeyFor(e.timestamp) == today),
    );
  }

  List<DailyHydrationSummary> get last7Days {
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    return List.generate(7, (idx) {
      final day = today.subtract(Duration(days: 6 - idx));
      final key = dateKeyFor(day);
      return DailyHydrationSummary(
        date: day,
        totalMl: _dailyTotals[key] ?? 0,
        goalMl: _targetGoalMl,
      );
    });
  }

  // === Public Hardware / Bottle Getters ===
  bool get isConnected => _isConnected;
  String? get connectedDeviceName => _connectedDeviceName;
  String? get lastPairedDeviceName => _lastPairedDeviceName;
  String? get lastPairedDeviceId => _lastPairedDeviceId;
  String get homeBottleAsset => _homeBottleAsset;
  String? get firmwareVersion => _firmwareVersion;
  int? get batteryPercent => _batteryPercent;
  bool get isBatteryCharging => _isBatteryCharging;
  double? get waterTempCelsius => _waterTempCelsius;
  int get bottleCapacityMl => _bottleCapacityMl;
  int? get bottleCurrentWaterMl => _bottleCurrentWaterMl;
  int? get rssi => _rssi;
  int? get previousSyncedWaterMl => _previousSyncedWaterMl;
  int? get previousSyncedBatteryPercent => _previousSyncedBatteryPercent;
  DateTime? get previousSyncedAt => _previousSyncedAt;
  bool get hasPreviousSync =>
      _previousSyncedWaterMl != null ||
      _previousSyncedBatteryPercent != null ||
      _previousSyncedAt != null ||
      (_lastPairedDeviceName != null && _lastPairedDeviceName!.isNotEmpty);

  String previousSyncAgeLabel([DateTime? now]) {
    final syncedAt = _previousSyncedAt;
    if (syncedAt == null) return 'Previous sync';
    final diff = (now ?? _clock()).difference(syncedAt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  // === Public Reminder Getters ===
  bool get remindersEnabled => _remindersEnabled;
  int get reminderIntervalMinutes => _reminderIntervalMinutes;
  int get quietStartMinutes => _quietStartMinutes;
  int get quietEndMinutes => _quietEndMinutes;
  String? get activeReminderMessage => _activeReminderMessage;

  bool get isInQuietHours {
    final now = _clock();
    final mins = now.hour * 60 + now.minute;
    if (_quietStartMinutes == _quietEndMinutes) return false;
    if (_quietStartMinutes < _quietEndMinutes) {
      return mins >= _quietStartMinutes && mins < _quietEndMinutes;
    }
    return mins >= _quietStartMinutes || mins < _quietEndMinutes;
  }

  DateTime? get nextReminderAt {
    if (!_remindersEnabled) return null;
    final scheduled =
        _reminderAnchorTime.add(Duration(minutes: _reminderIntervalMinutes));
    final snooze = _snoozeUntil;
    if (snooze != null && snooze.isAfter(scheduled)) {
      return snooze;
    }
    return scheduled;
  }

  Duration? get timeUntilNextReminder {
    final next = nextReminderAt;
    if (next == null) return null;
    final diff = next.difference(_clock());
    return diff.isNegative ? Duration.zero : diff;
  }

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

  /// Initializes or reloads persisted hydration logs & preferences for [userEmail].
  Future<void> initialize({
    String? userEmail,
    DateTime Function()? clock,
    int? fallbackGoalMl,
  }) async {
    if (clock != null) _clock = clock;
    final nextScope = _normalizeScope(userEmail);
    if (_initialized && nextScope == _userScope) return;
    _userScope = nextScope;
    _initialized = true;
    await _loadFromPrefs(fallbackGoalMl: fallbackGoalMl);
    notifyListeners();
  }

  /// Switches active user scope (e.g. after sign-in or sign-out).
  Future<void> loadForUser(
    String? userEmail, {
    int? fallbackGoalMl,
  }) async {
    _userScope = _normalizeScope(userEmail);
    _initialized = true;
    await _loadFromPrefs(fallbackGoalMl: fallbackGoalMl);
    notifyListeners();
  }

  /// Resets in-memory state cleanly for isolated unit/widget tests.
  @visibleForTesting
  void resetForTest({
    DateTime Function()? clock,
    String? userEmail,
  }) {
    _clock = clock ?? DateTime.now;
    _userScope = _normalizeScope(userEmail);
    _initialized = false;
    _targetGoalMl = 2500;
    _bottleCapacityMl = 750;
    _homeBottleAsset = 'assets/images/home_bottle_sky_alpine.png';
    _lastPairedDeviceName = null;
    _lastPairedDeviceId = null;
    _dailyTotals.clear();
    _hourlyByDate.clear();
    _todaySips.clear();
    _isConnected = false;
    _connectedDeviceName = null;
    _firmwareVersion = null;
    _batteryPercent = null;
    _isBatteryCharging = false;
    _waterTempCelsius = null;
    _bottleCurrentWaterMl = null;
    _rssi = null;
    _previousSyncedWaterMl = null;
    _previousSyncedBatteryPercent = null;
    _previousSyncedAt = null;
    _remindersEnabled = true;
    _reminderIntervalMinutes = 60;
    _quietStartMinutes = 22 * 60;
    _quietEndMinutes = 7 * 60;
    _reminderAnchorTime = _clock();
    _snoozeUntil = null;
    _activeReminderMessage = null;
    notifyListeners();
  }

  Future<SharedPreferences?> _safePrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadFromPrefs({int? fallbackGoalMl}) async {
    _dailyTotals.clear();
    _hourlyByDate.clear();
    _todaySips.clear();

    final prefs = await _safePrefs();
    if (prefs == null) {
      if (fallbackGoalMl != null) {
        _targetGoalMl = fallbackGoalMl.clamp(1000, 6000);
      }
      return;
    }

    _targetGoalMl = (prefs.getInt(_kTargetGoal) ?? fallbackGoalMl ?? 2500)
        .clamp(1000, 6000);
    _bottleCapacityMl = (prefs.getInt(_kCapacity) ?? 750).clamp(250, 3000);
    _homeBottleAsset =
        prefs.getString(_kAsset) ?? 'assets/images/home_bottle_sky_alpine.png';
    _lastPairedDeviceName = prefs.getString(_kLastPairedName);
    _lastPairedDeviceId = prefs.getString(_kLastPairedId);
    _previousSyncedWaterMl = prefs.getInt(_kPrevSyncedWater);
    _previousSyncedBatteryPercent = prefs.getInt(_kPrevSyncedBattery);
    final prevSyncMs = prefs.getInt(_kPrevSyncedAt);
    _previousSyncedAt = prevSyncMs != null
        ? DateTime.fromMillisecondsSinceEpoch(prevSyncMs)
        : null;

    _remindersEnabled = prefs.getBool(_kRemindersEnabled) ?? true;
    _reminderIntervalMinutes =
        (prefs.getInt(_kReminderInterval) ?? 60).clamp(15, 240);
    _quietStartMinutes = prefs.getInt(_kQuietStart) ?? (22 * 60);
    _quietEndMinutes = prefs.getInt(_kQuietEnd) ?? (7 * 60);
    _reminderAnchorTime = _clock();
    _snoozeUntil = null;
    _activeReminderMessage = null;

    final rawTotals = prefs.getString(_kDailyTotals);
    if (rawTotals != null && rawTotals.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawTotals);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            final v = (entry.value as num?)?.toInt();
            if (v != null && v >= 0) {
              _dailyTotals[entry.key] = v;
            }
          }
        }
      } catch (_) {}
    }

    final rawHourly = prefs.getString(_kHourlyMap);
    if (rawHourly != null && rawHourly.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHourly);
        if (decoded is Map<String, dynamic>) {
          for (final dateEntry in decoded.entries) {
            if (dateEntry.value is Map<String, dynamic>) {
              final hourMap = <int, int>{};
              for (final hEntry
                  in (dateEntry.value as Map<String, dynamic>).entries) {
                final h = int.tryParse(hEntry.key);
                final ml = (hEntry.value as num?)?.toInt();
                if (h != null && h >= 0 && h < 24 && ml != null && ml > 0) {
                  hourMap[h] = ml;
                }
              }
              if (hourMap.isNotEmpty) {
                _hourlyByDate[dateEntry.key] = hourMap;
              }
            }
          }
        }
      } catch (_) {}
    }

    final savedSipsDate = prefs.getString(_kTodaySipsDate);
    if (savedSipsDate == _todayKey) {
      final rawSips = prefs.getString(_kTodaySips);
      if (rawSips != null && rawSips.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawSips);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                final entry = SipLogEntry.fromJson(item);
                if (entry.amountMl > 0) _todaySips.add(entry);
              }
            }
          }
        } catch (_) {}
      }
    }

    if (_todaySips.isNotEmpty) {
      _reminderAnchorTime = _todaySips.first.timestamp;
    }
  }

  Future<void> _persistHistory() async {
    final prefs = await _safePrefs();
    if (prefs == null) return;

    // Retain at most the last 90 days in storage
    final cutoff = _clock().subtract(const Duration(days: 90));
    final cutoffKey = dateKeyFor(cutoff);
    _dailyTotals.removeWhere((k, _) => k.compareTo(cutoffKey) < 0);
    _hourlyByDate.removeWhere((k, _) => k.compareTo(cutoffKey) < 0);

    await prefs.setString(_kDailyTotals, jsonEncode(_dailyTotals));
    final hourlyJson = <String, Map<String, int>>{
      for (final entry in _hourlyByDate.entries)
        entry.key: {
          for (final h in entry.value.entries) '${h.key}': h.value,
        },
    };
    await prefs.setString(_kHourlyMap, jsonEncode(hourlyJson));
    await prefs.setString(_kTodaySipsDate, _todayKey);
    await prefs.setString(
      _kTodaySips,
      jsonEncode(_todaySips.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistPrefs() async {
    final prefs = await _safePrefs();
    if (prefs == null) return;
    await prefs.setInt(_kTargetGoal, _targetGoalMl);
    await prefs.setInt(_kCapacity, _bottleCapacityMl);
    await prefs.setString(_kAsset, _homeBottleAsset);
    if (_lastPairedDeviceName != null) {
      await prefs.setString(_kLastPairedName, _lastPairedDeviceName!);
    }
    if (_lastPairedDeviceId != null) {
      await prefs.setString(_kLastPairedId, _lastPairedDeviceId!);
    }
    if (_previousSyncedWaterMl != null) {
      await prefs.setInt(_kPrevSyncedWater, _previousSyncedWaterMl!);
    }
    if (_previousSyncedBatteryPercent != null) {
      await prefs.setInt(_kPrevSyncedBattery, _previousSyncedBatteryPercent!);
    }
    if (_previousSyncedAt != null) {
      await prefs.setInt(
        _kPrevSyncedAt,
        _previousSyncedAt!.millisecondsSinceEpoch,
      );
    }
    await prefs.setBool(_kRemindersEnabled, _remindersEnabled);
    await prefs.setInt(_kReminderInterval, _reminderIntervalMinutes);
    await prefs.setInt(_kQuietStart, _quietStartMinutes);
    await prefs.setInt(_kQuietEnd, _quietEndMinutes);
  }

  /// Logs hydration intake (manual quick-add or automatic BLE sip detection)
  /// into today's total, hourly bucket, and timestamped sip history.
  void logIntake(
    int amountMl, {
    String source = 'manual',
    DateTime? at,
  }) {
    if (amountMl <= 0) return;
    final now = at ?? _clock();
    final key = dateKeyFor(now);

    final prev = _dailyTotals[key] ?? 0;
    _dailyTotals[key] = (prev + amountMl).clamp(0, maxDailyIntakeMl);

    final hourMap = _hourlyByDate.putIfAbsent(key, () => {});
    hourMap[now.hour] = (hourMap[now.hour] ?? 0) + amountMl;

    if (key == _todayKey) {
      _todaySips.removeWhere((e) => dateKeyFor(e.timestamp) != key);
      _todaySips.insert(
        0,
        SipLogEntry(
          id: '${now.microsecondsSinceEpoch}_$amountMl',
          timestamp: now,
          amountMl: amountMl,
          source: source,
        ),
      );
      _reminderAnchorTime = now;
      _snoozeUntil = null;
      _activeReminderMessage = null;
    }

    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Records a sip detected automatically from BLE load-cell weight delta.
  void recordBleSip(int amountMl, {DateTime? at}) {
    logIntake(amountMl, source: 'ble', at: at);
  }

  /// Removes a single logged sip entry from today's records.
  void removeSipEntry(String id) {
    final idx = _todaySips.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final entry = _todaySips.removeAt(idx);
    final key = dateKeyFor(entry.timestamp);
    final prevTotal = _dailyTotals[key] ?? 0;
    final nextTotal = (prevTotal - entry.amountMl).clamp(0, maxDailyIntakeMl);
    if (nextTotal == 0) {
      _dailyTotals.remove(key);
    } else {
      _dailyTotals[key] = nextTotal;
    }

    final hourMap = _hourlyByDate[key];
    if (hourMap != null) {
      final prevHour = hourMap[entry.timestamp.hour] ?? 0;
      final nextHour = (prevHour - entry.amountMl).clamp(0, maxDailyIntakeMl);
      if (nextHour == 0) {
        hourMap.remove(entry.timestamp.hour);
      } else {
        hourMap[entry.timestamp.hour] = nextHour;
      }
    }

    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Resets today's accumulated intake and hourly buckets back to zero.
  void resetTodayIntake() {
    final key = _todayKey;
    _dailyTotals.remove(key);
    _hourlyByDate.remove(key);
    _todaySips.clear();
    _activeReminderMessage = null;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Seeds a historical day's total/hourly log (useful for testing & sync).
  @visibleForTesting
  void setDayRecordForTest(
    DateTime date,
    int totalMl, {
    Map<int, int>? hourlyBuckets,
  }) {
    final key = dateKeyFor(date);
    if (totalMl <= 0) {
      _dailyTotals.remove(key);
      _hourlyByDate.remove(key);
    } else {
      _dailyTotals[key] = totalMl;
      if (hourlyBuckets != null) {
        _hourlyByDate[key] = Map<int, int>.from(hourlyBuckets);
      }
    }
    notifyListeners();
  }

  /// Update personalized daily hydration target.
  void setTargetGoal(int goalMl) {
    _targetGoalMl = goalMl.clamp(1000, 6000);
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Update configured bottle capacity in mL.
  void setBottleCapacity(int capacityMl) {
    _bottleCapacityMl = capacityMl.clamp(250, 3000);
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Updates visual bottle appearance without altering live BLE connection state.
  void setPreferredBottleFinish({
    required String homeBottleAsset,
  }) {
    _homeBottleAsset = homeBottleAsset;
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Update bottle water level when live telemetry arrives (does NOT synthesize intake).
  void onBottleVolumeUpdated(int newVolumeMl) {
    _bottleCurrentWaterMl = newVolumeMl.clamp(0, _bottleCapacityMl * 2);
    notifyListeners();
  }

  /// Updates reminder enabled state and persists.
  void setRemindersEnabled(bool enabled) {
    _remindersEnabled = enabled;
    if (enabled) {
      _reminderAnchorTime = _clock();
    } else {
      _activeReminderMessage = null;
      _snoozeUntil = null;
    }
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Updates reminder cadence interval in minutes and persists.
  void setReminderInterval(int minutes) {
    _reminderIntervalMinutes = minutes.clamp(15, 240);
    _reminderAnchorTime = _clock();
    _snoozeUntil = null;
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Updates quiet hours window (minutes since midnight).
  void setQuietHours({
    required int startMinutes,
    required int endMinutes,
  }) {
    _quietStartMinutes = startMinutes.clamp(0, 1439);
    _quietEndMinutes = endMinutes.clamp(0, 1439);
    unawaited(_persistPrefs());
    notifyListeners();
  }

  /// Checks whether a scheduled hydration reminder should fire right now.
  bool evaluateReminderTick({bool force = false}) {
    if (!force) {
      if (!_remindersEnabled) return false;
      if (isInQuietHours) return false;
      if (remainingMl <= 0) return false;
      final next = nextReminderAt;
      if (next == null || _clock().isBefore(next)) return false;
    }

    final now = _clock();
    _reminderAnchorTime = now;
    _snoozeUntil = null;
    final left = remainingMl;
    _activeReminderMessage = left > 0
        ? 'Time for a sip — $left ml left to reach your $targetGoalMl ml goal.'
        : 'Great hydration today — take a refreshing sip.';
    notifyListeners();
    return true;
  }

  /// Snoozes the current reminder alert for [minutes].
  void snoozeReminder(int minutes) {
    final now = _clock();
    _snoozeUntil = now.add(Duration(minutes: minutes.clamp(5, 180)));
    _activeReminderMessage = null;
    notifyListeners();
  }

  /// Dismisses the active reminder banner.
  void dismissReminder() {
    if (_activeReminderMessage == null) return;
    _activeReminderMessage = null;
    notifyListeners();
  }

  /// Clears live hardware telemetry when BLE disconnects while preserving
  /// the most recent synced water level and battery for calm offline display.
  void clearLiveBleTelemetry() {
    final hadLiveSession =
        _isConnected ||
        _bottleCurrentWaterMl != null ||
        _batteryPercent != null;
    if (_bottleCurrentWaterMl != null) {
      _previousSyncedWaterMl = _bottleCurrentWaterMl;
    }
    if (_batteryPercent != null) {
      _previousSyncedBatteryPercent = _batteryPercent;
    }
    if (hadLiveSession) {
      _previousSyncedAt = _clock();
      unawaited(_persistPrefs());
    }
    _isConnected = false;
    _connectedDeviceName = null;
    _batteryPercent = null;
    _isBatteryCharging = false;
    _waterTempCelsius = null;
    _firmwareVersion = null;
    _bottleCurrentWaterMl = null;
    _rssi = null;
    notifyListeners();
  }

  /// Update live telemetry received from bottle BLE GATT characteristics.
  /// Passing `isConnected: false` clears live readings while keeping
  /// previous synced snapshots intact.
  void updateTelemetry({
    int? battery,
    bool? isCharging,
    double? waterTemp,
    String? deviceName,
    String? deviceId,
    String? homeBottleAsset,
    String? firmware,
    int? capacity,
    bool? isConnected,
    int? currentWaterMl,
    int? currentIntakeMl,
    int? rssi,
  }) {
    var shouldPersistSnapshot = false;
    if (isConnected == false) {
      final hadLiveSession =
          _isConnected ||
          _bottleCurrentWaterMl != null ||
          _batteryPercent != null;
      if (_bottleCurrentWaterMl != null) {
        _previousSyncedWaterMl = _bottleCurrentWaterMl;
        shouldPersistSnapshot = true;
      }
      if (_batteryPercent != null) {
        _previousSyncedBatteryPercent = _batteryPercent;
        shouldPersistSnapshot = true;
      }
      if (hadLiveSession) {
        _previousSyncedAt = _clock();
        shouldPersistSnapshot = true;
      }
      _isConnected = false;
      _connectedDeviceName = null;
      _batteryPercent = null;
      _isBatteryCharging = false;
      _waterTempCelsius = null;
      _firmwareVersion = null;
      _bottleCurrentWaterMl = null;
      _rssi = null;
    } else if (isConnected == true) {
      _isConnected = true;
      _previousSyncedAt = _clock();
    }

    if (battery != null) {
      final clampedBattery = battery.clamp(0, 100);
      _batteryPercent = clampedBattery;
      if (_previousSyncedBatteryPercent != clampedBattery) {
        _previousSyncedBatteryPercent = clampedBattery;
        shouldPersistSnapshot = true;
      }
      _previousSyncedAt = _clock();
    }
    if (isCharging != null) _isBatteryCharging = isCharging;
    if (waterTemp != null) _waterTempCelsius = waterTemp;
    if (deviceName != null && deviceName.trim().isNotEmpty) {
      _connectedDeviceName = deviceName.trim();
      _lastPairedDeviceName = deviceName.trim();
      if (homeBottleAsset == null) {
        _homeBottleAsset = resolveHomeBottleAsset(deviceName);
      }
    }
    if (deviceId != null && deviceId.trim().isNotEmpty) {
      _lastPairedDeviceId = deviceId.trim();
    }
    if (homeBottleAsset != null) _homeBottleAsset = homeBottleAsset;
    if (firmware != null && firmware.trim().isNotEmpty) {
      _firmwareVersion = firmware.trim();
    }
    if (capacity != null && capacity > 0) {
      _bottleCapacityMl = capacity.clamp(250, 3000);
    }
    if (currentWaterMl != null) {
      final clampedWater = currentWaterMl.clamp(0, 65535);
      _bottleCurrentWaterMl = clampedWater;
      if (_previousSyncedWaterMl != clampedWater) {
        _previousSyncedWaterMl = clampedWater;
        shouldPersistSnapshot = true;
      }
      _previousSyncedAt = _clock();
    }
    if (rssi != null) _rssi = rssi;
    if (currentIntakeMl != null) {
      _dailyTotals[_todayKey] = currentIntakeMl.clamp(0, maxDailyIntakeMl);
      unawaited(_persistHistory());
    }
    if (deviceName != null ||
        deviceId != null ||
        homeBottleAsset != null ||
        capacity != null ||
        shouldPersistSnapshot) {
      unawaited(_persistPrefs());
    }
    notifyListeners();
  }
}
