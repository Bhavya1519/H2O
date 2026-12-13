import 'package:flutter/material.dart';

/// Preset mobile device viewports for the built-in debug preview frame.
enum PreviewDevicePreset {
  iphone16Pro('iPhone 16 Pro', 402, 874, 48, true),
  pixel9('Pixel 9', 412, 915, 36, false),
  full('Full Screen', 0, 0, 0, false);

  const PreviewDevicePreset(
    this.label,
    this.width,
    this.height,
    this.cornerRadius,
    this.hasDynamicIsland,
  );

  final String label;
  final double width;
  final double height;
  final double cornerRadius;
  final bool hasDynamicIsland;
}

/// Wraps the running app in an interactive iPhone / Android bezel frame when
/// running on Web/Desktop in debug mode so you can inspect the exact mobile UI
/// in Chrome or VS Code's Simple Browser.
class MobilePreviewFrame extends StatefulWidget {
  const MobilePreviewFrame({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<MobilePreviewFrame> createState() => _MobilePreviewFrameState();
}

class _MobilePreviewFrameState extends State<MobilePreviewFrame> {
  PreviewDevicePreset _preset = PreviewDevicePreset.iphone16Pro;

  @override
  Widget build(BuildContext context) {
    if (_preset == PreviewDevicePreset.full) {
      return Stack(
        children: [
          widget.child,
          Positioned(
            right: 12,
            top: 12,
            child: _PreviewSwitcherBar(
              selected: _preset,
              onChanged: (p) => setState(() => _preset = p),
            ),
          ),
        ],
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFFE5EAF2),
        child: Stack(
          children: [
            Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 24,
                  ),
                  child: Container(
                    width: _preset.width + 20,
                    height: _preset.height + 20,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius:
                          BorderRadius.circular(_preset.cornerRadius + 8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 42,
                          offset: const Offset(0, 18),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(_preset.cornerRadius),
                      child: SizedBox(
                        width: _preset.width,
                        height: _preset.height,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: MediaQuery(
                                data: MediaQueryData(
                                  size: Size(_preset.width, _preset.height),
                                  devicePixelRatio: 3.0,
                                  padding: EdgeInsets.only(
                                    top: _preset.hasDynamicIsland ? 44 : 28,
                                    bottom: 20,
                                  ),
                                ),
                                child: widget.child,
                              ),
                            ),
                            if (_preset.hasDynamicIsland)
                              Positioned(
                                top: 10,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    width: 118,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: Colors.black,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 16,
              top: 14,
              child: _PreviewSwitcherBar(
                selected: _preset,
                onChanged: (p) => setState(() => _preset = p),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewSwitcherBar extends StatelessWidget {
  const _PreviewSwitcherBar({
    required this.selected,
    required this.onChanged,
  });

  final PreviewDevicePreset selected;
  final ValueChanged<PreviewDevicePreset> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      elevation: 4,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: PreviewDevicePreset.values.map((preset) {
            final active = preset == selected;
            return GestureDetector(
              onTap: () => onChanged(preset),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active ? const Color(0xFF1A84F0) : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  preset.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
