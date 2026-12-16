import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/coach_provider.dart';
import '../utils/constants.dart';

class CoachPlanWidget extends StatelessWidget {
  const CoachPlanWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CoachProvider>();
    final plan = provider.goalPlan;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (plan == null) {
      return const SizedBox.shrink();
    }

    final monthlyTarget = (plan['monthly_savings_target'] as num?)?.toDouble() ?? 0.0;
    final confidence = (plan['confidence'] as String?)?.toLowerCase() ?? 'medium';
    final planSummary = plan['plan_summary'] as String? ?? '';
    final breakdown = plan['monthly_breakdown'] as List? ?? [];

    Color confidenceColor;
    IconData confidenceIcon;
    switch (confidence) {
      case 'high':
        confidenceColor = AppColors.success;
        confidenceIcon = Icons.verified_user_rounded;
        break;
      case 'low':
        confidenceColor = AppColors.error;
        confidenceIcon = Icons.warning_amber_rounded;
        break;
      case 'medium':
      default:
        confidenceColor = AppColors.warning;
        confidenceIcon = Icons.info_outline_rounded;
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AI Plan Header & Confidence Badge
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'SAVINGS PLAN',
              style: AppTextStyles.labelCaps,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: confidenceColor.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: confidenceColor.withAlpha(77), width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(confidenceIcon, size: 12, color: confidenceColor),
                  const SizedBox(width: 4),
                  Text(
                    '${confidence.toUpperCase()} CONFIDENCE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: confidenceColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Main Target Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceCard : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? AppColors.surfaceBorder.withAlpha(77) : AppColors.lightBorder.withAlpha(128),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Monthly Savings Target',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey : AppColors.lightTextMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            AppStrings.currency,
                            style: AppTextStyles.displayNumber.copyWith(
                              fontSize: 24,
                              color: isDark ? Colors.white : AppColors.lightText,
                            ),
                          ),
                          Text(
                            monthlyTarget.toStringAsFixed(0),
                            style: AppTextStyles.displayNumber.copyWith(
                              fontSize: 36,
                              color: isDark ? Colors.white : AppColors.lightText,
                            ),
                          ),
                          Text(
                            '/mo',
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? Colors.grey : AppColors.lightTextMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryStart.withAlpha(26),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: AppColors.primaryStart,
                      size: 28,
                    ),
                  ),
                ],
              ),
              if (planSummary.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Divider(height: 1, thickness: 0.5),
                const SizedBox(height: 16),
                Text(
                  planSummary,
                  style: AppTextStyles.bodyStandard.copyWith(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Disclaimer Banner for Tier 2/3 (Self reported or partial)
        if (provider.dataSource != 'actual') ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.warning.withAlpha(20),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.warning.withAlpha(51),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.warning,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    provider.dataSource == 'self_reported'
                        ? 'Running on self-reported estimates. Log transactions to get hyper-precise actual insights.'
                        : 'Running on partial transaction logs. AI plans will automatically refine as more weeks are tracked.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.amber[100] : Colors.amber[900],
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Month-by-Month Horizontal Scroll
        const Text(
          'MONTHLY PROJECTIONS',
          style: AppTextStyles.labelCaps,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 175,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: breakdown.length,
            itemBuilder: (context, index) {
              final item = breakdown[index] as Map<String, dynamic>;
              final month = item['month'] as String? ?? 'Month';
              final saveVal = (item['save'] as num?)?.toDouble() ?? 0.0;
              final suggestedCuts = item['suggested_cuts'] as List? ?? [];
              final isProrated = item['is_prorated'] as bool? ?? false;
              final remainingDays = item['remaining_days'] as int? ?? 0;

              return Container(
                width: 210,
                margin: EdgeInsets.only(
                  left: index == 0 ? 0 : 12,
                  right: index == breakdown.length - 1 ? 0 : 0,
                ),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceCard : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isProrated
                        ? AppColors.primaryStart.withAlpha(77)
                        : (isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102)),
                    width: isProrated ? 1.2 : 0.8,
                  ),
                  boxShadow: isProrated
                      ? [
                          BoxShadow(
                            color: AppColors.primaryStart.withAlpha(15),
                            blurRadius: 10,
                            spreadRadius: 1,
                          )
                        ]
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            month,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isProrated)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primaryStart.withAlpha(31),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'PRORATED ($remainingDays d)',
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryStart,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        const Text(
                          AppStrings.currency,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryStart,
                          ),
                        ),
                        Text(
                          saveVal.toStringAsFixed(0),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryStart,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1, thickness: 0.5),
                    const SizedBox(height: 8),
                    Expanded(
                      child: suggestedCuts.isEmpty
                          ? const Text(
                              'Stay steady with your current spending habits to hit this target.',
                              style: TextStyle(fontSize: 10, color: Colors.grey, height: 1.3),
                            )
                          : ListView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: suggestedCuts.length.clamp(0, 2),
                              itemBuilder: (context, idx) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.only(top: 3, right: 4),
                                        child: CircleAvatar(
                                          radius: 2,
                                          backgroundColor: AppColors.primaryStart,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          suggestedCuts[idx] as String,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                                            height: 1.2,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
