import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Exact Flutter port of the iOS 27 Liquid Glass bottom navigation bar from
/// apple-health-ios27-preview.html: frosted translucent pill with top specular
/// rim, draggable glass lens with spring physics & velocity stretch.
class Ios27LiquidNavBar extends StatefulWidget {
  const Ios27LiquidNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  State<Ios27LiquidNavBar> createState() => _Ios27LiquidNavBarState();
}

class _Ios27LiquidNavBarState extends State<Ios27LiquidNavBar>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    (
      label: 'Hydration',
      activeIcon: Icons.favorite_rounded,
      icon: Icons.favorite_border_rounded,
    ),
    (
      label: 'Sharing',
      activeIcon: Icons.group_rounded,
      icon: Icons.group_outlined,
    ),
    (
      label: 'Profile',
      activeIcon: Icons.account_circle_rounded,
      icon: Icons.account_circle_outlined,
    ),
  ];

  late final AnimationController _ticker;
  double _currentPos = 0.0;
  double _targetPos = 0.0;
  double _velocity = 0.0;
  bool _isDragging = false;
  double _dragStartPos = 0.0;
  double _dragDeltaX = 0.0;

  @override
  void initState() {
    super.initState();
    _currentPos = widget.selectedIndex.toDouble();
    _targetPos = _currentPos;
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant Ios27LiquidNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && !_isDragging) {
      _targetPos = widget.selectedIndex.toDouble();
      _ensureRunning();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureRunning() {
    if (!_ticker.isAnimating) {
      _ticker.repeat();
    }
  }

  void _onTick() {
    if (_isDragging) return;
    const stiffness = 0.20;
    const damping = 0.72;
    final force = (_targetPos - _currentPos) * stiffness;
    _velocity = (_velocity + force) * damping;
    _currentPos += _velocity;

    if ((_targetPos - _currentPos).abs() < 0.001 &&
        _velocity.abs() < 0.001) {
      _currentPos = _targetPos;
      _velocity = 0.0;
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  void _handleDragStart(DragStartDetails details) {
    setState(() {
      _isDragging = true;
      _dragStartPos = _currentPos;
      _dragDeltaX = 0.0;
    });
    _ticker.stop();
  }

  void _handleDragUpdate(DragUpdateDetails details, double slotWidth) {
    if (!_isDragging || slotWidth <= 0) return;
    _dragDeltaX += details.delta.dx;
    final nextPos =
        (_dragStartPos + (_dragDeltaX / slotWidth)).clamp(-0.02, 2.02);
    setState(() {
      _velocity = nextPos - _currentPos;
      _currentPos = nextPos;
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    final snapped = _currentPos.round().clamp(0, _tabs.length - 1);
    setState(() {
      _isDragging = false;
      _targetPos = snapped.toDouble();
    });
    _ensureRunning();
    if (snapped != widget.selectedIndex) {
      widget.onSelect(snapped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nearestIndex = _currentPos.round().clamp(0, _tabs.length - 1);
    final speedStretch = (_velocity.abs() * 0.45).clamp(0.0, 0.10);
    final scaleX = (_isDragging ? 1.05 : 1.0) + speedStretch;
    final scaleY = _isDragging ? 1.05 : (1.0 - speedStretch * 0.30);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(15, 23, 42, 0.11),
                blurRadius: 36,
                offset: Offset(0, 14),
              ),
              BoxShadow(
                color: Color.fromRGBO(15, 23, 42, 0.06),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.55, 1.0],
                    colors: [
                      Color.fromRGBO(255, 255, 255, 0.72),
                      Color.fromRGBO(246, 248, 253, 0.54),
                      Color.fromRGBO(255, 255, 255, 0.66),
                    ],
                  ),
                  border: Border.all(
                    color: const Color.fromRGBO(255, 255, 255, 0.85),
                    width: 1.0,
                  ),
                ),
                child: Stack(
                  children: [
                    // Specular top rim shimmer matching `.liquid-glass-rim`
                    Positioned(
                      top: 0,
                      left: 19,
                      right: 19,
                      height: 1.5,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              stops: [0.04, 0.28, 0.50, 0.72, 0.96],
                              colors: [
                                Colors.transparent,
                                Color.fromRGBO(255, 255, 255, 0.65),
                                Color.fromRGBO(255, 255, 255, 0.92),
                                Color.fromRGBO(255, 255, 255, 0.65),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final tabWidth = constraints.maxWidth / _tabs.length;

                        return GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: _handleDragStart,
                          onHorizontalDragUpdate: (d) =>
                              _handleDragUpdate(d, tabWidth),
                          onHorizontalDragEnd: _handleDragEnd,
                          child: Stack(
                            children: [
                              // Draggable & spring-animated Liquid Glass Lens Pill
                              Positioned(
                                left: _currentPos * tabWidth,
                                top: 0,
                                bottom: 0,
                                width: tabWidth,
                                child: Transform.scale(
                                  scaleX: scaleX,
                                  scaleY: scaleY,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: _isDragging
                                            ? const [
                                                Color.fromRGBO(
                                                    255, 255, 255, 0.84),
                                                Color.fromRGBO(
                                                    210, 230, 255, 0.64),
                                              ]
                                            : const [
                                                Color.fromRGBO(
                                                    218, 233, 254, 0.72),
                                                Color.fromRGBO(
                                                    196, 220, 253, 0.52),
                                              ],
                                      ),
                                      border: Border.all(
                                        color: _isDragging
                                            ? const Color.fromRGBO(
                                                255, 255, 255, 0.98)
                                            : const Color.fromRGBO(
                                                255, 255, 255, 0.85),
                                        width: 1.0,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _isDragging
                                              ? const Color.fromRGBO(
                                                  10, 132, 255, 0.18)
                                              : const Color.fromRGBO(
                                                  10, 132, 255, 0.10),
                                          blurRadius: _isDragging ? 22 : 12,
                                          offset: Offset(
                                              0, _isDragging ? 8 : 3),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                children: List.generate(_tabs.length, (i) {
                                  final item = _tabs[i];
                                  final isActive = i == nearestIndex;
                                  final color = isActive
                                      ? const Color(0xFF0A84FF)
                                      : const Color(0xFF16181D);

                                  return Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _targetPos = i.toDouble();
                                        _ensureRunning();
                                        widget.onSelect(i);
                                      },
                                      child: Center(
                                        child: AnimatedScale(
                                          duration:
                                              const Duration(milliseconds: 140),
                                          scale: (isActive && _isDragging)
                                              ? 1.05
                                              : 1.0,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                isActive
                                                    ? item.activeIcon
                                                    : item.icon,
                                                size: 22,
                                                color: color,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                item.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  height: 1.1,
                                                  fontWeight: isActive
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: color,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
