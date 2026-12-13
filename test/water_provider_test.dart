import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/features/ble/presentation/ble_scan_screen.dart';
import 'package:my_flutter_app/features/dashboard/data/hydration_service.dart';
import 'package:my_flutter_app/features/water_tracker/presentation/water_provider.dart';

class _FakeCharacteristicProperties implements CharacteristicProperties {
  @override
  final bool read;
  @override
  final bool notify;
  @override
  final bool write;

  const _FakeCharacteristicProperties({
    this.read = false,
    this.notify = false,
    this.write = false,
  });

  @override
  bool get writeWithoutResponse => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

class _FakeBluetoothDevice implements BluetoothDevice {
  @override
  final DeviceIdentifier remoteId;
  @override
  final String platformName;
  final StreamController<BluetoothConnectionState> stateController =
      StreamController<BluetoothConnectionState>.broadcast();

  _FakeBluetoothDevice({
    required this.remoteId,
    this.platformName = 'H2O-Bottle',
  });

  @override
  Stream<BluetoothConnectionState> get connectionState =>
      stateController.stream;

  @override
  Future<void> disconnect({
    int timeout = 35,
    bool queue = true,
    int androidDelay = 2000,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBluetoothCharacteristic implements BluetoothCharacteristic {
  @override
  final Guid characteristicUuid;
  @override
  Guid get uuid => characteristicUuid;
  @override
  final Guid serviceUuid;
  @override
  final BluetoothDevice device;
  @override
  final CharacteristicProperties properties;

  final StreamController<List<int>> valueController =
      StreamController<List<int>>.broadcast();
  List<int> initialReadBytes;
  final List<List<int>> writtenPayloads = [];
  bool notifyEnabled = false;

  _FakeBluetoothCharacteristic({
    required this.characteristicUuid,
    required this.serviceUuid,
    required this.device,
    required this.properties,
    this.initialReadBytes = const [],
  });

  @override
  Future<bool> setNotifyValue(
    bool notify, {
    int timeout = 15,
    bool forceIndications = false,
  }) async {
    notifyEnabled = notify;
    return true;
  }

  @override
  Stream<List<int>> get onValueReceived => valueController.stream;

  @override
  Future<List<int>> read({int timeout = 15}) async => initialReadBytes;

  @override
  Future<void> write(
    List<int> value, {
    bool withoutResponse = false,
    bool allowLongWrite = false,
    int timeout = 15,
  }) async {
    writtenPayloads.add(value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBluetoothService implements BluetoothService {
  @override
  final Guid serviceUuid;
  @override
  Guid get uuid => serviceUuid;
  @override
  final List<BluetoothCharacteristic> characteristics;

  _FakeBluetoothService({
    required this.serviceUuid,
    required this.characteristics,
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('WaterBottleState Data Class', () {
    test('default state values are initialized properly', () {
      const state = WaterBottleState();
      expect(state.connectionStatus, BottleConnectionStatus.disconnected);
      expect(state.currentVolumeMl, 1000);
      expect(state.totalCapacityMl, 1000);
      expect(state.batteryPercent, 100);
      expect(state.lastSipAmount, 0);
      expect(state.todayTotalConsumedMl, 0);
      expect(state.fillRatio, 1.0);
      expect(state.fillPercentage, 100);
    });

    test('copyWith updates specified fields correctly', () {
      const state = WaterBottleState();
      final updated = state.copyWith(
        connectionStatus: BottleConnectionStatus.connected,
        currentVolumeMl: 650,
        batteryPercent: 88,
        lastSipAmount: 50,
        todayTotalConsumedMl: 350,
      );

      expect(updated.connectionStatus, BottleConnectionStatus.connected);
      expect(updated.currentVolumeMl, 650);
      expect(updated.totalCapacityMl, 1000);
      expect(updated.batteryPercent, 88);
      expect(updated.lastSipAmount, 50);
      expect(updated.todayTotalConsumedMl, 350);
      expect(updated.fillRatio, 0.65);
      expect(updated.fillPercentage, 65);
    });

    test('equality and hashCode contract', () {
      const state1 = WaterBottleState(
        connectionStatus: BottleConnectionStatus.connected,
        currentVolumeMl: 700,
        totalCapacityMl: 1000,
        batteryPercent: 90,
        lastSipAmount: 40,
        todayTotalConsumedMl: 300,
      );

      const state2 = WaterBottleState(
        connectionStatus: BottleConnectionStatus.connected,
        currentVolumeMl: 700,
        totalCapacityMl: 1000,
        batteryPercent: 90,
        lastSipAmount: 40,
        todayTotalConsumedMl: 300,
      );

      expect(state1, equals(state2));
      expect(state1.hashCode, equals(state2.hashCode));
    });
  });

  group('Raw Byte Stream Decoding', () {
    test('decodes uint16 volume in little-endian byte order', () {
      // 1000 mL = 0x03E8 -> [0xE8, 0x03]
      expect(
        WaterBottleNotifier.decodeVolumeFromBytes([0xE8, 0x03]),
        1000,
      );

      // 450 mL = 0x01C2 -> [0xC2, 0x01]
      expect(
        WaterBottleNotifier.decodeVolumeFromBytes([0xC2, 0x01]),
        450,
      );

      // 0 mL = [0x00, 0x00]
      expect(
        WaterBottleNotifier.decodeVolumeFromBytes([0x00, 0x00]),
        0,
      );
    });

    test('decodes optional battery percent from 3rd byte', () {
      expect(
        WaterBottleNotifier.decodeBatteryFromBytes([0xE8, 0x03, 85]),
        85,
      );
      expect(
        WaterBottleNotifier.decodeBatteryFromBytes([0xE8, 0x03]),
        isNull,
      );
    });

    test('decodes optional charging flag from 4th byte', () {
      expect(
        WaterBottleNotifier.decodeChargingFromBytes([0xE8, 0x03, 65, 1]),
        isTrue,
      );
      expect(
        WaterBottleNotifier.decodeChargingFromBytes([0xE8, 0x03, 65, 0]),
        isFalse,
      );
      expect(
        WaterBottleNotifier.decodeChargingFromBytes([0xE8, 0x03, 65]),
        isNull,
      );
    });

    test('throws FormatException if byte array has fewer than 2 bytes', () {
      expect(
        () => WaterBottleNotifier.decodeVolumeFromBytes([0xFF]),
        throwsFormatException,
      );
    });
  });

  group('WaterBottleNotifier State Machine & Sip Detection', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('initializes with default WaterBottleState in AsyncData', () {
      final asyncState = container.read(waterBottleProvider);
      expect(asyncState.hasValue, isTrue);

      final state = asyncState.requireValue;
      expect(state.connectionStatus, BottleConnectionStatus.disconnected);
      expect(state.currentVolumeMl, 1000);
      expect(state.todayTotalConsumedMl, 0);
    });

    test('establishes baseline volume on initial byte packet without counting as sip', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // Initial hardware packet reporting 800 mL (0x0320 -> [0x20, 0x03])
      notifier.processIncomingBytes([0x20, 0x03, 95]);

      final state = container.read(waterBottleProvider).requireValue;
      expect(state.currentVolumeMl, 800);
      expect(state.batteryPercent, 95);
      expect(state.todayTotalConsumedMl, 0);
      expect(state.lastSipAmount, 0);
    });

    test('detects sip when volume drops by >= 20 mL', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // Baseline: 800 mL
      notifier.processIncomingBytes([0x20, 0x03]);

      // Sip of 50 mL: drops to 750 mL (0x02EE -> [0xEE, 0x02])
      notifier.processIncomingBytes([0xEE, 0x02]);

      final state = container.read(waterBottleProvider).requireValue;
      expect(state.currentVolumeMl, 750);
      expect(state.lastSipAmount, 50);
      expect(state.todayTotalConsumedMl, 50);
    });

    test('ignores small volume drops < 20 mL as sensor noise', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // Baseline: 750 mL
      notifier.processIncomingBytes([0xEE, 0x02]);

      // Sensor drift drop by only 10 mL: drops to 740 mL (0x02E4 -> [0xE4, 0x02])
      notifier.processIncomingBytes([0xE4, 0x02]);

      final state = container.read(waterBottleProvider).requireValue;
      expect(state.currentVolumeMl, 740);
      expect(state.lastSipAmount, 0); // No sip triggered
      expect(state.todayTotalConsumedMl, 0); // No total incremented
    });

    test('accumulates multiple consecutive sips accurately', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // 1. Baseline: 1000 mL
      notifier.processIncomingBytes([0xE8, 0x03]);

      // 2. Sip 1: -60 mL -> 940 mL (0x03AC -> [0xAC, 0x03])
      notifier.processIncomingBytes([0xAC, 0x03]);
      expect(container.read(todayConsumedProvider), 60);
      expect(container.read(lastSipAmountProvider), 60);

      // 3. Sip 2: -100 mL -> 840 mL (0x0348 -> [0x48, 0x03])
      notifier.processIncomingBytes([0x48, 0x03]);
      expect(container.read(todayConsumedProvider), 160);
      expect(container.read(lastSipAmountProvider), 100);

      // 4. Noise: -5 mL -> 835 mL (0x0343 -> [0x43, 0x03])
      notifier.processIncomingBytes([0x43, 0x03]);
      expect(container.read(todayConsumedProvider), 160); // unchanged
      expect(container.read(lastSipAmountProvider), 100); // unchanged
      expect(container.read(currentVolumeProvider), 835);

      // 5. Sip 3: -35 mL -> 800 mL (0x0320 -> [0x20, 0x03])
      notifier.processIncomingBytes([0x20, 0x03]);
      expect(container.read(todayConsumedProvider), 195);
      expect(container.read(lastSipAmountProvider), 35);
      expect(container.read(currentVolumeProvider), 800);
    });

    test('handles bottle refills without triggering false sips', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // Baseline: 500 mL (0x01F4 -> [0xF4, 0x01])
      notifier.processIncomingBytes([0xF4, 0x01]);

      // Sip: -70 mL -> 430 mL (0x01AE -> [0xAE, 0x01])
      notifier.processIncomingBytes([0xAE, 0x01]);
      expect(container.read(todayConsumedProvider), 70);

      // User refills bottle back to 1000 mL (0x03E8 -> [0xE8, 0x03])
      notifier.processIncomingBytes([0xE8, 0x03]);

      final state = container.read(waterBottleProvider).requireValue;
      expect(state.currentVolumeMl, 1000);
      expect(state.todayTotalConsumedMl, 70); // Consumed total preserved!
      expect(state.lastSipAmount, 70); // Last sip preserved
    });

    test('subscribeToByteStream handles continuous stream of telemetry packets',
        () async {
      final notifier = container.read(waterBottleProvider.notifier);
      final streamController = StreamController<List<int>>();

      notifier.subscribeToByteStream(streamController.stream);

      expect(
        container.read(bottleConnectionStatusProvider),
        BottleConnectionStatus.connected,
      );

      // Push baseline: 900 mL (0x0384 -> [0x84, 0x03])
      streamController.add([0x84, 0x03]);
      await pumpEventQueue();

      expect(container.read(currentVolumeProvider), 900);
      expect(container.read(todayConsumedProvider), 0);

      // Push sip: 850 mL (50 mL drop) (0x0352 -> [0x52, 0x03])
      streamController.add([0x52, 0x03]);
      await pumpEventQueue();

      expect(container.read(currentVolumeProvider), 850);
      expect(container.read(todayConsumedProvider), 50);
      expect(container.read(lastSipAmountProvider), 50);

      await streamController.close();
      await pumpEventQueue();

      // Controller closure transitions to disconnected
      expect(
        container.read(bottleConnectionStatusProvider),
        BottleConnectionStatus.disconnected,
      );
    });

    test('manual helper mutators update state reliably', () {
      final notifier = container.read(waterBottleProvider.notifier);

      notifier.setScanning();
      expect(
        container.read(bottleConnectionStatusProvider),
        BottleConnectionStatus.scanning,
      );

      notifier.recordManualSip(120);
      expect(container.read(currentVolumeProvider), 880);
      expect(container.read(todayConsumedProvider), 120);
      expect(container.read(lastSipAmountProvider), 120);

      notifier.resetDailyTotal();
      expect(container.read(todayConsumedProvider), 0);
      expect(container.read(lastSipAmountProvider), 0);

      notifier.refillBottle(1200);
      expect(container.read(currentVolumeProvider), 1200);
    });

    test('decodes 4-byte float32 weight payloads for 0xFF11 firmware', () {
      final bytes = ByteData(4)..setFloat32(0, 412.6, Endian.little);
      expect(
        WaterBottleNotifier.decodeFloatWeightMlFromBytes(
          bytes.buffer.asUint8List(),
        ),
        413,
      );

      final negBytes = ByteData(4)..setFloat32(0, -12.4, Endian.little);
      expect(
        WaterBottleNotifier.decodeFloatWeightMlFromBytes(
          negBytes.buffer.asUint8List(),
        ),
        0,
      );

      expect(
        () => WaterBottleNotifier.decodeFloatWeightMlFromBytes([0x01, 0x02]),
        throwsFormatException,
      );
    });

    test('resolveGattCharacteristics matches H20Hardware 0x180D and Smart Bottle 0xFF10', () {
      final dev = _FakeBluetoothDevice(
        remoteId: const DeviceIdentifier('AA:BB:CC:DD:EE:FF'),
      );
      final scaleTelem = _FakeBluetoothCharacteristic(
        characteristicUuid: BottleBleUuids.scaleTelemetryChar,
        serviceUuid: BottleBleUuids.scaleService,
        device: dev,
        properties: const _FakeCharacteristicProperties(read: true, notify: true),
      );
      final scaleCmd = _FakeBluetoothCharacteristic(
        characteristicUuid: BottleBleUuids.scaleCommandChar,
        serviceUuid: BottleBleUuids.scaleService,
        device: dev,
        properties: const _FakeCharacteristicProperties(write: true),
      );

      final resolvedScale = BleScanScreen.resolveGattCharacteristics([
        _FakeBluetoothService(
          serviceUuid: BottleBleUuids.scaleService,
          characteristics: [scaleTelem, scaleCmd],
        ),
      ]);
      expect(resolvedScale, isNotNull);
      expect(resolvedScale!.telemetry.uuid, BottleBleUuids.scaleTelemetryChar);
      expect(resolvedScale.command?.uuid, BottleBleUuids.scaleCommandChar);
      expect(resolvedScale.isFloat32Weight, isFalse);

      final smartWeight = _FakeBluetoothCharacteristic(
        characteristicUuid: BottleBleUuids.smartBottleWeightChar,
        serviceUuid: BottleBleUuids.smartBottleService,
        device: dev,
        properties: const _FakeCharacteristicProperties(read: true, notify: true),
      );
      final resolvedSmart = BleScanScreen.resolveGattCharacteristics([
        _FakeBluetoothService(
          serviceUuid: BottleBleUuids.smartBottleService,
          characteristics: [smartWeight],
        ),
      ]);
      expect(resolvedSmart, isNotNull);
      expect(resolvedSmart!.isFloat32Weight, isTrue);
    });

    test('attachCharacteristic reads initial load-cell value, streams live updates, and sends tare/calibrate', () async {
      final dev = _FakeBluetoothDevice(
        remoteId: const DeviceIdentifier('11:22:33:44:55:66'),
        platformName: 'H2O-Bottle',
      );
      final telem = _FakeBluetoothCharacteristic(
        characteristicUuid: BottleBleUuids.scaleTelemetryChar,
        serviceUuid: BottleBleUuids.scaleService,
        device: dev,
        properties: const _FakeCharacteristicProperties(read: true, notify: true),
        // 600 ml = 0x0258 -> [0x58, 0x02, 98]
        initialReadBytes: [0x58, 0x02, 98],
      );
      final cmd = _FakeBluetoothCharacteristic(
        characteristicUuid: BottleBleUuids.scaleCommandChar,
        serviceUuid: BottleBleUuids.scaleService,
        device: dev,
        properties: const _FakeCharacteristicProperties(write: true),
      );

      final notifier = container.read(waterBottleProvider.notifier);
      await notifier.attachCharacteristic(
        telem,
        commandCharacteristic: cmd,
        deviceName: 'H2O-Bottle',
      );

      var state = container.read(waterBottleProvider).requireValue;
      expect(telem.notifyEnabled, isTrue);
      expect(state.isLiveBle, isTrue);
      expect(state.hasLiveReading, isTrue);
      expect(state.currentVolumeMl, 600);
      expect(state.batteryPercent, 98);
      expect(state.connectedDeviceName, 'H2O-Bottle');
      expect(HydrationService().bottleCurrentWaterMl, 600);
      expect(HydrationService().isConnected, isTrue);

      // Simulate live BLE notification for a 45 ml sip -> 555 ml = 0x022B
      telem.valueController.add([0x2B, 0x02, 97]);
      await pumpEventQueue();

      state = container.read(waterBottleProvider).requireValue;
      expect(state.currentVolumeMl, 555);
      expect(state.lastSipAmount, 45);
      expect(state.todayTotalConsumedMl, 45);
      expect(state.packetCount, 2);

      // Verify BLE scale commands
      expect(await notifier.tareScale(), isTrue);
      expect(await notifier.calibrateReferenceWeight(500), isTrue);
      expect(await notifier.setBottleCapacityMl(750), isTrue);
      expect(await notifier.sendReminderGlow(), isTrue);
      expect(cmd.writtenPayloads.map(String.fromCharCodes).toList(), [
        't',
        'c 500.0',
        'm 750',
        'g',
      ]);
      expect(container.read(waterBottleProvider).requireValue.totalCapacityMl, 750);

      // Disconnecting clears live BLE telemetry completely
      await notifier.detachCharacteristic();
      final afterDisconnect = container.read(waterBottleProvider).requireValue;
      expect(afterDisconnect.isBleConnected, isFalse);
      expect(afterDisconnect.connectedDeviceName, isNull);
      expect(afterDisconnect.hasBatteryReading, isFalse);
      expect(afterDisconnect.waterTempCelsius, isNull);
      expect(afterDisconnect.firmwareVersion, isNull);
      expect(HydrationService().isConnected, isFalse);

      await telem.valueController.close();
      await dev.stateController.close();
    });

<<<<<<< HEAD
    test('decodes BLE temperature characteristics (0x2A6E sint16 and 0xFF14 float32)', () {
      // 18.45 °C = 1845 -> 0x0735 -> [0x35, 0x07]
      final sigBytes = ByteData(2)..setInt16(0, 1845, Endian.little);
      expect(
        WaterBottleNotifier.decodeTemperatureCharacteristicBytes(
          sigBytes.buffer.asUint8List(),
          isStandardSigTemp: true,
        ),
        closeTo(18.45, 0.01),
      );

      final customBytes = ByteData(4)..setFloat32(0, 21.6, Endian.little);
      expect(
        WaterBottleNotifier.decodeTemperatureCharacteristicBytes(
          customBytes.buffer.asUint8List(),
          isStandardSigTemp: false,
        ),
        closeTo(21.6, 0.01),
      );
=======
    test('tracks both battery decrease and increase while charging', () {
      final notifier = container.read(waterBottleProvider.notifier);

      // Baseline discharging at 65%
      notifier.processIncomingBytes([0x20, 0x03, 65, 0]);
      var state = container.read(waterBottleProvider).requireValue;
      expect(state.batteryPercent, 65);
      expect(state.isBatteryCharging, isFalse);

      // Discharging drop to 62%
      notifier.processIncomingBytes([0x20, 0x03, 62, 0]);
      state = container.read(waterBottleProvider).requireValue;
      expect(state.batteryPercent, 62);
      expect(state.isBatteryCharging, isFalse);
      expect(HydrationService().batteryPercent, 62);
      expect(HydrationService().isBatteryCharging, isFalse);

      // Charger plugged in -> charging flag set & charge increases 62% -> 74% -> 88%
      notifier.processIncomingBytes([0x20, 0x03, 74, 1]);
      state = container.read(waterBottleProvider).requireValue;
      expect(state.batteryPercent, 74);
      expect(state.isBatteryCharging, isTrue);
      expect(HydrationService().batteryPercent, 74);
      expect(HydrationService().isBatteryCharging, isTrue);

      notifier.processIncomingBytes([0x20, 0x03, 88, 1]);
      state = container.read(waterBottleProvider).requireValue;
      expect(state.batteryPercent, 88);
      expect(state.isBatteryCharging, isTrue);

      // Fallback 3-byte trend: drop implies discharging
      notifier.processIncomingBytes([0x20, 0x03, 86]);
      state = container.read(waterBottleProvider).requireValue;
      expect(state.batteryPercent, 86);
      expect(state.isBatteryCharging, isFalse);
>>>>>>> ebc9704cd772e222ce6a762c4bbfc08f23e79861
    });
  });
}

