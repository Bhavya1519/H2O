import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dashboard/data/hydration_service.dart';

/// Known BLE service & characteristic UUIDs across ESP32 H2O firmware variants.
class BottleBleUuids {
  BottleBleUuids._();

  // H20Hardware (`h2o_scale`) GATT profile
  static final Guid scaleService =
      Guid('0000180d-0000-1000-8000-00805f9b34fb');
  static final Guid scaleTelemetryChar =
      Guid('00002a37-0000-1000-8000-00805f9b34fb');
  static final Guid scaleCommandChar =
      Guid('0000ff01-0000-1000-8000-00805f9b34fb');

  // H2O_Smart_Bottle GATT profile
  static final Guid smartBottleService =
      Guid('0000ff10-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleWeightChar =
      Guid('0000ff11-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleIntakeChar =
      Guid('0000ff12-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleCommandChar =
      Guid('0000ff13-0000-1000-8000-00805f9b34fb');
}

/// Connection status enum for the IoT smart water bottle.
enum BottleConnectionStatus {
  disconnected,
  scanning,
  connected;

  bool get isConnected => this == BottleConnectionStatus.connected;
  bool get isScanning => this == BottleConnectionStatus.scanning;
  bool get isDisconnected => this == BottleConnectionStatus.disconnected;
}

/// Immutable data state holding smart bottle telemetry and hydration tracking.
@immutable
class WaterBottleState {
  /// BLE connection status (disconnected, scanning, connected).
  final BottleConnectionStatus connectionStatus;

  /// Current fluid volume inside the bottle in milliliters.
  final int currentVolumeMl;

  /// Total maximum volume capacity in milliliters (default: 1000 mL).
  final int totalCapacityMl;

  /// Hardware battery percentage remaining (0 to 100).
  final int batteryPercent;

  /// True when the bottle battery is actively charging.
  final bool isBatteryCharging;

  /// Fluid volume (in mL) consumed in the most recently detected sip.
  final int lastSipAmount;

  /// Total cumulative fluid volume (in mL) consumed today.
  final int todayTotalConsumedMl;

  /// Daily target hydration goal in milliliters (default: 2500 mL).
  final int dailyTargetMl;

  /// Timestamp when the most recent sip was recorded.
  final DateTime? lastSipTimestamp;

  /// True when paired with a real BLE hardware peripheral.
  final bool isLiveBle;

  /// True once at least one telemetry packet has been received from the bottle.
  final bool hasLiveReading;

  /// Timestamp when the latest telemetry packet arrived.
  final DateTime? lastReadingTimestamp;

  /// Connected hardware device name, if available.
  final String? connectedDeviceName;

  /// Number of telemetry packets processed during the active session.
  final int packetCount;

  const WaterBottleState({
    this.connectionStatus = BottleConnectionStatus.disconnected,
    this.currentVolumeMl = 1000,
    this.totalCapacityMl = 1000,
    this.batteryPercent = 100,
    this.isBatteryCharging = false,
    this.lastSipAmount = 0,
    this.todayTotalConsumedMl = 0,
    this.dailyTargetMl = 2500,
    this.lastSipTimestamp,
    this.isLiveBle = false,
    this.hasLiveReading = false,
    this.lastReadingTimestamp,
    this.connectedDeviceName,
    this.packetCount = 0,
  });

  /// Percentage of total capacity filled with water (0.0 to 1.0).
  double get fillRatio => totalCapacityMl > 0
      ? (currentVolumeMl / totalCapacityMl).clamp(0.0, 1.0)
      : 0.0;

  /// Fill percentage as an integer (0 to 100).
  int get fillPercentage => (fillRatio * 100).round();

  /// Fraction of today's target goal accomplished (0.0 to 1.0).
  double get dailyTargetProgress => dailyTargetMl > 0
      ? (todayTotalConsumedMl / dailyTargetMl).clamp(0.0, 1.0)
      : 0.0;

  /// Milliliters remaining until daily target goal is reached.
  int get remainingGoalMl =>
      (dailyTargetMl - todayTotalConsumedMl).clamp(0, dailyTargetMl);

  /// Human-friendly relative timestamp for the latest sensor reading.
  String get formattedLastReadingTime {
    if (!hasLiveReading || lastReadingTimestamp == null) {
      return isLiveBle ? 'Waiting for load cell...' : 'Demo mode';
    }
    final diff = DateTime.now().difference(lastReadingTimestamp!);
    if (diff.inSeconds < 5) return 'Live now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    return '${diff.inMinutes}m ago';
  }

  /// Human-friendly relative or clock timestamp for the last sip.
  String get formattedLastSipTime {
    if (lastSipTimestamp == null) return 'No sips yet today';
    final now = DateTime.now();
    final diff = now.difference(lastSipTimestamp!);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    final hour = lastSipTimestamp!.hour > 12
        ? lastSipTimestamp!.hour - 12
        : (lastSipTimestamp!.hour == 0 ? 12 : lastSipTimestamp!.hour);
    final minute = lastSipTimestamp!.minute.toString().padLeft(2, '0');
    final period = lastSipTimestamp!.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  /// Creates a copy of this state with specified fields replaced.
  WaterBottleState copyWith({
    BottleConnectionStatus? connectionStatus,
    int? currentVolumeMl,
    int? totalCapacityMl,
    int? batteryPercent,
    bool? isBatteryCharging,
    int? lastSipAmount,
    int? todayTotalConsumedMl,
    int? dailyTargetMl,
    DateTime? lastSipTimestamp,
    bool? isLiveBle,
    bool? hasLiveReading,
    DateTime? lastReadingTimestamp,
    String? connectedDeviceName,
    int? packetCount,
  }) {
    return WaterBottleState(
      connectionStatus: connectionStatus ?? this.connectionStatus,
      currentVolumeMl: currentVolumeMl ?? this.currentVolumeMl,
      totalCapacityMl: totalCapacityMl ?? this.totalCapacityMl,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      isBatteryCharging: isBatteryCharging ?? this.isBatteryCharging,
      lastSipAmount: lastSipAmount ?? this.lastSipAmount,
      todayTotalConsumedMl: todayTotalConsumedMl ?? this.todayTotalConsumedMl,
      dailyTargetMl: dailyTargetMl ?? this.dailyTargetMl,
      lastSipTimestamp: lastSipTimestamp ?? this.lastSipTimestamp,
      isLiveBle: isLiveBle ?? this.isLiveBle,
      hasLiveReading: hasLiveReading ?? this.hasLiveReading,
      lastReadingTimestamp: lastReadingTimestamp ?? this.lastReadingTimestamp,
      connectedDeviceName: connectedDeviceName ?? this.connectedDeviceName,
      packetCount: packetCount ?? this.packetCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WaterBottleState &&
          runtimeType == other.runtimeType &&
          connectionStatus == other.connectionStatus &&
          currentVolumeMl == other.currentVolumeMl &&
          totalCapacityMl == other.totalCapacityMl &&
          batteryPercent == other.batteryPercent &&
          isBatteryCharging == other.isBatteryCharging &&
          lastSipAmount == other.lastSipAmount &&
          todayTotalConsumedMl == other.todayTotalConsumedMl &&
          dailyTargetMl == other.dailyTargetMl &&
          lastSipTimestamp == other.lastSipTimestamp &&
          isLiveBle == other.isLiveBle &&
          hasLiveReading == other.hasLiveReading &&
          lastReadingTimestamp == other.lastReadingTimestamp &&
          connectedDeviceName == other.connectedDeviceName &&
          packetCount == other.packetCount;

  @override
  int get hashCode => Object.hash(
        connectionStatus,
        currentVolumeMl,
        totalCapacityMl,
        batteryPercent,
        isBatteryCharging,
        lastSipAmount,
        todayTotalConsumedMl,
        dailyTargetMl,
        lastSipTimestamp,
        isLiveBle,
        hasLiveReading,
        lastReadingTimestamp,
        connectedDeviceName,
        packetCount,
      );

  @override
  String toString() =>
      'WaterBottleState(status: ${connectionStatus.name}, volume: $currentVolumeMl/$totalCapacityMl mL, battery: $batteryPercent%${isBatteryCharging ? ' (charging)' : ''}, lastSip: $lastSipAmount mL, todayTotal: $todayTotalConsumedMl/$dailyTargetMl mL, lastSipTime: $formattedLastSipTime)';
}

/// Robust [AsyncNotifier] managing the smart water bottle BLE subscription,
/// raw byte stream decoding, and automatic sip detection.
class WaterBottleNotifier extends AsyncNotifier<WaterBottleState> {
  StreamSubscription<List<int>>? _characteristicSubscription;
  StreamSubscription<List<int>>? _intakeSubscription;
  StreamSubscription<BluetoothConnectionState>? _deviceStateSubscription;
  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothDevice? _activeDevice;
  bool _isBaselineEstablished = false;

  /// Minimum volume drop in mL to qualify as an intentional sip (filters sensor noise/drift).
  static const int minSipThresholdMl = 20;

  bool get canSendCommands =>
      _commandCharacteristic != null &&
      (state.value?.connectionStatus.isConnected ?? false);

  @override
  FutureOr<WaterBottleState> build() {
    // Ensure clean teardown when notifier or provider is disposed
    ref.onDispose(() {
      _cleanupSubscriptions();
    });

    return const WaterBottleState();
  }

  /// Cancels active subscriptions and resets baseline flags.
  void _cleanupSubscriptions() {
    _characteristicSubscription?.cancel();
    _characteristicSubscription = null;
    _intakeSubscription?.cancel();
    _intakeSubscription = null;
    _deviceStateSubscription?.cancel();
    _deviceStateSubscription = null;
    _commandCharacteristic = null;
    _activeDevice = null;
    _isBaselineEstablished = false;
  }

  // === Byte Decoding Helpers ===

  /// Decodes raw incoming bytes into an unsigned 16-bit integer (uint16) representing volume in mL.
  /// Standard BLE GATT characteristics use little-endian byte order by default.
  static int decodeVolumeFromBytes(
    List<int> bytes, {
    Endian endian = Endian.little,
  }) {
    if (bytes.length < 2) {
      throw FormatException(
        'Invalid GATT payload length: expected at least 2 bytes for uint16 volume, received ${bytes.length} bytes',
      );
    }
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    return byteData.getUint16(0, endian);
  }

  /// Decodes 4-byte IEEE-754 float32 weight in grams (used by 0xFF11 firmware) into mL.
  static int decodeFloatWeightMlFromBytes(
    List<int> bytes, {
    Endian endian = Endian.little,
  }) {
    if (bytes.length < 4) {
      throw FormatException(
        'Invalid float32 GATT payload length: expected at least 4 bytes, received ${bytes.length} bytes',
      );
    }
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    final grams = byteData.getFloat32(0, endian);
    if (!grams.isFinite || grams <= 0) return 0;
    return grams.round().clamp(0, 65535);
  }

  /// Decodes optional battery level if present in byte 2 (0 - 100%).
  static int? decodeBatteryFromBytes(List<int> bytes) {
    if (bytes.length >= 3) {
      return bytes[2].clamp(0, 100);
    }
    return null;
  }

  /// Decodes optional charging status bit (bit 0) if present in byte 3.
  static bool? decodeChargingFromBytes(List<int> bytes) {
    if (bytes.length >= 4) {
      return (bytes[3] & 0x01) != 0;
    }
    return null;
  }

  // === Packet Processing & Sip Detection ===

  void _applyVolumeReading(
    int newVolume, {
    int? optionalBattery,
    bool? optionalCharging,
  }) {
    final current = state.value ?? const WaterBottleState();
    final now = DateTime.now();
    final nextBattery = optionalBattery ?? current.batteryPercent;
    final bool nextCharging;
    if (optionalCharging != null) {
      nextCharging = optionalCharging;
    } else if (optionalBattery != null && _isBaselineEstablished) {
      if (nextBattery > current.batteryPercent) {
        nextCharging = true;
      } else if (nextBattery < current.batteryPercent) {
        nextCharging = false;
      } else {
        nextCharging = current.isBatteryCharging;
      }
    } else {
      nextCharging = current.isBatteryCharging;
    }
    final nextCount = current.packetCount + 1;

    // Baseline establishment on initial packet
    if (!_isBaselineEstablished) {
      _isBaselineEstablished = true;
      state = AsyncData(
        current.copyWith(
          currentVolumeMl: newVolume,
          batteryPercent: nextBattery,
          isBatteryCharging: nextCharging,
          hasLiveReading: true,
          lastReadingTimestamp: now,
          packetCount: nextCount,
        ),
      );
      HydrationService().updateTelemetry(
        currentWaterMl: newVolume,
        battery: nextBattery,
        isCharging: nextCharging,
        isConnected: current.connectionStatus.isConnected,
      );
      return;
    }

    final prevVolume = current.currentVolumeMl;
    int nextLastSip = current.lastSipAmount;
    int nextTodayTotal = current.todayTotalConsumedMl;
    DateTime? nextTimestamp = current.lastSipTimestamp;

    if (newVolume < prevVolume) {
      final drop = prevVolume - newVolume;
      if (drop >= minSipThresholdMl) {
        nextLastSip = drop;
        nextTodayTotal += drop;
        nextTimestamp = now;
      }
    }

    state = AsyncData(
      current.copyWith(
        currentVolumeMl: newVolume,
        batteryPercent: nextBattery,
        isBatteryCharging: nextCharging,
        lastSipAmount: nextLastSip,
        todayTotalConsumedMl: nextTodayTotal,
        lastSipTimestamp: nextTimestamp,
        hasLiveReading: true,
        lastReadingTimestamp: now,
        packetCount: nextCount,
      ),
    );
    HydrationService().updateTelemetry(
      currentWaterMl: newVolume,
      battery: nextBattery,
      isCharging: nextCharging,
      currentIntakeMl: nextTodayTotal,
      isConnected: current.connectionStatus.isConnected,
    );
  }

  /// Parses incoming raw bytes, computes volume differences, and detects sips.
  ///
  /// Detection rules:
  /// - The first reading establishes the baseline volume without falsely triggering a sip.
  /// - If volume drops by >= [minSipThresholdMl] (20 mL), it is identified as a sip:
  ///   - `lastSipAmount` is updated to the drop amount.
  ///   - `todayTotalConsumedMl` is incremented by the drop amount.
  /// - If volume drops by < 20 mL, it is considered sensor noise (volume updates, no sip logged).
  /// - If volume increases, the bottle was refilled (volume updates, no sip logged).
  void processIncomingBytes(
    List<int> bytes, {
    Endian endian = Endian.little,
    bool isFloat32Weight = false,
  }) {
    if (isFloat32Weight) {
      if (bytes.length < 4) return;
      final newVolume = decodeFloatWeightMlFromBytes(bytes, endian: endian);
      _applyVolumeReading(newVolume);
      return;
    }

    if (bytes.length < 2) return;
    final newVolume = decodeVolumeFromBytes(bytes, endian: endian);
    final optionalBattery = decodeBatteryFromBytes(bytes);
    final optionalCharging = decodeChargingFromBytes(bytes);
    _applyVolumeReading(
      newVolume,
      optionalBattery: optionalBattery,
      optionalCharging: optionalCharging,
    );
  }

  void _processIntakeBytes(List<int> bytes, {Endian endian = Endian.little}) {
    if (bytes.length < 8) return;
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    final consumedMl = byteData.getUint32(0, endian);
    final goalMl = byteData.getUint32(4, endian);
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(
        todayTotalConsumedMl: consumedMl,
        dailyTargetMl: goalMl > 0 ? goalMl : current.dailyTargetMl,
      ),
    );
    HydrationService().updateTelemetry(
      currentIntakeMl: consumedMl,
    );
  }

  // === BLE Characteristic Subscription ===

  /// Subscribes to the characteristic notification stream from a [BluetoothCharacteristic]
  /// and automatically manages connection state and lifecycle.
  Future<void> attachCharacteristic(
    BluetoothCharacteristic characteristic, {
    Endian endian = Endian.little,
    bool enableNotifications = true,
    BluetoothCharacteristic? commandCharacteristic,
    BluetoothCharacteristic? intakeCharacteristic,
    String? deviceName,
    bool? isFloat32Weight,
  }) async {
    _cleanupSubscriptions();
    _activeDevice = characteristic.device;
    _commandCharacteristic = commandCharacteristic;

    final useFloat32 = isFloat32Weight ??
        (characteristic.uuid == BottleBleUuids.smartBottleWeightChar);
    final resolvedName = deviceName ??
        (characteristic.device.platformName.isNotEmpty
            ? characteristic.device.platformName
            : 'H2O Smart Bottle');

    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(
        connectionStatus: BottleConnectionStatus.connected,
        isLiveBle: true,
        hasLiveReading: false,
        connectedDeviceName: resolvedName,
        packetCount: 0,
      ),
    );
    HydrationService().updateTelemetry(
      deviceName: resolvedName,
      isConnected: true,
    );

    // Watch hardware connection state changes
    _deviceStateSubscription =
        characteristic.device.connectionState.listen((connState) {
      if (connState == BluetoothConnectionState.disconnected) {
        detachCharacteristic();
      }
    });

    if (enableNotifications) {
      try {
        await characteristic.setNotifyValue(true);
      } catch (e) {
        debugPrint('BluetoothCharacteristic.setNotifyValue notice: $e');
      }
    }

    _characteristicSubscription = characteristic.onValueReceived.listen(
      (bytes) => processIncomingBytes(
        bytes,
        endian: endian,
        isFloat32Weight: useFloat32,
      ),
      onError: (Object error, StackTrace stack) {
        state = AsyncError(error, stack);
      },
      onDone: () {
        detachCharacteristic();
      },
    );

    // Perform an initial read so the latest cached load-cell value appears immediately.
    if (characteristic.properties.read) {
      try {
        final initialBytes = await characteristic.read();
        if (initialBytes.isNotEmpty) {
          processIncomingBytes(
            initialBytes,
            endian: endian,
            isFloat32Weight: useFloat32,
          );
        }
      } catch (e) {
        debugPrint('Initial characteristic.read notice: $e');
      }
    }

    if (intakeCharacteristic != null) {
      try {
        if (enableNotifications) {
          await intakeCharacteristic.setNotifyValue(true);
        }
        _intakeSubscription = intakeCharacteristic.onValueReceived.listen(
          (bytes) => _processIntakeBytes(bytes, endian: endian),
          onError: (_) {},
        );
      } catch (e) {
        debugPrint('Intake characteristic attach notice: $e');
      }
    }
  }

  /// Subscribes directly to any byte stream (ideal for testing, mocks, or simulated hardware).
  void subscribeToByteStream(
    Stream<List<int>> byteStream, {
    Endian endian = Endian.little,
  }) {
    _cleanupSubscriptions();

    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(connectionStatus: BottleConnectionStatus.connected),
    );

    _characteristicSubscription = byteStream.listen(
      (bytes) => processIncomingBytes(bytes, endian: endian),
      onError: (Object error, StackTrace stack) {
        state = AsyncError(error, stack);
      },
      onDone: () {
        detachCharacteristic();
      },
    );
  }

  /// Detaches the current characteristic and sets connectionStatus to disconnected.
  Future<void> detachCharacteristic() async {
    _cleanupSubscriptions();

    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(
        connectionStatus: BottleConnectionStatus.disconnected,
        isLiveBle: false,
        isBatteryCharging: false,
      ),
    );
    HydrationService().updateTelemetry(isConnected: false, isCharging: false);
  }

  /// Disconnects the currently paired BLE peripheral if active.
  Future<void> disconnectDevice() async {
    final device = _activeDevice;
    await detachCharacteristic();
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }
  }

  // === BLE Hardware Scale Commands ===

  Future<bool> _writeScaleCommand(String asciiCmd, {List<int>? smartCmd}) async {
    final cmdChar = _commandCharacteristic;
    if (cmdChar == null || !(state.value?.connectionStatus.isConnected ?? false)) {
      return false;
    }
    try {
      final isSmartBottleCmd = cmdChar.uuid == BottleBleUuids.smartBottleCommandChar;
      final payload = isSmartBottleCmd
          ? (smartCmd ?? asciiCmd.codeUnits)
          : utf8.encode(asciiCmd);
      final withoutResponse =
          !cmdChar.properties.write && cmdChar.properties.writeWithoutResponse;
      await cmdChar.write(payload, withoutResponse: withoutResponse);
      return true;
    } catch (e) {
      debugPrint('Failed to send BLE command ($asciiCmd): $e');
      return false;
    }
  }

  /// Zeroes the load cell with nothing on it (`t` command / `0x01`).
  Future<bool> tareScale() => _writeScaleCommand('t', smartCmd: const [0x01]);

  /// Records current weight on load cell as the empty bottle tare (`e` command).
  Future<bool> setEmptyBottle() => _writeScaleCommand('e');

  /// Calibrates the load cell using a known reference weight in grams (`c <g>` / `0x02`).
  Future<bool> calibrateReferenceWeight(double grams) async {
    if (!grams.isFinite || grams <= 0) return false;
    final smartBytes = ByteData(5)
      ..setUint8(0, 0x02)
      ..setFloat32(1, grams, Endian.little);
    return _writeScaleCommand(
      'c ${grams.toStringAsFixed(1)}',
      smartCmd: smartBytes.buffer.asUint8List(),
    );
  }

  /// Updates the bottle capacity in mL on firmware (`m <ml>`) and app state.
  Future<bool> setBottleCapacityMl(int capacityMl) async {
    if (capacityMl <= 0) return false;
    final ok = await _writeScaleCommand('m $capacityMl');
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(current.copyWith(totalCapacityMl: capacityMl));
    HydrationService().updateTelemetry(capacity: capacityMl);
    return ok;
  }

  // === Manual & Mock State Mutators ===

  /// Sets the state to scanning.
  void setScanning() {
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(connectionStatus: BottleConnectionStatus.scanning),
    );
  }

