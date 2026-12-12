import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../dashboard/data/hydration_service.dart';
import '../../water_tracker/presentation/water_provider.dart';

/// Resolved BLE GATT characteristics for reading live load-cell weight and sending scale commands.
class ResolvedBottleGatt {
  final BluetoothCharacteristic telemetry;
  final BluetoothCharacteristic? command;
  final BluetoothCharacteristic? intake;
  final bool isFloat32Weight;

  const ResolvedBottleGatt({
    required this.telemetry,
    this.command,
    this.intake,
    this.isFloat32Weight = false,
  });
}

/// Connection state machine for BLE scan and pairing.
enum BleConnectionStatus {
  scanning,
  connecting,
  connected,
}

/// Unified representation of a detected smart bottle (live BLE or preset edition).
class DiscoveredBottle {
  final String id;
  final String name;
  final String model;
  final int rssi;
  final int batteryPercent;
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
    required this.rssi,
    required this.batteryPercent,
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

  /// Matches either the `H20Hardware` (`0x180D`/`0x2A37`/`0xFF01`) or
  /// `H2O_Smart_Bottle` (`0xFF10`/`0xFF11`/`0xFF12`/`0xFF13`) GATT profiles.
  static ResolvedBottleGatt? resolveGattCharacteristics(
    List<BluetoothService> services,
  ) {
    BluetoothService? findService(Guid uuid) {
      for (final svc in services) {
        if (svc.uuid == uuid) return svc;
      }
      return null;
    }

    BluetoothCharacteristic? findChar(BluetoothService svc, Guid uuid) {
      for (final chr in svc.characteristics) {
        if (chr.uuid == uuid) return chr;
      }
      return null;
    }

    final scaleSvc = findService(BottleBleUuids.scaleService);
    if (scaleSvc != null) {
      var telem = findChar(scaleSvc, BottleBleUuids.scaleTelemetryChar);
      telem ??= scaleSvc.characteristics.cast<BluetoothCharacteristic?>().firstWhere(
            (c) => c != null && (c.properties.notify || c.properties.read),
            orElse: () => null,
          );
      if (telem != null) {
        return ResolvedBottleGatt(
          telemetry: telem,
          command: findChar(scaleSvc, BottleBleUuids.scaleCommandChar),
          isFloat32Weight: false,
        );
      }
    }

    final smartSvc = findService(BottleBleUuids.smartBottleService);
    if (smartSvc != null) {
      final weightChr = findChar(smartSvc, BottleBleUuids.smartBottleWeightChar);
      if (weightChr != null) {
        return ResolvedBottleGatt(
          telemetry: weightChr,
          command: findChar(smartSvc, BottleBleUuids.smartBottleCommandChar),
          intake: findChar(smartSvc, BottleBleUuids.smartBottleIntakeChar),
          isFloat32Weight: true,
        );
      }
    }

    final genericGap = Guid('00001800-0000-1000-8000-00805f9b34fb');
    final genericGatt = Guid('00001801-0000-1000-8000-00805f9b34fb');
    for (final svc in services) {
      if (svc.uuid == genericGap || svc.uuid == genericGatt) continue;
      for (final chr in svc.characteristics) {
        if (chr.properties.notify) {
          return ResolvedBottleGatt(telemetry: chr);
        }
      }
      for (final chr in svc.characteristics) {
        if (chr.properties.read) {
          return ResolvedBottleGatt(telemetry: chr);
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

  static final Guid _hydrationServiceUuid = BottleBleUuids.scaleService;
  static final Guid _smartBottleServiceUuid = BottleBleUuids.smartBottleService;

  static const List<DiscoveredBottle> _demoBottles = [
    DiscoveredBottle(
      id: 'H2O-PEARL-750',
      name: 'H2O Pearl Gold 750ml',
      model: 'Smart Hydration Bottle',
      rssi: -48,
      batteryPercent: 94,
      assetPath: 'assets/images/bottle_pearl_gold.png',
      homeAssetPath: 'assets/images/home_bottle_pearl_gold.png',
      openCapAssetPath: 'assets/images/bottle_pearl_open.png',
      swatchColor: Color(0xFFC9A66B),
    ),
    DiscoveredBottle(
      id: 'H2O-SKY-750',
      name: 'H2O Sky Alpine 750ml',
      model: 'Smart Hydration Bottle',
      rssi: -52,
      batteryPercent: 90,
      assetPath: 'assets/images/bottle_sky_alpine.png',
      homeAssetPath: 'assets/images/home_bottle_sky_alpine.png',
      swatchColor: Color(0xFF7CC6E8),
    ),
    DiscoveredBottle(
      id: 'H2O-NAVY-750',
      name: 'H2O Midnight Alpine 750ml',
      model: 'Smart Hydration Bottle',
      rssi: -58,
      batteryPercent: 86,
      assetPath: 'assets/images/bottle_navy_alpine.png',
      homeAssetPath: 'assets/images/home_bottle_navy_alpine.png',
      swatchColor: Color(0xFF16325C),
    ),
    DiscoveredBottle(
      id: 'H2O-ONYX-750',
      name: 'H2O Matte Onyx 750ml',
      model: 'Smart Hydration Bottle',
      rssi: -64,
      batteryPercent: 82,
      assetPath: 'assets/images/bottle_obsidian.png',
      homeAssetPath: 'assets/images/home_bottle_obsidian.png',
      swatchColor: Color(0xFF1E242D),
    ),
  ];

  late final PageController _pageController;
  late final AnimationController _pulseController;

  BleConnectionStatus _status = BleConnectionStatus.scanning;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  bool _isBluetoothOn = true;
  bool _bleScanActive = false;
  bool _showOpenCapPreview = false;
  bool _hasAutoFocusedLiveDevice = false;
  int _selectedIndex = 0;
  String? _statusError;

  final Map<String, DiscoveredBottle> _discoveredDevices = {};

  List<DiscoveredBottle> get _orderedBottles {
    final live = _discoveredDevices.values
        .where((b) => b.isLiveBle)
        .toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    final demo = _discoveredDevices.values.where((b) => !b.isLiveBle);
    return [...live, ...demo];
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.82);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    for (final bottle in _demoBottles) {
      _discoveredDevices[bottle.id] = bottle;
    }

    _initBluetoothAndScan();
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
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
    _bleScanActive = false;
    await _initBluetoothAndScan();
  }

  Future<void> _startBleScan() async {
    if (_bleScanActive) return;
    try {
      _bleScanActive = true;
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 25),
        androidUsesFineLocation: false,
      );
    } catch (err) {
      _bleScanActive = false;
      if (!mounted) return;
      final msg = err.toString();
      if (msg.contains('Location services') ||
          msg.contains('Permission') ||
          msg.contains('turned on')) {
        setState(() {
          _statusError = msg.replaceFirst('FlutterBluePlusException: ', '');
        });
      }
    } finally {
      _bleScanActive = false;
    }
  }

  Future<void> _initBluetoothAndScan() async {
    if (kIsWeb) return;
    try {
      final supported = await FlutterBluePlus.isSupported.catchError(
        (_) => false,
      );
      if (!supported || !mounted) return;

      await _adapterSubscription?.cancel();
      await _scanSubscription?.cancel();
      _statusError = null;

      _adapterSubscription = FlutterBluePlus.adapterState.listen(
        (state) {
          if (!mounted) return;
          final isOn = state == BluetoothAdapterState.on;
          final turnedOnNow = !_isBluetoothOn && isOn;
          setState(() {
            _isBluetoothOn = isOn;
            if (!isOn && state != BluetoothAdapterState.unknown) {
              _statusError =
                  'Bluetooth is turned off. Enable Bluetooth to detect your ESP32.';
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
        (results) {
          if (!mounted) return;
          bool addedLive = false;
          for (final r in results) {
            final deviceName = r.device.platformName.isNotEmpty
                ? r.device.platformName
                : r.advertisementData.advName;

            final upper = deviceName.toUpperCase();
            final matchesName = upper.contains('H2O') ||
                upper.contains('BOTTLE') ||
                upper.contains('AURA') ||
                upper.contains('HYDRATE') ||
                upper.contains('SCALE');
            final matchesUuid = r.advertisementData.serviceUuids
                    .contains(_hydrationServiceUuid) ||
                r.advertisementData.serviceUuids
                    .contains(_smartBottleServiceUuid);

            if (matchesName || matchesUuid) {
              final id = r.device.remoteId.str;
              final shortId = id.substring(0, math.min(8, id.length));
              final wasPresent = _discoveredDevices.containsKey(id);
              if (!wasPresent) addedLive = true;
              setState(() {
                _discoveredDevices[id] = DiscoveredBottle(
                  id: id,
                  name: deviceName.isNotEmpty
                      ? deviceName
                      : 'H2O Smart Bottle ($shortId)',
                  model: 'Live ESP32 Load-Cell Bottle',
                  rssi: r.rssi,
                  batteryPercent: 100,
                  assetPath: 'assets/images/bottle_sky_alpine.png',
                  homeAssetPath: 'assets/images/home_bottle_sky_alpine.png',
                  swatchColor: const Color(0xFF0EA5E9),
                  device: r.device,
                  isLiveBle: true,
                );
              });
            }
          }

          if (addedLive &&
              !_hasAutoFocusedLiveDevice &&
              _status == BleConnectionStatus.scanning &&
              _pageController.hasClients) {
            _hasAutoFocusedLiveDevice = true;
            _selectPage(0);
          }
        },
        onError: (_) {},
      );

      await _startBleScan();
    } catch (_) {
      _bleScanActive = false;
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

    _stopBleScanQuietly();
    setState(() {
      _status = BleConnectionStatus.connecting;
      _statusError = null;
      _showOpenCapPreview = bottle.openCapAssetPath != null;
    });

    try {
      if (bottle.isLiveBle && bottle.device != null) {
        final dev = bottle.device!;
        await dev.connect(
          license: License.nonprofit,
          timeout: const Duration(seconds: 12),
        );

        final services = await dev.discoverServices();
        final gatt = BleScanScreen.resolveGattCharacteristics(services);
        if (gatt == null) {
          await dev.disconnect().catchError((_) {});
          throw StateError(
            'Connected to ${bottle.name}, but no smart bottle weight service was found.',
          );
        }

        final container = _tryProviderContainer();
        if (container != null) {
          await container.read(waterBottleProvider.notifier).attachCharacteristic(
                gatt.telemetry,
                commandCharacteristic: gatt.command,
                intakeCharacteristic: gatt.intake,
                deviceName: bottle.name,
                isFloat32Weight: gatt.isFloat32Weight,
              );
        }
      } else {
        await Future.delayed(const Duration(milliseconds: 1100));
      }

      if (!mounted) return;

      setState(() {
        _status = BleConnectionStatus.connected;
      });

      HydrationService().updateTelemetry(
        deviceName: bottle.name,
        battery: bottle.isLiveBle ? null : bottle.batteryPercent,
        capacity: bottle.isLiveBle ? null : 750,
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
                            onTap: () =>
                                context.go('/onboarding/target-weight'),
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
                            showActiveDot: _isBluetoothOn &&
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
                      if (selectedBottle.isLiveBle) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            'LIVE BLE DETECTED • ${selectedBottle.rssi} dBm',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: Color(0xFF047857),
                            ),
                          ),
                        ),
                      ],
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
                    ],
                  ),
                ),

                // Swipeable Studio Bottle Showcase (peaks adjacent bottle on right)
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
                                          _status !=
                                              BleConnectionStatus.scanning)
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

                      // Compact Colorway / Device Swatch Selector Dots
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

                // Bottom White Elevated Card ("Pair Device" + description + Blue Connect Pill)
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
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
                          BleConnectionStatus.scanning => 'Pair Device',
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
                      const SizedBox(height: 10),
                      Text(
                        switch (_status) {
                          BleConnectionStatus.scanning =>
                            'Connect your device to unlock a smarter hydration experience. Follow the on-screen instructions to complete pairing.',
                          BleConnectionStatus.connecting =>
                            'Connecting wirelessly to ${selectedBottle.name}. Keep your smart bottle nearby...',
                          BleConnectionStatus.connected =>
                            '${selectedBottle.name} is paired and ready to sync live hydration data.',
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
                        const SizedBox(height: 12),
                        Text(
                          _statusError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFE11D48),
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      _ConnectPillButton(
                        status: _status,
                        onPressed: () => _connectToBottle(selectedBottle),
                      ),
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
  });

  final BleConnectionStatus status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isConnecting = status == BleConnectionStatus.connecting;
    final isConnected = status == BleConnectionStatus.connected;

    final colors = isConnected
        ? const [Color(0xFF10B981), Color(0xFF059669)]
        : const [Color(0xFF2E78FA), Color(0xFF1D5CE6)];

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
                    switch (status) {
                      BleConnectionStatus.scanning => 'Connect',
                      BleConnectionStatus.connecting => 'Connecting...',
                      BleConnectionStatus.connected => 'Connected',
                    },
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
