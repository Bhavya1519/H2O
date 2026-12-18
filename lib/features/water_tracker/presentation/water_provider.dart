import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/esp_firmware_image.dart';
import '../../dashboard/data/hydration_service.dart';

/// Known BLE service & characteristic UUIDs across ESP32 H2O firmware variants
/// and standard Bluetooth SIG profiles.
class BottleBleUuids {
  BottleBleUuids._();

  // H20Hardware (`h2o_scale`) GATT profile
  static final Guid scaleService =
      Guid('0000180d-0000-1000-8000-00805f9b34fb');
  static final Guid scaleTelemetryChar =
      Guid('00002a37-0000-1000-8000-00805f9b34fb');
  static final Guid scaleCommandChar =
      Guid('0000ff01-0000-1000-8000-00805f9b34fb');
  static final Guid scaleTempChar =
      Guid('0000ff02-0000-1000-8000-00805f9b34fb');

  // H2O_Smart_Bottle GATT profile
  static final Guid smartBottleService =
      Guid('0000ff10-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleWeightChar =
      Guid('0000ff11-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleIntakeChar =
      Guid('0000ff12-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleCommandChar =
      Guid('0000ff13-0000-1000-8000-00805f9b34fb');
  static final Guid smartBottleTempChar =
      Guid('0000ff14-0000-1000-8000-00805f9b34fb');

  // Standard Bluetooth SIG services
  static final Guid batteryService =
      Guid('0000180f-0000-1000-8000-00805f9b34fb');
  static final Guid batteryLevelChar =
      Guid('00002a19-0000-1000-8000-00805f9b34fb');

  static final Guid deviceInfoService =
      Guid('0000180a-0000-1000-8000-00805f9b34fb');
  static final Guid firmwareRevisionChar =
      Guid('00002a26-0000-1000-8000-00805f9b34fb');

  static final Guid environmentalSensingService =
      Guid('0000181a-0000-1000-8000-00805f9b34fb');
  static final Guid temperatureChar =
      Guid('00002a6e-0000-1000-8000-00805f9b34fb');

  // H20Hardware BLE OTA Service (`0xFF20`)
  static final Guid otaService =
      Guid('0000ff20-0000-1000-8000-00805f9b34fb');
  static final Guid otaControlChar =
      Guid('0000ff21-0000-1000-8000-00805f9b34fb');
  static final Guid otaDataChar =
      Guid('0000ff22-0000-1000-8000-00805f9b34fb');
}

/// Stage of an in-app Bluetooth LE Over-The-Air firmware update.
enum BleOtaStage {
  idle,
  preparing,
  uploading,
  verifying,
  rebooting,
  succeeded,
  failed,
}

extension BleOtaStageExtension on BleOtaStage {
  bool get isInProgress =>
      this == BleOtaStage.preparing ||
      this == BleOtaStage.uploading ||
      this == BleOtaStage.verifying;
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

  /// True only once real battery telemetry has arrived over BLE.
  final bool hasBatteryReading;

  /// True when the bottle battery is actively charging.
  final bool isBatteryCharging;

  /// Live water temperature in °C from BLE, or `null` if unavailable.
  final double? waterTempCelsius;

  /// Firmware revision read from BLE Device Information Service, or `null`.
  final String? firmwareVersion;

  /// Live RSSI signal strength in dBm, or `null` if unavailable.
  final int? rssi;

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

  /// True when connected firmware exposes the `0xFF20` BLE OTA GATT service.
  final bool isOtaSupported;

  /// Current BLE OTA transfer stage.
  final BleOtaStage otaStage;

  /// Normalized BLE OTA upload progress (`0.0` to `1.0`).
  final double otaProgress;

  /// Human-readable status update during or immediately after BLE OTA.
  final String? otaStatusMessage;

  /// Error message if the most recent BLE OTA attempt failed.
  final String? otaError;

  const WaterBottleState({
    this.connectionStatus = BottleConnectionStatus.disconnected,
    this.currentVolumeMl = 1000,
    this.totalCapacityMl = 1000,
    this.batteryPercent = 100,
    this.hasBatteryReading = false,
    this.isBatteryCharging = false,
    this.waterTempCelsius,
    this.firmwareVersion,
    this.rssi,
    this.lastSipAmount = 0,
    this.todayTotalConsumedMl = 0,
    this.dailyTargetMl = 2500,
    this.lastSipTimestamp,
    this.isLiveBle = false,
    this.hasLiveReading = false,
    this.lastReadingTimestamp,
    this.connectedDeviceName,
    this.packetCount = 0,
    this.isOtaSupported = false,
    this.otaStage = BleOtaStage.idle,
    this.otaProgress = 0.0,
    this.otaStatusMessage,
    this.otaError,
  });

  /// True only when an actual BLE connection is active.
  bool get isBleConnected => isLiveBle && connectionStatus.isConnected;

  /// True while a firmware binary is actively being prepared, uploaded, or verified.
  bool get isOtaInProgress => otaStage.isInProgress;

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
    if (!isBleConnected) {
      return 'BLE not connected';
    }
    if (!hasLiveReading || lastReadingTimestamp == null) {
      return 'Waiting for load cell...';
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
    bool? hasBatteryReading,
    bool? isBatteryCharging,
    double? waterTempCelsius,
    bool clearWaterTemp = false,
    String? firmwareVersion,
    bool clearFirmware = false,
    int? rssi,
    bool clearRssi = false,
    int? lastSipAmount,
    int? todayTotalConsumedMl,
    int? dailyTargetMl,
    DateTime? lastSipTimestamp,
    bool? isLiveBle,
    bool? hasLiveReading,
    DateTime? lastReadingTimestamp,
    bool clearLastReadingTimestamp = false,
    String? connectedDeviceName,
    bool clearConnectedDeviceName = false,
    int? packetCount,
    bool? isOtaSupported,
    BleOtaStage? otaStage,
    double? otaProgress,
    String? otaStatusMessage,
    bool clearOtaStatus = false,
    String? otaError,
    bool clearOtaError = false,
  }) {
    return WaterBottleState(
      connectionStatus: connectionStatus ?? this.connectionStatus,
      currentVolumeMl: currentVolumeMl ?? this.currentVolumeMl,
      totalCapacityMl: totalCapacityMl ?? this.totalCapacityMl,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      hasBatteryReading: hasBatteryReading ?? this.hasBatteryReading,
      isBatteryCharging: isBatteryCharging ?? this.isBatteryCharging,
      waterTempCelsius:
          clearWaterTemp ? null : (waterTempCelsius ?? this.waterTempCelsius),
      firmwareVersion:
          clearFirmware ? null : (firmwareVersion ?? this.firmwareVersion),
      rssi: clearRssi ? null : (rssi ?? this.rssi),
      lastSipAmount: lastSipAmount ?? this.lastSipAmount,
      todayTotalConsumedMl: todayTotalConsumedMl ?? this.todayTotalConsumedMl,
      dailyTargetMl: dailyTargetMl ?? this.dailyTargetMl,
      lastSipTimestamp: lastSipTimestamp ?? this.lastSipTimestamp,
      isLiveBle: isLiveBle ?? this.isLiveBle,
      hasLiveReading: hasLiveReading ?? this.hasLiveReading,
      lastReadingTimestamp: clearLastReadingTimestamp
          ? null
          : (lastReadingTimestamp ?? this.lastReadingTimestamp),
      connectedDeviceName: clearConnectedDeviceName
          ? null
          : (connectedDeviceName ?? this.connectedDeviceName),
      packetCount: packetCount ?? this.packetCount,
      isOtaSupported: isOtaSupported ?? this.isOtaSupported,
      otaStage: otaStage ?? this.otaStage,
      otaProgress: otaProgress ?? this.otaProgress,
      otaStatusMessage:
          clearOtaStatus ? null : (otaStatusMessage ?? this.otaStatusMessage),
      otaError: clearOtaError ? null : (otaError ?? this.otaError),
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
          hasBatteryReading == other.hasBatteryReading &&
          isBatteryCharging == other.isBatteryCharging &&
          waterTempCelsius == other.waterTempCelsius &&
          firmwareVersion == other.firmwareVersion &&
          rssi == other.rssi &&
          lastSipAmount == other.lastSipAmount &&
          todayTotalConsumedMl == other.todayTotalConsumedMl &&
          dailyTargetMl == other.dailyTargetMl &&
          lastSipTimestamp == other.lastSipTimestamp &&
          isLiveBle == other.isLiveBle &&
          hasLiveReading == other.hasLiveReading &&
          lastReadingTimestamp == other.lastReadingTimestamp &&
          connectedDeviceName == other.connectedDeviceName &&
          packetCount == other.packetCount &&
          isOtaSupported == other.isOtaSupported &&
          otaStage == other.otaStage &&
          otaProgress == other.otaProgress &&
          otaStatusMessage == other.otaStatusMessage &&
          otaError == other.otaError;

  @override
  int get hashCode => Object.hashAll([
        connectionStatus,
        currentVolumeMl,
        totalCapacityMl,
        batteryPercent,
        hasBatteryReading,
        isBatteryCharging,
        waterTempCelsius,
        firmwareVersion,
        rssi,
        lastSipAmount,
        todayTotalConsumedMl,
        dailyTargetMl,
        lastSipTimestamp,
        isLiveBle,
        hasLiveReading,
        lastReadingTimestamp,
        connectedDeviceName,
        packetCount,
        isOtaSupported,
        otaStage,
        otaProgress,
        otaStatusMessage,
        otaError,
      ]);

  @override
  String toString() =>
      'WaterBottleState(status: ${connectionStatus.name}, ble: $isLiveBle, volume: $currentVolumeMl/$totalCapacityMl mL, battery: ${hasBatteryReading ? "$batteryPercent%" : "--"}${isBatteryCharging ? " (charging)" : ""}, temp: ${waterTempCelsius ?? "--"}, lastSip: $lastSipAmount mL, todayTotal: $todayTotalConsumedMl/$dailyTargetMl mL)';
}

/// Robust [AsyncNotifier] managing the smart water bottle BLE subscription,
/// raw byte stream decoding, and automatic sip detection.
class WaterBottleNotifier extends AsyncNotifier<WaterBottleState> {
  StreamSubscription<List<int>>? _characteristicSubscription;
  StreamSubscription<List<int>>? _intakeSubscription;
  StreamSubscription<List<int>>? _batterySubscription;
  StreamSubscription<List<int>>? _tempSubscription;
  StreamSubscription<List<int>>? _otaCtrlSubscription;
  StreamSubscription<BluetoothConnectionState>? _deviceStateSubscription;
  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothCharacteristic? _otaControlCharacteristic;
  BluetoothCharacteristic? _otaDataCharacteristic;
  BluetoothDevice? _activeDevice;
  Completer<int>? _otaPendingAck;
  int? _otaExpectedCmd;
  bool _otaAbortedByDisconnect = false;
  bool _isBaselineEstablished = false;
  int? _sipReferenceVolumeMl;

  /// Minimum volume drop in mL to qualify as an intentional sip (filters sensor noise/drift).
  static const int minSipThresholdMl = 20;

  static const String defaultFirmwareAssetPath =
      'assets/firmware/h2o_scale.bin';
  static const int _otaCmdBegin = 0x01;
  static const int _otaCmdCommit = 0x02;
  static const int _otaCmdAbort = 0x03;
  static const int _otaEvtProgress = 0x04;

  bool get canSendCommands =>
      _commandCharacteristic != null &&
      (state.value?.isBleConnected ?? false);

  bool get canPerformBleOta =>
      _otaControlCharacteristic != null &&
      _otaDataCharacteristic != null &&
      (state.value?.isBleConnected ?? false);

  @override
  FutureOr<WaterBottleState> build() {
    ref.onDispose(() {
      _cleanupSubscriptions();
    });

    final hs = HydrationService();
    if (hs.isInitialized) {
      return WaterBottleState(
        totalCapacityMl: hs.bottleCapacityMl,
        todayTotalConsumedMl: hs.currentIntakeMl,
        dailyTargetMl: hs.targetGoalMl,
      );
    }
    return const WaterBottleState();
  }

  /// Cancels active subscriptions and resets baseline flags.
  void _cleanupSubscriptions() {
    _characteristicSubscription?.cancel();
    _characteristicSubscription = null;
    _intakeSubscription?.cancel();
    _intakeSubscription = null;
    _batterySubscription?.cancel();
    _batterySubscription = null;
    _tempSubscription?.cancel();
    _tempSubscription = null;
    _otaCtrlSubscription?.cancel();
    _otaCtrlSubscription = null;
    _deviceStateSubscription?.cancel();
    _deviceStateSubscription = null;
    _commandCharacteristic = null;
    _otaControlCharacteristic = null;
    _otaDataCharacteristic = null;
    _activeDevice = null;
    _otaAbortedByDisconnect = true;
    final pendingAck = _otaPendingAck;
    if (pendingAck != null && !pendingAck.isCompleted) {
      pendingAck.completeError(
        StateError('Bluetooth connection closed before OTA finished.'),
      );
    }
    _otaPendingAck = null;
    _otaExpectedCmd = null;
    _isBaselineEstablished = false;
    _sipReferenceVolumeMl = null;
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

  /// Decodes optional temperature from extended telemetry packet (bytes 3..4 sint16 * 0.1 °C).
  static double? decodeInlineTempFromBytes(
    List<int> bytes, {
    Endian endian = Endian.little,
  }) {
    if (bytes.length < 5) return null;
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    final raw = byteData.getInt16(3, endian);
    final celsius = raw / 10.0;
    if (!celsius.isFinite || celsius < -10.0 || celsius > 100.0) return null;
    return celsius;
  }

  /// Decodes a dedicated temperature characteristic (`0x2A6E` sint16 * 0.01 °C,
  /// or `0xFF02`/`0xFF14` float32 °C).
  static double? decodeTemperatureCharacteristicBytes(
    List<int> bytes, {
    bool isStandardSigTemp = false,
    Endian endian = Endian.little,
  }) {
    if (bytes.length < 2) return null;
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    double celsius;
    if (!isStandardSigTemp && bytes.length >= 4) {
      celsius = byteData.getFloat32(0, endian);
    } else {
      celsius = byteData.getInt16(0, endian) / 100.0;
    }
    if (!celsius.isFinite || celsius < -10.0 || celsius > 100.0) return null;
    return celsius;
  }

  // === Packet Processing & Sip Detection ===

  void _applyVolumeReading(
    int newVolume, {
    int? optionalBattery,
    bool? optionalCharging,
    double? optionalTemp,
  }) {
    final current = state.value ?? const WaterBottleState();
    final now = DateTime.now();
    final nextBattery = optionalBattery ?? current.batteryPercent;
    final nextHasBattery = optionalBattery != null || current.hasBatteryReading;
    final nextTemp = optionalTemp ?? current.waterTempCelsius;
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
      _sipReferenceVolumeMl = newVolume;
      state = AsyncData(
        current.copyWith(
          currentVolumeMl: newVolume,
          batteryPercent: nextBattery,
          hasBatteryReading: nextHasBattery,
          isBatteryCharging: nextCharging,
          waterTempCelsius: nextTemp,
          hasLiveReading: true,
          lastReadingTimestamp: now,
          packetCount: nextCount,
        ),
      );
      HydrationService().updateTelemetry(
        currentWaterMl: newVolume,
        battery: optionalBattery ?? (nextHasBattery ? nextBattery : null),
        isCharging: nextCharging,
        waterTemp: nextTemp,
        isConnected: current.connectionStatus.isConnected,
      );
      return;
    }

    final prevVolume = current.currentVolumeMl;
    final refVolume = _sipReferenceVolumeMl ?? prevVolume;
    int nextLastSip = current.lastSipAmount;
    int nextTodayTotal = current.todayTotalConsumedMl;
    DateTime? nextTimestamp = current.lastSipTimestamp;
    int detectedDrop = 0;

    if (newVolume > prevVolume) {
      // Bottle weight/volume increased (refill or sensor recovery); raise the
      // sip anchor when it exceeds the tracked peak so subsequent drops count.
      if (newVolume > refVolume) {
        _sipReferenceVolumeMl = newVolume;
      }
    } else if (newVolume < refVolume) {
      // Accumulate smoothed ESP32 load-cell decreases against the peak anchor
      // so gradual < 20 mL steps still trigger a verified sip once >= 20 mL.
      final cumulativeDrop = refVolume - newVolume;
      if (cumulativeDrop >= minSipThresholdMl) {
        detectedDrop = cumulativeDrop;
        nextLastSip = cumulativeDrop;
        nextTodayTotal += cumulativeDrop;
        nextTimestamp = now;
        _sipReferenceVolumeMl = newVolume;
      }
    }

    state = AsyncData(
      current.copyWith(
        currentVolumeMl: newVolume,
        batteryPercent: nextBattery,
        hasBatteryReading: nextHasBattery,
        isBatteryCharging: nextCharging,
        waterTempCelsius: nextTemp,
        lastSipAmount: nextLastSip,
        todayTotalConsumedMl: nextTodayTotal,
        lastSipTimestamp: nextTimestamp,
        hasLiveReading: true,
        lastReadingTimestamp: now,
        packetCount: nextCount,
      ),
    );

    if (detectedDrop > 0) {
      HydrationService().recordBleSip(detectedDrop, at: now);
    }
    HydrationService().updateTelemetry(
      currentWaterMl: newVolume,
      battery: optionalBattery ?? (nextHasBattery ? nextBattery : null),
      isCharging: nextCharging,
      waterTemp: nextTemp,
      isConnected: current.connectionStatus.isConnected,
    );
  }

  /// Parses incoming raw bytes, computes volume differences, and detects sips.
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
    final optionalTemp = decodeInlineTempFromBytes(bytes, endian: endian);
    _applyVolumeReading(
      newVolume,
      optionalBattery: optionalBattery,
      optionalCharging: optionalCharging,
      optionalTemp: optionalTemp,
    );
  }

  void _processIntakeBytes(List<int> bytes, {Endian endian = Endian.little}) {
    if (bytes.length < 8) return;
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    final consumedMl = byteData.getUint32(0, endian);
    final goalMl = byteData.getUint32(4, endian);
    final current = state.value ?? const WaterBottleState();
    final hydration = HydrationService();
    final existingIntake = hydration.isInitialized
        ? hydration.currentIntakeMl
        : current.todayTotalConsumedMl;

    // Never allow a 0-valued firmware intake packet (e.g. uninitialized or
    // stateless ESP32 counter) to overwrite app-detected/logged hydration intake.
    final resolvedConsumedMl =
        consumedMl > 0 &&
            consumedMl >= existingIntake &&
            consumedMl >= current.todayTotalConsumedMl
        ? consumedMl
        : null;

    state = AsyncData(
      current.copyWith(
        todayTotalConsumedMl:
            resolvedConsumedMl ?? current.todayTotalConsumedMl,
        dailyTargetMl: goalMl > 0 ? goalMl : current.dailyTargetMl,
      ),
    );
    if (resolvedConsumedMl != null) {
      hydration.updateTelemetry(currentIntakeMl: resolvedConsumedMl);
    }
  }

  void _applyBatteryLevel(int level, {bool? isCharging}) {
    final clamped = level.clamp(0, 100);
    final current = state.value ?? const WaterBottleState();
    final bool nextCharging;
    if (isCharging != null) {
      nextCharging = isCharging;
    } else if (current.hasBatteryReading) {
      if (clamped > current.batteryPercent) {
        nextCharging = true;
      } else if (clamped < current.batteryPercent) {
        nextCharging = false;
      } else {
        nextCharging = current.isBatteryCharging;
      }
    } else {
      nextCharging = current.isBatteryCharging;
    }

    state = AsyncData(
      current.copyWith(
        batteryPercent: clamped,
        hasBatteryReading: true,
        isBatteryCharging: nextCharging,
      ),
    );
    HydrationService().updateTelemetry(
      battery: clamped,
      isCharging: nextCharging,
    );
  }

  void _applyWaterTemperature(double celsius) {
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(current.copyWith(waterTempCelsius: celsius));
    HydrationService().updateTelemetry(waterTemp: celsius);
  }

  // === BLE Characteristic Subscription ===

  /// Subscribes to the characteristic notification stream from a [BluetoothCharacteristic]
  /// and optional Battery, Firmware, and Temperature characteristics.
  Future<void> attachCharacteristic(
    BluetoothCharacteristic characteristic, {
    Endian endian = Endian.little,
    bool enableNotifications = true,
    BluetoothCharacteristic? commandCharacteristic,
    BluetoothCharacteristic? intakeCharacteristic,
    BluetoothCharacteristic? batteryCharacteristic,
    BluetoothCharacteristic? firmwareCharacteristic,
    BluetoothCharacteristic? temperatureCharacteristic,
    BluetoothCharacteristic? otaControlCharacteristic,
    BluetoothCharacteristic? otaDataCharacteristic,
    String? deviceName,
    int? rssi,
    bool? isFloat32Weight,
  }) async {
    final previousDevice = _activeDevice;
    _cleanupSubscriptions();
    if (previousDevice != null &&
        previousDevice.remoteId != characteristic.device.remoteId) {
      try {
        await previousDevice.disconnect();
      } catch (_) {}
    }
    _activeDevice = characteristic.device;
    _commandCharacteristic = commandCharacteristic;
    _otaControlCharacteristic = otaControlCharacteristic;
    _otaDataCharacteristic = otaDataCharacteristic;
    _otaAbortedByDisconnect = false;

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
        hasBatteryReading: false,
        isBatteryCharging: false,
        clearWaterTemp: true,
        clearFirmware: true,
        rssi: rssi,
        connectedDeviceName: resolvedName,
        packetCount: 0,
        isOtaSupported:
            otaControlCharacteristic != null && otaDataCharacteristic != null,
        otaStage: BleOtaStage.idle,
        otaProgress: 0.0,
        clearOtaStatus: true,
        clearOtaError: true,
      ),
    );
    HydrationService().updateTelemetry(
      deviceName: resolvedName,
      deviceId: characteristic.device.remoteId.str,
      rssi: rssi,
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

    if (batteryCharacteristic != null) {
      try {
        if (batteryCharacteristic.properties.read) {
          final b = await batteryCharacteristic.read();
          if (b.isNotEmpty) {
            final isCharging = b.length >= 2 ? (b[1] & 0x01) != 0 : null;
            _applyBatteryLevel(b.first, isCharging: isCharging);
          }
        }
        if (enableNotifications && batteryCharacteristic.properties.notify) {
          await batteryCharacteristic.setNotifyValue(true);
          _batterySubscription = batteryCharacteristic.onValueReceived.listen(
            (b) {
              if (b.isNotEmpty) {
                final isCharging = b.length >= 2 ? (b[1] & 0x01) != 0 : null;
                _applyBatteryLevel(b.first, isCharging: isCharging);
              }
            },
            onError: (_) {},
          );
        }
      } catch (e) {
        debugPrint('Battery characteristic notice: $e');
      }
    }

    if (firmwareCharacteristic != null && firmwareCharacteristic.properties.read) {
      try {
        final fwBytes = await firmwareCharacteristic.read();
        final fw = utf8.decode(fwBytes, allowMalformed: true).trim();
        if (fw.isNotEmpty) {
          final latest = state.value ?? const WaterBottleState();
          state = AsyncData(latest.copyWith(firmwareVersion: fw));
          HydrationService().updateTelemetry(firmware: fw);
        }
      } catch (e) {
        debugPrint('Firmware characteristic notice: $e');
      }
    }

    if (temperatureCharacteristic != null) {
      final isSigTemp =
          temperatureCharacteristic.uuid == BottleBleUuids.temperatureChar;
      try {
        if (temperatureCharacteristic.properties.read) {
          final tBytes = await temperatureCharacteristic.read();
          final temp = decodeTemperatureCharacteristicBytes(
            tBytes,
            isStandardSigTemp: isSigTemp,
            endian: endian,
          );
          if (temp != null) _applyWaterTemperature(temp);
        }
        if (enableNotifications && temperatureCharacteristic.properties.notify) {
          await temperatureCharacteristic.setNotifyValue(true);
          _tempSubscription = temperatureCharacteristic.onValueReceived.listen(
            (tBytes) {
              final temp = decodeTemperatureCharacteristicBytes(
                tBytes,
                isStandardSigTemp: isSigTemp,
                endian: endian,
              );
              if (temp != null) _applyWaterTemperature(temp);
            },
            onError: (_) {},
          );
        }
      } catch (e) {
        debugPrint('Temperature characteristic notice: $e');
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

  /// Detaches the current characteristic and clears live BLE telemetry.
  Future<void> detachCharacteristic() async {
    final current = state.value ?? const WaterBottleState();
    final wasRebootingOta = current.otaStage == BleOtaStage.rebooting;
    final wasOtaInProgress = current.isOtaInProgress;
    _cleanupSubscriptions();

    state = AsyncData(
      current.copyWith(
        connectionStatus: BottleConnectionStatus.disconnected,
        isLiveBle: false,
        hasLiveReading: false,
        hasBatteryReading: false,
        isBatteryCharging: false,
        clearWaterTemp: true,
        clearFirmware: true,
        clearRssi: true,
        clearLastReadingTimestamp: true,
        clearConnectedDeviceName: true,
        packetCount: 0,
        isOtaSupported: false,
        otaStage: wasRebootingOta
            ? BleOtaStage.succeeded
            : (wasOtaInProgress ? BleOtaStage.failed : BleOtaStage.idle),
        otaProgress: wasRebootingOta ? 1.0 : 0.0,
        otaStatusMessage: wasRebootingOta
            ? 'Firmware updated! Reconnect bottle when ready.'
            : null,
        clearOtaStatus: !wasRebootingOta,
        otaError: wasOtaInProgress
            ? 'Bluetooth connection lost during firmware transfer.'
            : null,
        clearOtaError: !wasOtaInProgress,
      ),
    );
    HydrationService().clearLiveBleTelemetry();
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
    if (cmdChar == null || !(state.value?.isBleConnected ?? false)) {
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

  void _resetSipBaseline() {
    _isBaselineEstablished = false;
    _sipReferenceVolumeMl = null;
  }

  /// Zeroes the load cell with nothing on it (`t` command / `0x01`).
  Future<bool> tareScale() async {
    final ok = await _writeScaleCommand('t', smartCmd: const [0x01]);
    if (ok) _resetSipBaseline();
    return ok;
  }

  /// Records current weight on load cell as the empty bottle tare (`e` command).
  Future<bool> setEmptyBottle() async {
    final ok = await _writeScaleCommand('e');
    if (ok) _resetSipBaseline();
    return ok;
  }

  /// Calibrates the load cell using a known reference weight in grams (`c <g>` / `0x02`).
  Future<bool> calibrateReferenceWeight(double grams) async {
    if (!grams.isFinite || grams <= 0) return false;
    final smartBytes = ByteData(5)
      ..setUint8(0, 0x02)
      ..setFloat32(1, grams, Endian.little);
    final ok = await _writeScaleCommand(
      'c ${grams.toStringAsFixed(1)}',
      smartCmd: smartBytes.buffer.asUint8List(),
    );
    if (ok) _resetSipBaseline();
    return ok;
  }

  /// Updates the bottle capacity in mL on firmware (`m <ml>`) and app state.
  Future<bool> setBottleCapacityMl(int capacityMl) async {
    if (capacityMl <= 0) return false;
    final ok = await _writeScaleCommand('m $capacityMl');
    final current = state.value ?? const WaterBottleState();
    state = AsyncData(current.copyWith(totalCapacityMl: capacityMl));
    HydrationService().setBottleCapacity(capacityMl);
    return ok;
  }

  /// Triggers an LED glow reminder pulse on the bottle if connected.
  Future<bool> sendReminderGlow() =>
      _writeScaleCommand('g', smartCmd: const [0x03]);

  /// Syncs the reminder cadence in minutes to bottle firmware if connected.
  Future<bool> syncReminderInterval(int minutes) =>
      _writeScaleCommand('r $minutes');

  // === BLE Over-The-Air Firmware Update ===

  static String _otaStatusLabel(int statusCode) {
    switch (statusCode) {
      case 0x01:
        return 'Bottle rejected invalid OTA command.';
      case 0x02:
        return 'Bottle OTA state mismatch.';
      case 0x03:
        return 'Firmware binary size does not fit partition or mismatched.';
      case 0x04:
        return 'Firmware CRC32 checksum mismatch on bottle.';
      case 0x05:
        return 'ESP32 flash write or partition validation failed.';
      default:
        return 'Unknown OTA status code (0x${statusCode.toRadixString(16)}).';
    }
  }

  void _updateOtaState({
    BleOtaStage? stage,
    double? progress,
    String? statusMessage,
    bool clearStatus = false,
    String? error,
    bool clearError = false,
  }) {
    final latest = state.value ?? const WaterBottleState();
    state = AsyncData(
      latest.copyWith(
        otaStage: stage,
        otaProgress: progress,
        otaStatusMessage: statusMessage,
        clearOtaStatus: clearStatus,
        otaError: error,
        clearOtaError: clearError,
      ),
    );
  }

  Future<int> _sendOtaControlAndAwaitAck(
    BluetoothCharacteristic otaControl,
    List<int> commandBytes, {
    required int expectedCmd,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final completer = Completer<int>();
    _otaExpectedCmd = expectedCmd;
    _otaPendingAck = completer;
    try {
      await otaControl.write(commandBytes, withoutResponse: false);
      return await completer.future.timeout(timeout);
    } finally {
      if (identical(_otaPendingAck, completer)) {
        _otaPendingAck = null;
        _otaExpectedCmd = null;
      }
    }
  }

  /// Streams a firmware `.bin` over BLE GATT (`0xFF20`) using the connected
  /// `H20Hardware` dual-OTA partition receiver, verifies CRC32, and reboots.
  Future<bool> performBleOtaUpdate({
    Uint8List? firmwareBytes,
    String assetPath = defaultFirmwareAssetPath,
  }) async {
    final current = state.value ?? const WaterBottleState();
    if (current.isOtaInProgress) {
      return false;
    }

    final otaControl = _otaControlCharacteristic;
    final otaData = _otaDataCharacteristic;
    final device = _activeDevice;
    if (otaControl == null ||
        otaData == null ||
        device == null ||
        !current.isBleConnected) {
      _updateOtaState(
        stage: BleOtaStage.failed,
        progress: 0.0,
        clearStatus: true,
        error: otaControl == null || otaData == null
            ? 'Connected firmware does not expose BLE OTA service (0xFF20).'
            : 'Bottle is not connected over Bluetooth.',
      );
      return false;
    }

    _otaAbortedByDisconnect = false;
    _updateOtaState(
      stage: BleOtaStage.preparing,
      progress: 0.0,
      statusMessage: 'Validating firmware image...',
      clearError: true,
    );

    EspFirmwareImage image;
    try {
      final rawBytes = firmwareBytes ??
          (await rootBundle.load(assetPath)).buffer.asUint8List();
      image = EspFirmwareImage.parse(rawBytes);
    } catch (e) {
      _updateOtaState(
        stage: BleOtaStage.failed,
        progress: 0.0,
        clearStatus: true,
        error: 'Unable to load firmware binary: $e',
      );
      return false;
    }

    try {
      await _otaCtrlSubscription?.cancel();
      _otaCtrlSubscription = otaControl.onValueReceived.listen(
        (frame) {
          if (frame.length < 10) return;
          final evt = frame[0];
          final status = frame[1];
          final bd = ByteData.sublistView(Uint8List.fromList(frame));
          final bytesRx = bd.getUint32(2, Endian.little);
          final totalSz = bd.getUint32(6, Endian.little);

          if (evt == _otaEvtProgress && status == 0 && totalSz > 0) {
            final latest = state.value;
            if (latest != null && latest.otaStage == BleOtaStage.uploading) {
              final ratio = (bytesRx / totalSz).clamp(0.0, 1.0);
              if (ratio > latest.otaProgress) {
                _updateOtaState(
                  progress: ratio,
                  statusMessage:
                      'Flashing v${image.version} (${(ratio * 100).round()}%)...',
                );
              }
            }
            return;
          }

          final pending = _otaPendingAck;
          if (pending != null && !pending.isCompleted) {
            if (status != 0 || evt == _otaExpectedCmd) {
              pending.complete(status);
            }
          }
        },
        onError: (Object error) {
          final pending = _otaPendingAck;
          if (pending != null && !pending.isCompleted) {
            pending.completeError(error);
          }
        },
      );
      if (otaControl.properties.notify) {
        await otaControl.setNotifyValue(true);
      }

      var mtu = 185;
      try {
        final currentMtu = device.mtuNow;
        if (currentMtu > 23) mtu = currentMtu;
      } catch (_) {}
      try {
        final negotiated = await device.requestMtu(512, predelay: 0.05);
        if (negotiated > 23) mtu = negotiated;
      } catch (_) {}
      final chunkSize = (mtu - 3).clamp(20, 480);

      final beginPayload = ByteData(9)
        ..setUint8(0, _otaCmdBegin)
        ..setUint32(1, image.sizeBytes, Endian.little)
        ..setUint32(5, image.crc32, Endian.little);

      _updateOtaState(
        stage: BleOtaStage.preparing,
        statusMessage: 'Preparing OTA partition for v${image.version}...',
      );

      final beginStatus = await _sendOtaControlAndAwaitAck(
        otaControl,
        beginPayload.buffer.asUint8List(),
        expectedCmd: _otaCmdBegin,
      );
      if (beginStatus != 0) {
        throw StateError(_otaStatusLabel(beginStatus));
      }

      _updateOtaState(
        stage: BleOtaStage.uploading,
        progress: 0.0,
        statusMessage: 'Transferring v${image.version} over Bluetooth...',
      );

      final canWriteNoRsp = otaData.properties.writeWithoutResponse;
      final totalBytes = image.sizeBytes;
      var lastUiPercent = -1;
      var chunkIndex = 0;

      for (var offset = 0; offset < totalBytes; offset += chunkSize) {
        if (_otaAbortedByDisconnect) {
          throw StateError('Bluetooth connection lost during firmware transfer.');
        }
        final end = math.min(offset + chunkSize, totalBytes);
        final chunk = Uint8List.sublistView(image.bytes, offset, end);
        // Periodic Write-With-Response pacing prevents NimBLE mbuf exhaustion.
        final useAck =
            !canWriteNoRsp || (chunkIndex % 12 == 11) || end == totalBytes;
        await otaData.write(chunk, withoutResponse: !useAck);
        chunkIndex++;

        final pct = ((end * 100) / totalBytes).floor();
        if (pct != lastUiPercent && (pct - lastUiPercent >= 2 || end == totalBytes)) {
          lastUiPercent = pct;
          final ratio = (end / totalBytes).clamp(0.0, 1.0);
          _updateOtaState(
            stage: BleOtaStage.uploading,
            progress: ratio,
            statusMessage: 'Uploading v${image.version} ($pct%)...',
          );
        }
      }

      _updateOtaState(
        stage: BleOtaStage.verifying,
        progress: 1.0,
        statusMessage: 'Verifying checksum & switching boot slot...',
      );

      final commitStatus = await _sendOtaControlAndAwaitAck(
        otaControl,
        const [_otaCmdCommit],
        expectedCmd: _otaCmdCommit,
        timeout: const Duration(seconds: 20),
      );
      if (commitStatus != 0) {
        throw StateError(_otaStatusLabel(commitStatus));
      }

      _updateOtaState(
        stage: BleOtaStage.rebooting,
        progress: 1.0,
        statusMessage: 'Verified! Bottle is rebooting into v${image.version}...',
        clearError: true,
      );
      return true;
    } catch (e) {
      if (!_otaAbortedByDisconnect &&
          identical(_otaControlCharacteristic, otaControl)) {
        try {
          await otaControl.write(
            const [_otaCmdAbort],
            withoutResponse: false,
          );
        } catch (_) {}
      }
      _updateOtaState(
        stage: BleOtaStage.failed,
        progress: 0.0,
        clearStatus: true,
        error: e.toString().replaceFirst('Bad state: ', ''),
      );
      return false;
    }
  }

  // === Manual & Sync Mutators ===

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
        hasBatteryReading: battery != null || current.hasBatteryReading,
        currentVolumeMl: currentVolume ?? current.currentVolumeMl,
      ),
    );
  }

  /// Manually records a consumed sip (keeps live BLE load-cell volume intact when live BLE is active).
  void recordManualSip(int amountMl) {
    if (amountMl <= 0) return;
    final current = state.value ?? const WaterBottleState();
    final nextVolume = current.isBleConnected
        ? current.currentVolumeMl
        : (current.currentVolumeMl - amountMl)
            .clamp(0, current.totalCapacityMl);

    state = AsyncData(
      current.copyWith(
        currentVolumeMl: nextVolume,
        lastSipAmount: amountMl,
        todayTotalConsumedMl: current.todayTotalConsumedMl + amountMl,
        lastSipTimestamp: DateTime.now(),
      ),
    );
  }

  /// Subtracts a removed sip entry from today's total without mutating BLE hardware reading.
  void removeLoggedIntake(int amountMl) {
    if (amountMl <= 0) return;
    final current = state.value ?? const WaterBottleState();
    final nextTotal =
        (current.todayTotalConsumedMl - amountMl).clamp(0, 10000);
    state = AsyncData(
      current.copyWith(todayTotalConsumedMl: nextTotal),
    );
  }

  /// Refills the water bottle to maximum capacity (local tracking).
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
      current.copyWith(dailyTargetMl: targetMl.clamp(1000, 6000)),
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
