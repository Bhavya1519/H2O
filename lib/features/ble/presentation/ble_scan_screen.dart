import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../dashboard/data/hydration_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../../water_tracker/presentation/water_provider.dart';

/// Resolved BLE GATT characteristics for reading live load-cell weight,
/// optional battery/firmware/temperature, and sending scale commands.
class ResolvedBottleGatt {
  final BluetoothCharacteristic telemetry;
  final BluetoothCharacteristic? command;
  final BluetoothCharacteristic? intake;
  final BluetoothCharacteristic? battery;
  final BluetoothCharacteristic? firmware;
  final BluetoothCharacteristic? temperature;
  final BluetoothCharacteristic? otaControl;
  final BluetoothCharacteristic? otaData;
  final bool isFloat32Weight;

  const ResolvedBottleGatt({
    required this.telemetry,
    this.command,
    this.intake,
    this.battery,
    this.firmware,
    this.temperature,
    this.otaControl,
    this.otaData,
    this.isFloat32Weight = false,
  });
}

/// Connection state machine for BLE scan and pairing.
enum BleConnectionStatus {
  scanning,
  connecting,
  connected,
}

/// Representation of a live discovered BLE peripheral or visual bottle finish preview.
class DiscoveredBottle {
  final String id;
  final String name;
  final String model;
  final int? rssi;
  final String assetPath;
  final String homeAssetPath;
  final String? openCapAssetPath;
  final Color swatchColor;
  final BluetoothDevice? device;
  final bool isLiveBle;

  const DiscoveredBottle({
    required this.id,
    required this.name,
    required this.model,
    this.rssi,
    required this.assetPath,
    this.homeAssetPath = 'assets/images/home_bottle_sky_alpine.png',
    this.openCapAssetPath,
    this.swatchColor = const Color(0xFF2563EB),
    this.device,
    this.isLiveBle = false,
  });
}

/// Clean studio-light "Pairing Device" UI featuring a swipeable H2O smart bottle
/// showcase, colorway swatches, live BLE discovery, and elevated Connect card.
class BleScanScreen extends StatefulWidget {
  const BleScanScreen({super.key});

  /// Matches either the `H2O_Smart_Bottle` (`0xFF10`/`0xFF11`/`0xFF12`/`0xFF13`)
  /// or `H20Hardware` (`0x180D`/`0x2A37`/`0xFF01`) GATT profiles,
  /// plus optional Battery (`0x180F`), Device Info (`0x180A`), and Temperature (`0x181A`).
  /// Non-bottle BLE devices (wearables, audio, HID, etc.) are strictly rejected.
  static bool isBottleDeviceName(String name) {
    final upper = name.trim().toUpperCase();
    if (upper.isEmpty) return false;
    return upper.contains('H2O') ||
        upper.contains('H20') ||
        upper.contains('BOTTLE') ||
        upper.contains('HYDRATE') ||
        upper.contains('ESP32');
  }

  static bool isBottleScanCandidate(
    ScanResult result, {
    bool showAllBleDevices = false,
    String? lastPairedDeviceId,
  }) {
    if (!result.advertisementData.connectable) return false;
    final deviceName = result.device.platformName.isNotEmpty
        ? result.device.platformName
        : result.advertisementData.advName;
    final matchesName = isBottleDeviceName(deviceName);
    final matchesSmartUuid = result.advertisementData.serviceUuids.contains(
      BottleBleUuids.smartBottleService,
    );
    final matchesSavedBottle = lastPairedDeviceId != null &&
        lastPairedDeviceId.isNotEmpty &&
        result.device.remoteId.str == lastPairedDeviceId;
    if (matchesName || matchesSmartUuid || matchesSavedBottle) return true;
    return showAllBleDevices && deviceName.trim().isNotEmpty;
  }

