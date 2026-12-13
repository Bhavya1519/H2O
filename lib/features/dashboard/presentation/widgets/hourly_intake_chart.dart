import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/hydration_service.dart';

/// Glassmorphic hourly intake rhythm chart displaying real drinking consistency.
class HourlyIntakeChart extends StatelessWidget {
  final List<HourlyIntake> history;
  final double progressRatio;

  const HourlyIntakeChart({
    super.key,
    required this.history,
    this.progressRatio = 0.0,
  });

  String get _statusText {
    if (history.isEmpty) return 'No Data';
    if (progressRatio >= 1.0) return 'Goal Met';
    if (progressRatio >= 0.5) return 'On Track';
    return 'Starting';
  }

  Color get _statusColor {
    if (history.isEmpty) return AppColors.textMuted;
    if (progressRatio >= 1.0) return AppColors.emeraldAccent;
    if (progressRatio >= 0.5) return AppColors.cyanAccent;
    return AppColors.primaryBlue;
  }

  @override
  Widget build(BuildContext context) {
    final maxAmount = history.isEmpty
        ? 0
        : history.map((e) => e.amountMl).reduce(math.max);
    final statusColor = _statusColor;

    return GlassmorphicCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Title & Dynamic Pace Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HOURLY RHYTHM',
                      style: AppTypography.metricCaption.copyWith(
                        color: AppColors.textCyanHighlight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Intake Distribution',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      history.isEmpty
                          ? Icons.hourglass_empty_rounded
                          : Icons.bolt_rounded,
                      size: 14,
                      color: statusColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _statusText,
                      style: AppTypography.labelSmall.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          if (history.isEmpty)
            SizedBox(
              height: 110,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.water_drop_outlined,
                      size: 28,
                      color: AppColors.textMuted.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No hydration logged yet today',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Log a sip or connect your BLE bottle to track hourly intake.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SizedBox(
              height: 130,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: history.map((item) {
                    final ratio =
                        maxAmount > 0 ? (item.amountMl / maxAmount) : 0.0;
                    final barHeight = (ratio * 80).clamp(12.0, 80.0);
                    final isPeak = item.amountMl == maxAmount;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${item.amountMl}',
                            style: AppTypography.labelSmall.copyWith(
                              fontSize: 9,
                              color: isPeak
                                  ? AppColors.cyanAccent
                                  : AppColors.textMuted,
                              fontWeight:
                                  isPeak ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 22,
                            height: barHeight,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              gradient: isPeak
                                  ? AppColors.liquidGradient
                                  : LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        AppColors.primaryBlue
                                            .withValues(alpha: 0.6),
                                        const Color(0xFFE2E8F0),
                                      ],
                                    ),
                              boxShadow: isPeak
                                  ? [
                                      BoxShadow(
                                        color: AppColors.cyanAccent
                                            .withValues(alpha: 0.4),
                                        blurRadius: 12,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.label,
                            style: AppTypography.labelSmall.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