  /// Sets connection status to connected with optional battery level and current volume.
  void setConnected({int? battery, int? currentVolume}) {
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(
        connectionStatus: BottleConnectionStatus.connected,
        batteryPercent: battery ?? current.batteryPercent,
        currentVolumeMl: currentVolume ?? current.currentVolumeMl,
      ),
    );
  }

  /// Manually simulates or records a consumed sip.
  void recordManualSip(int amountMl) {
    if (amountMl <= 0) return;
    final current = state.value ?? const WaterBottleState();
    final newVolume = (current.currentVolumeMl - amountMl).clamp(0, current.totalCapacityMl);

    state = AsyncData(
      current.copyWith(
        currentVolumeMl: newVolume,
        lastSipAmount: amountMl,
        todayTotalConsumedMl: current.todayTotalConsumedMl + amountMl,
        lastSipTimestamp: DateTime.now(),
      ),
    );
  }

  /// Refills the water bottle to maximum capacity.
  void refillBottle([int? capacityMl]) {
    final current = state.value ?? const WaterBottleState();
    final cap = capacityMl ?? current.totalCapacityMl;
    state = AsyncData(
      current.copyWith(
        currentVolumeMl: cap,
        totalCapacityMl: cap,
      ),
    );
  }

  /// Resets today's accumulated consumption to zero.
  void resetDailyTotal() {
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(todayTotalConsumedMl: 0, lastSipAmount: 0),
    );
  }

  /// Updates the personalized daily hydration target in milliliters.
  void setDailyTarget(int targetMl) {
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(
      current.copyWith(dailyTargetMl: targetMl.clamp(1000, 5000)),
    );
  }
}

/// Global provider for [WaterBottleNotifier] holding [WaterBottleState].
final waterBottleProvider =
    AsyncNotifierProvider<WaterBottleNotifier, WaterBottleState>(
  WaterBottleNotifier.new,
);

/// Convenience provider exposing only the current fluid volume in mL.
final currentVolumeProvider = Provider<int>((ref) {
  final bottleState = ref.watch(waterBottleProvider).value;
  return bottleState?.currentVolumeMl ?? 1000;
});

/// Convenience provider exposing today's total consumed volume in mL.
final todayConsumedProvider = Provider<int>((ref) {
  final bottleState = ref.watch(waterBottleProvider).value;
  return bottleState?.todayTotalConsumedMl ?? 0;
});

/// Convenience provider exposing the last recorded sip amount in mL.
final lastSipAmountProvider = Provider<int>((ref) {
  final bottleState = ref.watch(waterBottleProvider).value;
  return bottleState?.lastSipAmount ?? 0;
});

/// Convenience provider exposing the connection status of the bottle.
final bottleConnectionStatusProvider = Provider<BottleConnectionStatus>((ref) {
  final bottleState = ref.watch(waterBottleProvider).value;
  return bottleState?.connectionStatus ?? BottleConnectionStatus.disconnected;
});
