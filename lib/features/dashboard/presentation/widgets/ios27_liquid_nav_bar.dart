import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// iOS 27 Liquid Glass floating capsule navigation dock with a smoothly gliding
/// translucent active glass lens and 4 clean navigation tabs.
class Ios27LiquidNavBar extends StatelessWidget {
  const Ios27LiquidNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _tabs = [
    (
      label: 'Home',
      activeIcon: Icons.home_rounded,
      icon: Icons.home_outlined,
    ),
    (
      label: 'Stats',
      activeIcon: Icons.bar_chart_rounded,
      icon: Icons.bar_chart_outlined,
    ),
    (
      label: 'Reminders',
      activeIcon: Icons.notifications_rounded,
      icon: Icons.notifications_none_rounded,
    ),
    (
      label: 'Profile',
      activeIcon: Icons.person_rounded,
      icon: Icons.person_outline_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        height: 70,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(36),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F3D7A).withValues(alpha: 0.14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.55),
              blurRadius: 8,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.78),
                    const Color(0xFFE7F2FF).withValues(alpha: 0.66),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.88),
                  width: 1.3,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tabWidth = constraints.maxWidth / _tabs.length;

                  return Stack(
                    children: [
                      // Gliding Liquid Glass Active Lens Pill
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        left: selectedIndex * tabWidth,
                        top: 0,
                        bottom: 0,
                        width: tabWidth,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.96),
                                const Color(0xFFDCEEFF).withValues(alpha: 0.86),
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.95),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF007AFF)
                                    .withValues(alpha: 0.14),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Interactive Tab Icons & Labels
                      Row(
                        children: List.generate(_tabs.length, (i) {
                          final item = _tabs[i];
                          final isSelected = i == selectedIndex;
                          final color = isSelected
                              ? const Color(0xFF007AFF)
                              : const Color(0xFF28426B);

                          return Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onSelect(i),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSelected ? item.activeIcon : item.icon,
                                      size: 21,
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
                                        fontWeight: isSelected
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
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

