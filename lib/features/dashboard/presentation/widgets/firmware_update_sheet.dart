import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/utils/esp_firmware_image.dart';
import '../../../water_tracker/presentation/water_provider.dart';
import '../../data/hydration_service.dart';

/// Modal bottom sheet showing BLE firmware version status, OTA readiness,
/// bundled ESP32 firmware verification, and live Bluetooth OTA update progress.
class FirmwareUpdateSheet extends ConsumerStatefulWidget {
  final HydrationService service;

  const FirmwareUpdateSheet({
    super.key,
    required this.service,
  });

  static Future<void> show(
    BuildContext context, {
    required HydrationService service,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FirmwareUpdateSheet(service: service),
    );
  }

  @override
  ConsumerState<FirmwareUpdateSheet> createState() =>
      _FirmwareUpdateSheetState();
}

class _FirmwareUpdateSheetState extends ConsumerState<FirmwareUpdateSheet> {
  static const Color _inkPrimary = Color(0xFF0F172A);
  static const Color _inkMuted = Color(0xFF64748B);
  static const Color _appleBlue = Color(0xFF1A84F0);
  static const Color _pillGrey = Color(0xFFF1F4F9);
  static const Color _emerald = Color(0xFF059669);
  static const Color _amber = Color(0xFFD97706);
  static const Color _roseError = Color(0xFFE11D48);

  EspFirmwareImage? _bundledImage;
  bool _loadingBundle = true;

  @override
  void initState() {
    super.initState();
    _loadBundledFirmware();
  }