  static ResolvedBottleGatt? resolveGattCharacteristics(
    List<BluetoothService> services, {
    String? deviceName,
  }) {
    BluetoothService? findService(Guid uuid) {
      for (final svc in services) {
        if (svc.uuid == uuid) return svc;
      }
      return null;
    }

    BluetoothCharacteristic? findChar(BluetoothService? svc, Guid uuid) {
      if (svc == null) return null;
      for (final chr in svc.characteristics) {
        if (chr.uuid == uuid) return chr;
      }
      return null;
    }

    final batteryChar = findChar(
      findService(BottleBleUuids.batteryService),
      BottleBleUuids.batteryLevelChar,
    );
    final firmwareChar = findChar(
      findService(BottleBleUuids.deviceInfoService),
      BottleBleUuids.firmwareRevisionChar,
    );
    final envTempChar = findChar(
      findService(BottleBleUuids.environmentalSensingService),
      BottleBleUuids.temperatureChar,
    );
    final otaSvc = findService(BottleBleUuids.otaService);
    final otaControlChar = findChar(otaSvc, BottleBleUuids.otaControlChar);
    final otaDataChar = findChar(otaSvc, BottleBleUuids.otaDataChar);

    final smartSvc = findService(BottleBleUuids.smartBottleService);
    if (smartSvc != null) {
      final weightChr = findChar(smartSvc, BottleBleUuids.smartBottleWeightChar);
      if (weightChr != null) {
        return ResolvedBottleGatt(
          telemetry: weightChr,
          command: findChar(smartSvc, BottleBleUuids.smartBottleCommandChar),
          intake: findChar(smartSvc, BottleBleUuids.smartBottleIntakeChar),
          battery: batteryChar,
          firmware: firmwareChar,
          temperature: findChar(smartSvc, BottleBleUuids.smartBottleTempChar) ??
              envTempChar,
          otaControl: otaControlChar,
          otaData: otaDataChar,
          isFloat32Weight: true,
        );
      }
    }

    final scaleSvc = findService(BottleBleUuids.scaleService);
    if (scaleSvc != null) {
      final scaleCmd = findChar(scaleSvc, BottleBleUuids.scaleCommandChar);
      final scaleTemp = findChar(scaleSvc, BottleBleUuids.scaleTempChar);
      final hasH2oCustomChars = scaleCmd != null || scaleTemp != null;
      final nameLooksLikeBottle =
          deviceName == null || isBottleDeviceName(deviceName);
      if (hasH2oCustomChars || nameLooksLikeBottle) {
        var telem = findChar(scaleSvc, BottleBleUuids.scaleTelemetryChar);
        if (telem == null && hasH2oCustomChars) {
          telem =
              scaleSvc.characteristics.cast<BluetoothCharacteristic?>().firstWhere(
                    (c) =>
                        c != null && (c.properties.notify || c.properties.read),
                    orElse: () => null,
                  );
        }
        if (telem != null) {
          return ResolvedBottleGatt(
            telemetry: telem,
            command: scaleCmd,
            battery: batteryChar,
            firmware: firmwareChar,
            temperature: scaleTemp ?? envTempChar,
            otaControl: otaControlChar,
            otaData: otaDataChar,
            isFloat32Weight: false,
          );
        }
      }
    }

    return null;
  }

  @override
  State<BleScanScreen> createState() => _BleScanScreenState();
}

