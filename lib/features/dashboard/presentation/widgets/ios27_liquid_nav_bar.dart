import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      icon: Icons.favorite_rounded,
    ),
    (
      label: 'Sharing',
      activeIcon: Icons.group_rounded,
      icon: Icons.group_rounded,
    ),
    (
      label: 'Profile',
      activeIcon: Icons.account_circle_rounded,
      icon: Icons.account_circle_rounded,
    ),
  ];

  late final AnimationController _ticker;
  double _currentPos = 0.0;
  double _targetPos = 0.0;
  double _velocity = 0.0;
  bool _isDragging = false;
  bool _movedDuringPointer = false;
  int? _activePointerId;
  int _lastNotifiedTab = 0;
  double _dragStartGlobalX = 0.0;
  double _dragStartPos = 0.0;

  @override
  void initState() {
    super.initState();
    _currentPos = widget.selectedIndex.toDouble();
    _targetPos = _currentPos;
    _lastNotifiedTab = widget.selectedIndex;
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
      _lastNotifiedTab = widget.selectedIndex;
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
    const stiffness = 0.11;
    const damping = 0.80;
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

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointerId != null) return;
    setState(() {
      _activePointerId = event.pointer;
      _isDragging = true;
      _movedDuringPointer = false;
      _lastNotifiedTab = widget.selectedIndex;
      _dragStartGlobalX = event.position.dx;
      _dragStartPos = _currentPos;
    });
    _ticker.stop();
  }

  void _selectTabWithHaptic(int tabIndex) {
    if (tabIndex == _lastNotifiedTab && tabIndex == widget.selectedIndex) {
      return;
    }
    if (tabIndex != _lastNotifiedTab) {
      _lastNotifiedTab = tabIndex;
      HapticFeedback.lightImpact();
    }
    if (tabIndex != widget.selectedIndex) {
      widget.onSelect(tabIndex);
    }
  }

  void _handlePointerMove(PointerMoveEvent event, double slotWidth) {
    if (!_isDragging || event.pointer != _activePointerId || slotWidth <= 0) {
      return;
    }
    final dx = event.position.dx - _dragStartGlobalX;
    if (dx.abs() > 4.0) {
      _movedDuringPointer = true;
    }
    final nextPos = (_dragStartPos + (dx / slotWidth)).clamp(-0.04, 2.04);
    final nextVel = nextPos - _currentPos;
    final previewTab = nextPos.round().clamp(0, _tabs.length - 1);
    setState(() {
      _velocity = nextVel;
      _currentPos = nextPos;
    });
    if (_movedDuringPointer && previewTab != _lastNotifiedTab) {
      _selectTabWithHaptic(previewTab);
    }
  }

  void _handlePointerEnd(
    int pointer,
    double localX,
    double totalWidth,
  ) {
    if (!_isDragging || pointer != _activePointerId) return;
    final int snapped;
    if (!_movedDuringPointer && totalWidth > 0) {
      snapped = ((localX / totalWidth) * _tabs.length)
          .floor()
          .clamp(0, _tabs.length - 1);
    } else {
      snapped = _currentPos.round().clamp(0, _tabs.length - 1);
    }
    setState(() {
      _activePointerId = null;
      _isDragging = false;
      _targetPos = snapped.toDouble();
    });
    _ensureRunning();
    _selectTabWithHaptic(snapped);
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (!_isDragging || event.pointer != _activePointerId) return;
    final snapped = _currentPos.round().clamp(0, _tabs.length - 1);
    setState(() {
      _activePointerId = null;
      _isDragging = false;
      _targetPos = snapped.toDouble();
    });
    _ensureRunning();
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
        padding: const EdgeInsets.fromLTRB(56, 0, 56, 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Container(
              height: 68,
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
                      Color.fromRGBO(255, 255, 255, 0.90),
                      Color.fromRGBO(255, 255, 255, 0.80),
                      Color.fromRGBO(255, 255, 255, 0.88),
                    ],
                  ),
                  border: Border.all(
                    color: const Color.fromRGBO(255, 255, 255, 0.96),
                    width: 1.0,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                        final totalWidth = constraints.maxWidth;
                        final tabWidth = totalWidth / _tabs.length;
                        final glossShift =
                            ((_currentPos - 1.0) * 0.35 + _velocity * 1.4)
                                .clamp(-0.7, 0.7);

                        return Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: _handlePointerDown,
                          onPointerMove: (e) => _handlePointerMove(e, tabWidth),
                          onPointerUp: (e) => _handlePointerEnd(
                            e.pointer,
                            e.localPosition.dx,
                            totalWidth,
                          ),
                          onPointerCancel: _handlePointerCancel,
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
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: _isDragging
                                              ? const [
                                                  Color.fromRGBO(
                                                      248, 251, 255, 0.88),
                                                  Color.fromRGBO(
                                                      218, 234, 254, 0.68),
                                                ]
                                              : const [
                                                  Color.fromRGBO(
                                                      236, 244, 255, 0.78),
                                                  Color.fromRGBO(
                                                      214, 230, 252, 0.62),
                                                ],
                                        ),
                                        border: Border.all(
                                          color: _isDragging
                                              ? const Color.fromRGBO(
                                                  255, 255, 255, 0.98)
                                              : const Color.fromRGBO(
                                                  226, 238, 255, 0.90),
                                          width: 0.9,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: _isDragging
                                                ? const Color.fromRGBO(
                                                    10, 132, 255, 0.22)
                                                : const Color.fromRGBO(
                                                    10, 132, 255, 0.12),
                                            blurRadius: _isDragging ? 22 : 12,
                                            offset: Offset(
                                                0, _isDragging ? 8 : 3),
                                          ),
                                        ],
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          gradient: LinearGradient(
                                            begin: Alignment(
                                                -0.8 + glossShift, -1.0),
                                            end: Alignment(
                                                0.8 + glossShift, 0.6),
                                            stops: const [0.0, 0.45, 1.0],
                                            colors: [
                                              Color.fromRGBO(255, 255, 255,
                                                  _isDragging ? 0.65 : 0.45),
                                              Color.fromRGBO(255, 255, 255,
                                                  _isDragging ? 0.22 : 0.12),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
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
                                      : const Color(0xFF111216);

                                  return Expanded(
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
                                              size: 23,
                                              color: color,
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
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
                                  );
                                }),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
              ),
            ),
          ),
        ),
      ),
    ),
    ),
    );
  }
}