  Future<void> _loadBundledFirmware() async {
    try {
      final data =
          await rootBundle.load(WaterBottleNotifier.defaultFirmwareAssetPath);
      final parsed = EspFirmwareImage.tryParse(data.buffer.asUint8List());
      if (!mounted) return;
      setState(() {
        _bundledImage = parsed;
        _loadingBundle = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBundle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottleState =
        ref.watch(waterBottleProvider).value ?? const WaterBottleState();
    final notifier = ref.read(waterBottleProvider.notifier);

    final isBleConnected = bottleState.isBleConnected;
    final fw = bottleState.firmwareVersion ?? widget.service.firmwareVersion;
    final bundled = _bundledImage;
    final updateAvailable = bundled != null &&
        EspFirmwareImage.isUpdateAvailable(
          deviceVersion: fw,
          targetVersion: bundled.version,
        );

    String badgeText;
    Color badgeBg;
    Color badgeFg;
    if (bottleState.otaStage == BleOtaStage.succeeded ||
        bottleState.otaStage == BleOtaStage.rebooting) {
      badgeText =
          bottleState.otaStage == BleOtaStage.rebooting ? 'Rebooting' : 'Updated';
      badgeBg = const Color(0xFFD1FAE5);
      badgeFg = _emerald;
    } else if (bottleState.otaStage == BleOtaStage.failed) {
      badgeText = 'Failed';
      badgeBg = const Color(0xFFFFE4E6);
      badgeFg = _roseError;
    } else if (bottleState.isOtaInProgress) {
      badgeText = 'Updating';
      badgeBg = const Color(0xFFE0F2FE);
      badgeFg = _appleBlue;
    } else if (!isBleConnected) {
      badgeText = 'Standby';
      badgeBg = _pillGrey;
      badgeFg = _inkMuted;
    } else if (!bottleState.isOtaSupported) {
      badgeText = 'USB Once';
      badgeBg = const Color(0xFFFEF3C7);
      badgeFg = _amber;
    } else if (updateAvailable) {
      badgeText = 'v${bundled.version} Ready';
      badgeBg = const Color(0xFFE0F2FE);
      badgeFg = _appleBlue;
    } else {
      badgeText = 'Up to date';
      badgeBg = const Color(0xFFE0F2FE);
      badgeFg = _appleBlue;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Bottle Firmware Update',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _inkPrimary,
                  ),
                ),
                TextButton(
                  onPressed: bottleState.isOtaInProgress
                      ? null
                      : () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _pillGrey,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBleConnected
                              ? (bottleState.connectedDeviceName ??
                                  'Smart Bottle')
                              : (widget.service.lastPairedDeviceName ??
                                  'Bottle Offline'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isBleConnected
                              ? 'Installed firmware: ${fw ?? "Unknown"}'
                              : (widget.service.hasPreviousSync
                                  ? 'Last synced ${widget.service.previousSyncAgeLabel()} • Pair bottle to check updates.'
                                  : 'Connect your bottle via BLE to check firmware.'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _inkMuted,
                          ),
                        ),
                        if (bundled != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Bundled OTA image: v${bundled.version} (${(bundled.sizeBytes / 1024).toStringAsFixed(0)} KB)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (bottleState.isOtaInProgress ||
                bottleState.otaStage == BleOtaStage.rebooting) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: bottleState.otaStage == BleOtaStage.preparing
                      ? null
                      : bottleState.otaProgress.clamp(0.0, 1.0),
                  backgroundColor: _pillGrey,
                  valueColor: const AlwaysStoppedAnimation<Color>(_appleBlue),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                bottleState.otaStatusMessage ?? 'Updating firmware...',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _inkPrimary,
                ),
              ),
            ] else if (bottleState.otaStage == BleOtaStage.succeeded) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  bottleState.otaStatusMessage ??
                      'Firmware updated over Bluetooth! Reconnect when ready.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _emerald,
                  ),
                ),
              ),
            ] else if (bottleState.otaStage == BleOtaStage.failed &&
                bottleState.otaError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE4E6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  bottleState.otaError!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _roseError,
                  ),
                ),
              ),
            ] else if (isBleConnected && !bottleState.isOtaSupported) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'This board is running pre-OTA firmware without the 0xFF20 OTA service. Flash the new OTA build once over USB, and every future update will run purely over Bluetooth.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF92400E),
                    height: 1.35,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _buildPrimaryAction(
              context: context,
              bottleState: bottleState,
              notifier: notifier,
              bundled: bundled,
              updateAvailable: updateAvailable,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryAction({
    required BuildContext context,
    required WaterBottleState bottleState,
    required WaterBottleNotifier notifier,
    required EspFirmwareImage? bundled,
    required bool updateAvailable,
  }) {
    final isBleConnected = bottleState.isBleConnected;

    if (!isBleConnected) {
      return SizedBox(
        height: 48,
        child: ElevatedButton(
          onPressed: () {
            Navigator.pop(context);
            context.go('/ble-scan');
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _appleBlue,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          child: Text(
            bottleState.otaStage == BleOtaStage.succeeded
                ? 'Reconnect BLE Bottle'
                : 'Pair BLE Bottle',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (bottleState.isOtaInProgress ||
        bottleState.otaStage == BleOtaStage.rebooting) {
      return SizedBox(
        height: 48,
        child: ElevatedButton(
          onPressed: null,
          style: ElevatedButton.styleFrom(
            backgroundColor: _appleBlue,
            disabledBackgroundColor: const Color(0xFFCBD5E1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          child: Text(
            bottleState.otaStage == BleOtaStage.rebooting
                ? 'Bottle Rebooting...'
                : 'Updating Firmware...',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (!bottleState.isOtaSupported || _loadingBundle || bundled == null) {
      return SizedBox(
        height: 48,
        child: ElevatedButton(
          onPressed: () => Navigator.pop(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: _appleBlue,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          child: const Text(
            'Close',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    final actionLabel = bottleState.otaStage == BleOtaStage.failed
        ? 'Retry Update (v${bundled.version})'
        : (updateAvailable
            ? 'Update to v${bundled.version} Over Bluetooth'
            : 'Reinstall v${bundled.version} Over Bluetooth');

    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () =>
            notifier.performBleOtaUpdate(firmwareBytes: bundled.bytes),
        icon: const Icon(Icons.system_update_rounded, size: 18),
        label: Text(
          actionLabel,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _appleBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
      ),
    );
  }
}