class _BleScanScreenState extends State<BleScanScreen>
    with SingleTickerProviderStateMixin {
  static const Color _canvasBg = Color(0xFFF3F6FA);
  static const Color _inkPrimary = Color(0xFF111827);
  static const Color _inkMuted = Color(0xFF8E96A4);
  static const Color _blueStart = Color(0xFF2E78FA);
  static const Color _blueEnd = Color(0xFF1D5CE6);

  /// Visual finish previews shown while scanning or when selecting bottle style
  /// without an active BLE connection (contains NO fake RSSI/battery/connection state).
  static const List<DiscoveredBottle> _visualEditions = [
    DiscoveredBottle(
      id: 'STYLE-PEARL',
      name: 'H2O Pearl Gold 750ml',
      model: 'Bottle Visual Style (Not Connected)',
      assetPath: 'assets/images/bottle_pearl_gold.png',
      homeAssetPath: 'assets/images/home_bottle_pearl_gold.png',
      openCapAssetPath: 'assets/images/bottle_pearl_open.png',
      swatchColor: Color(0xFFC9A66B),
    ),
    DiscoveredBottle(
      id: 'STYLE-SKY',
      name: 'H2O Sky Alpine 750ml',
      model: 'Bottle Visual Style (Not Connected)',
      assetPath: 'assets/images/bottle_sky_alpine.png',
      homeAssetPath: 'assets/images/home_bottle_sky_alpine.png',
      swatchColor: Color(0xFF7CC6E8),
    ),
    DiscoveredBottle(
      id: 'STYLE-NAVY',
      name: 'H2O Midnight Alpine 750ml',
      model: 'Bottle Visual Style (Not Connected)',
      assetPath: 'assets/images/bottle_navy_alpine.png',
      homeAssetPath: 'assets/images/home_bottle_navy_alpine.png',
      swatchColor: Color(0xFF16325C),
    ),
    DiscoveredBottle(
      id: 'STYLE-ONYX',
      name: 'H2O Matte Onyx 750ml',
      model: 'Bottle Visual Style (Not Connected)',
      assetPath: 'assets/images/bottle_obsidian.png',
      homeAssetPath: 'assets/images/home_bottle_obsidian.png',
      swatchColor: Color(0xFF1E242D),
    ),
  ];

  late final PageController _pageController;
  late final AnimationController _pulseController;

  BleConnectionStatus _status = BleConnectionStatus.scanning;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<bool>? _isScanningSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  bool _isBluetoothOn = true;
  bool _isBleSupported = true;
  bool _bleScanActive = false;
  bool _showAllBleDevices = false;
  bool _showOpenCapPreview = false;
  bool _hasAutoFocusedLiveDevice = false;
  int _selectedIndex = 0;
  String? _statusError;

  final Map<String, DiscoveredBottle> _liveDevices = {};
  final List<ScanResult> _lastScanResults = [];
  String? _selectedDeviceId;

  List<DiscoveredBottle> get _orderedBottles {
    // Preserve discovery order so fluctuating RSSI packets never swap cards
    // underneath the user's finger right before tapping Connect.
    if (_liveDevices.isNotEmpty) return _liveDevices.values.toList();
    return _visualEditions;
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.82);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _initBluetoothAndScan();
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _isScanningSubscription?.cancel();
    _adapterSubscription?.cancel();
    _stopBleScanQuietly();
    _pageController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _stopBleScanQuietly() {
    if (!_bleScanActive) return;
    _bleScanActive = false;
    FlutterBluePlus.stopScan().catchError((_) {});
  }

  Future<void> _refreshScan() async {
    _stopBleScanQuietly();
    await FlutterBluePlus.stopScan().catchError((_) {});
    setState(() {
      _bleScanActive = false;
      _statusError = null;
      _liveDevices.clear();
      _selectedDeviceId = null;
      _hasAutoFocusedLiveDevice = false;
    });
    await _initBluetoothAndScan();
  }

  Future<void> _startBleScan() async {
    if (_bleScanActive || !_isBleSupported) return;
    try {
      if (mounted) {
        setState(() => _bleScanActive = true);
      }
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 20),
        androidUsesFineLocation: false,
      );
    } catch (err) {
      if (!mounted) return;
      final msg = err.toString();
      setState(() {
        _bleScanActive = false;
        if (msg.contains('Location') ||
            msg.contains('Permission') ||
            msg.contains('turned on') ||
            msg.contains('Bluetooth')) {
          _statusError = msg.replaceFirst('FlutterBluePlusException: ', '');
        }
      });
    } finally {
      if (mounted) {
        setState(() => _bleScanActive = false);
      } else {
        _bleScanActive = false;
      }
    }
  }

  void _ingestScanResults(List<ScanResult> results) {
    _lastScanResults
      ..clear()
      ..addAll(results);

    bool addedLive = false;
    final lastPairedId = HydrationService().lastPairedDeviceId;
    final freshById = <String, DiscoveredBottle>{};
    for (final r in results) {
      if (!BleScanScreen.isBottleScanCandidate(
        r,
        showAllBleDevices: _showAllBleDevices,
        lastPairedDeviceId: lastPairedId,
      )) {
        continue;
      }

      final deviceName = r.device.platformName.isNotEmpty
          ? r.device.platformName
          : r.advertisementData.advName;
      final id = r.device.remoteId.str;
      final shortId = id.substring(0, math.min(8, id.length));
      if (!_liveDevices.containsKey(id)) addedLive = true;
      final resolvedName =
          deviceName.isNotEmpty ? deviceName : 'H2O Smart Bottle ($shortId)';
      freshById[id] = DiscoveredBottle(
        id: id,
        name: resolvedName,
        model: 'ESP32 BLE Peripheral • $shortId',
        rssi: r.rssi,
        assetPath: 'assets/images/bottle_sky_alpine.png',
        homeAssetPath: HydrationService.resolveHomeBottleAsset(resolvedName),
        swatchColor: const Color(0xFF0EA5E9),
        device: r.device,
        isLiveBle: true,
      );
    }

    // Rebuild map keeping prior insertion order first, then newly seen devices.
    final orderedMap = <String, DiscoveredBottle>{};
    for (final existingId in _liveDevices.keys) {
      final updated = freshById.remove(existingId);
      if (updated != null) {
        orderedMap[existingId] = updated;
      }
    }
    orderedMap.addAll(freshById);

    if (!mounted) return;
    setState(() {
      _liveDevices
        ..clear()
        ..addAll(orderedMap);
      if (orderedMap.isNotEmpty && _selectedDeviceId != null) {
        final keptIdx = orderedMap.keys.toList().indexOf(_selectedDeviceId!);
        if (keptIdx >= 0) {
          _selectedIndex = keptIdx;
        }
      }
    });

    if (addedLive &&
        !_hasAutoFocusedLiveDevice &&
        _status == BleConnectionStatus.scanning &&
        _pageController.hasClients) {
      _hasAutoFocusedLiveDevice = true;
      _selectedDeviceId = _liveDevices.keys.first;
      _selectPage(0);
    }
  }

  Future<void> _initBluetoothAndScan() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() {
          _isBleSupported = false;
          _bleScanActive = false;
        });
      }
      return;
    }

    try {
      final supported = await FlutterBluePlus.isSupported.catchError(
        (_) => false,
      );
      if (!mounted) return;
      if (!supported) {
        setState(() {
          _isBleSupported = false;
          _bleScanActive = false;
        });
        return;
      }

      setState(() {
        _isBleSupported = true;
        _statusError = null;
      });

      await _adapterSubscription?.cancel();
      await _scanSubscription?.cancel();
      await _isScanningSubscription?.cancel();

      _isScanningSubscription = FlutterBluePlus.isScanning.listen(
        (scanning) {
          if (!mounted) return;
          setState(() => _bleScanActive = scanning);
        },
        onError: (_) {},
      );

      _adapterSubscription = FlutterBluePlus.adapterState.listen(
        (state) {
          if (!mounted) return;
          final isOn = state == BluetoothAdapterState.on;
          final turnedOnNow = !_isBluetoothOn && isOn;
          setState(() {
            _isBluetoothOn = isOn;
            if (!isOn && state != BluetoothAdapterState.unknown) {
              _statusError =
                  'Bluetooth is turned off. Enable Bluetooth to detect your smart bottle.';
            } else if (isOn) {
              _statusError = null;
            }
          });
          if (turnedOnNow && _status == BleConnectionStatus.scanning) {
            _startBleScan();
          }
        },
        onError: (_) {},
      );

      _scanSubscription = FlutterBluePlus.scanResults.listen(
        _ingestScanResults,
        onError: (_) {},
      );

      await _startBleScan();
    } catch (_) {
      if (mounted) {
        setState(() {
          _bleScanActive = false;
        });
      }
    }
  }

  ProviderContainer? _tryProviderContainer() {
    try {
      return ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _connectToBottle(DiscoveredBottle bottle) async {
    if (_status != BleConnectionStatus.scanning) return;

    if (!bottle.isLiveBle || bottle.device == null) {
      await _refreshScan();
      return;
    }

    _stopBleScanQuietly();
    setState(() {
      _status = BleConnectionStatus.connecting;
      _statusError = null;
      _showOpenCapPreview = bottle.openCapAssetPath != null;
    });

    try {
      // Ensure any previously connected peripheral is cleanly disconnected before
      // pairing the user-selected bottle so multiple BLEs do not stay connected.
      final container = _tryProviderContainer();
      if (container != null) {
        await container.read(waterBottleProvider.notifier).disconnectDevice();
      }

      final dev = bottle.device!;
      await dev.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 12),
        autoConnect: false,
      );

      final services = await dev.discoverServices();
      final gatt = BleScanScreen.resolveGattCharacteristics(
        services,
        deviceName: bottle.name,
      );
      if (gatt == null) {
        await dev.disconnect().catchError((_) {});
        throw StateError(
          'Connected to ${bottle.name}, but no smart bottle weight service was found.',
        );
      }

      int? liveRssi = bottle.rssi;
      try {
        liveRssi = await dev.readRssi();
      } catch (_) {}

      if (container != null) {
        await container.read(waterBottleProvider.notifier).attachCharacteristic(
              gatt.telemetry,
              commandCharacteristic: gatt.command,
              intakeCharacteristic: gatt.intake,
              batteryCharacteristic: gatt.battery,
              firmwareCharacteristic: gatt.firmware,
              temperatureCharacteristic: gatt.temperature,
              otaControlCharacteristic: gatt.otaControl,
              otaDataCharacteristic: gatt.otaData,
              deviceName: bottle.name,
              rssi: liveRssi,
              isFloat32Weight: gatt.isFloat32Weight,
            );
      }

      if (!mounted) return;

      setState(() {
        _status = BleConnectionStatus.connected;
      });

      HydrationService().updateTelemetry(
        deviceName: bottle.name,
        deviceId: bottle.id,
        rssi: liveRssi,
        isConnected: true,
        homeBottleAsset: bottle.homeAssetPath,
      );

      await Future.delayed(const Duration(milliseconds: 350));

      if (mounted) {
        context.go('/dashboard');
      }
    } catch (err) {
      if (!mounted) return;
      final errorMsg = err is StateError
          ? err.message
          : 'Connection timed out. Ensure ESP32 is powered on and nearby.';
      setState(() {
        _status = BleConnectionStatus.scanning;
        _showOpenCapPreview = false;
        _statusError = errorMsg;
      });
    }
  }

  void _continueWithoutBle(DiscoveredBottle selectedStyle) {
    HydrationService().setPreferredBottleFinish(
      homeBottleAsset: selectedStyle.homeAssetPath,
    );
    HydrationService().clearLiveBleTelemetry();
    context.go('/dashboard');
  }

  void _handleBack() {
    final container = _tryProviderContainer();
    final onboardingCompleted =
        container?.read(onboardingProvider).hasCompleted ?? false;
    context.go(
      onboardingCompleted ? '/dashboard' : '/onboarding/target-weight',
    );
  }

  void _selectPage(int index) {
    if (_status != BleConnectionStatus.scanning) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottles = _orderedBottles;
    final safeIndex = _selectedIndex.clamp(0, bottles.length - 1);
    final selectedBottle = bottles[safeIndex];
    final hasLiveDevices = _liveDevices.isNotEmpty;

    final String statusChipText;
    final Color statusChipColor;
    if (selectedBottle.isLiveBle) {
      statusChipText = 'LIVE BLE DETECTED • ${selectedBottle.rssi ?? '--'} dBm';
      statusChipColor = const Color(0xFF047857);
    } else if (!_isBleSupported) {
      statusChipText = 'BLE SCAN UNAVAILABLE';
      statusChipColor = const Color(0xFF475569);
    } else if (!_isBluetoothOn) {
      statusChipText = 'BLUETOOTH IS OFF';
      statusChipColor = const Color(0xFFD97706);
    } else if (_bleScanActive) {
      statusChipText = 'SCANNING FOR BLE BOTTLES...';
      statusChipColor = const Color(0xFF1D5CE6);
    } else {
      statusChipText = 'NO BLE BOTTLE DETECTED';
      statusChipColor = const Color(0xFFD97706);
    }

    return Scaffold(
      backgroundColor: _canvasBg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),

                // Top Header Bar: floating back circle + "Pairing Device" + refresh
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: SizedBox(
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _FloatingCircleButton(
                            icon: Icons.chevron_left_rounded,
                            onTap: _handleBack,
                          ),
                        ),
                        const Text(
                          'Pairing Device',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: _inkPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _FloatingCircleButton(
                            icon: Icons.refresh_rounded,
                            showActiveDot: _isBleSupported &&
                                _isBluetoothOn &&
                                _bleScanActive &&
                                _status == BleConnectionStatus.scanning,
                            onTap: _status == BleConnectionStatus.scanning
                                ? _refreshScan
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // Product Subtitle & Bold Device Model Heading
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusChipColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: statusChipColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          statusChipText,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: statusChipColor,
                          ),
                        ),
                      ),
                      Text(
                        selectedBottle.model,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w400,
                          color: _inkMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          selectedBottle.name,
                          key: ValueKey(selectedBottle.id),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: _inkPrimary,
                          ),
                        ),
                      ),
                      if (_isBleSupported) ...[
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _showAllBleDevices = !_showAllBleDevices;
                            });
                            _ingestScanResults(_lastScanResults);
                          },
                          child: Text(
                            _showAllBleDevices
                                ? 'Showing all BLE devices (tap to filter H2O)'
                                : 'Missing your bottle? Show all nearby BLE',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _blueEnd,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Swipeable Studio Bottle Showcase
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          physics: _status == BleConnectionStatus.scanning
                              ? const BouncingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          itemCount: bottles.length,
                          onPageChanged: (index) {
                            setState(() {
                              _selectedIndex = index;
                              final currentList = _orderedBottles;
                              if (index >= 0 && index < currentList.length) {
                                _selectedDeviceId = currentList[index].id;
                              }
                              _showOpenCapPreview = false;
                              _statusError = null;
                            });
                          },
                          itemBuilder: (context, index) {
                            final bottle = bottles[index];
                            final isCurrent = index == safeIndex;
                            final useOpenCap = isCurrent &&
                                _showOpenCapPreview &&
                                bottle.openCapAssetPath != null;
                            final displayedAsset = useOpenCap
                                ? bottle.openCapAssetPath!
                                : bottle.assetPath;

                            return GestureDetector(
                              onTap: isCurrent &&
                                      bottle.openCapAssetPath != null &&
                                      _status == BleConnectionStatus.scanning
                                  ? () => setState(
                                        () => _showOpenCapPreview =
                                            !_showOpenCapPreview,
                                      )
                                  : (!isCurrent ? () => _selectPage(index) : null),
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                                scale: isCurrent ? 1.0 : 0.84,
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 280),
                                  opacity: isCurrent ? 1.0 : 0.38,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      if (isCurrent &&
                                          (_status !=
                                                  BleConnectionStatus.scanning ||
                                              _bleScanActive))
                                        AnimatedBuilder(
                                          animation: _pulseController,
                                          builder: (_, __) {
                                            final t = _pulseController.value;
                                            return Container(
                                              width: 210 + t * 28,
                                              height: 210 + t * 28,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: (_status ==
                                                            BleConnectionStatus
                                                                .connected
                                                        ? const Color(0xFF10B981)
                                                        : _blueStart)
                                                    .withValues(
                                                  alpha: 0.14 - t * 0.06,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        child: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 280),
                                          child: Image.asset(
                                            displayedAsset,
                                            key: ValueKey(
                                              '${bottle.id}_$displayedAsset',
                                            ),
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // Compact Swatch Selector Dots
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(bottles.length, (i) {
                            final isSelected = i == safeIndex;
                            return GestureDetector(
                              onTap: () => _selectPage(i),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 5),
                                width: isSelected ? 22 : 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? _blueStart
                                      : bottles[i].swatchColor.withValues(
                                            alpha: 0.65,
                                          ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isSelected
                                        ? _blueEnd
                                        : Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom White Elevated Card
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x120F172A),
                        blurRadius: 28,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        switch (_status) {
                          BleConnectionStatus.scanning => hasLiveDevices
                              ? 'Pair Device'
                              : (_bleScanActive
                                  ? 'Scanning Nearby'
                                  : 'No BLE Bottle Found'),
                          BleConnectionStatus.connecting => 'Pairing Device...',
                          BleConnectionStatus.connected => 'Device Paired',
                        },
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: _inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        switch (_status) {
                          BleConnectionStatus.scanning => hasLiveDevices
                              ? 'Tap Connect to pair ${selectedBottle.name} and receive live load-cell weight updates.'
                              : (!_isBleSupported
                                  ? 'Bluetooth LE scanning is not available on this platform. Continue in manual tracking mode.'
                                  : (!_isBluetoothOn
                                      ? 'Bluetooth is currently turned off. Turn on Bluetooth and tap Scan Again.'
                                      : (_bleScanActive
                                          ? 'Looking for powered-on H2O smart bottles nearby via Bluetooth Low Energy...'
                                          : 'No H2O BLE bottle detected nearby. Power on your bottle and tap Scan Again, or continue manually.'))),
                          BleConnectionStatus.connecting =>
                            'Connecting wirelessly to ${selectedBottle.name}. Keep your smart bottle nearby...',
                          BleConnectionStatus.connected =>
                            '${selectedBottle.name} is paired and streaming live hydration data.',
                        },
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w400,
                          height: 1.45,
                          color: _inkMuted,
                        ),
                      ),
                      if (_statusError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _statusError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _ConnectPillButton(
                        status: _status,
                        labelOverride: _status == BleConnectionStatus.scanning &&
                                !hasLiveDevices
                            ? (_bleScanActive ? 'Scanning...' : 'Scan Again')
                            : null,
                        onPressed: () => _connectToBottle(selectedBottle),
                      ),
                      if (_status == BleConnectionStatus.scanning &&
                          !hasLiveDevices) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => _continueWithoutBle(selectedBottle),
                          style: TextButton.styleFrom(
                            foregroundColor: _inkMuted,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                          ),
                          child: const Text(
                            'Continue without BLE',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingCircleButton extends StatelessWidget {
  const _FloatingCircleButton({
    required this.icon,
    required this.onTap,
    this.showActiveDot = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool showActiveDot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: const Color(0x180F172A),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                icon,
                color: const Color(0xFF111827),
                size: 22,
              ),
            ),
          ),
        ),
        if (showActiveDot)
          Positioned(
            right: 2,
            top: 2,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF2E78FA),
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}

class _ConnectPillButton extends StatelessWidget {
  const _ConnectPillButton({
    required this.status,
    required this.onPressed,
    this.labelOverride,
  });

  final BleConnectionStatus status;
  final VoidCallback onPressed;
  final String? labelOverride;

  @override
  Widget build(BuildContext context) {
    final isConnecting = status == BleConnectionStatus.connecting;
    final isConnected = status == BleConnectionStatus.connected;

    final colors = isConnected
        ? const [Color(0xFF10B981), Color(0xFF059669)]
        : const [Color(0xFF2E78FA), Color(0xFF1D5CE6)];

    final label = labelOverride ??
        switch (status) {
          BleConnectionStatus.scanning => 'Connect',
          BleConnectionStatus.connecting => 'Connecting...',
          BleConnectionStatus.connected => 'Connected',
        };

    return Container(
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: status == BleConnectionStatus.scanning ? onPressed : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                if (isConnecting)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                else
                  Icon(
                    isConnected
                        ? Icons.check_circle_rounded
                        : Icons.bluetooth_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white.withValues(alpha: isConnecting ? 0.45 : 1),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
