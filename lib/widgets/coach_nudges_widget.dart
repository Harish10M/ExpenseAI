import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/coach_provider.dart';
import '../utils/constants.dart';

class CoachNudgesWidget extends StatelessWidget {
  const CoachNudgesWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CoachProvider>();
    final data = provider.weeklyNudges;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (data == null) {
      return const SizedBox.shrink();
    }

    final nudges = data['nudges'] as List? ?? [];
    final streakMessage = data['streak_message'] as String? ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (nudges.isNotEmpty) ...[
          const Text(
            'WEEKLY COACH NUDGES',
            style: AppTextStyles.labelCaps,
          ),
          const SizedBox(height: 12),
        ],

        // Streak Message Bubble
        if (streakMessage.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primaryStart.withAlpha(20),
                  AppColors.primaryEnd.withAlpha(20),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.primaryStart.withAlpha(38),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                const Text(
                  '🔥',
                  style: TextStyle(fontSize: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    streakMessage,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white.withAlpha(230) : AppColors.lightText,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Nudges List or Premium Checkmark State
        if (nudges.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F2E1E) : const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? const Color(0xFF1E5235) : const Color(0xFFC8E6C9),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E5235) : const Color(0xFFC8E6C9),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.success,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    "You're spending within your averages this week. Keep it up! 🎯",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white.withAlpha(230) : AppColors.lightText,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ...nudges.map((nudgeItem) {
            final item = nudgeItem as Map<String, dynamic>;
          final tip = item['tip'] as String? ?? '';
          final potentialSaving = (item['potential_saving'] as num?)?.toDouble() ?? 0.0;

          // Deduce icon based on tip keywords
          IconData tipIcon = Icons.lightbulb_outline_rounded;
          Color iconColor = AppColors.primaryStart;

          final lowercaseTip = tip.toLowerCase();
          if (lowercaseTip.contains('food') || lowercaseTip.contains('dine') || lowercaseTip.contains('eat') || lowercaseTip.contains('restaurant')) {
            tipIcon = Icons.restaurant_rounded;
            iconColor = AppColors.food;
          } else if (lowercaseTip.contains('cab') || lowercaseTip.contains('uber') || lowercaseTip.contains('travel') || lowercaseTip.contains('ride') || lowercaseTip.contains('commute')) {
            tipIcon = Icons.directions_car_rounded;
            iconColor = AppColors.transport;
          } else if (lowercaseTip.contains('movie') || lowercaseTip.contains('show') || lowercaseTip.contains('sub') || lowercaseTip.contains('netflix') || lowercaseTip.contains('spotify')) {
            tipIcon = Icons.subscriptions_rounded;
            iconColor = AppColors.entertainment;
          } else if (lowercaseTip.contains('shop') || lowercaseTip.contains('amazon') || lowercaseTip.contains('clothes') || lowercaseTip.contains('buy')) {
            tipIcon = Icons.shopping_bag_rounded;
            iconColor = AppColors.shopping;
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceCard : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: iconColor.withAlpha(26),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    tipIcon,
                    color: iconColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tip,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white.withAlpha(230) : AppColors.lightText,
                          height: 1.4,
                        ),
                      ),
                      if (potentialSaving > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.trending_down_rounded,
                              color: AppColors.success,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Save up to ₹${potentialSaving.toStringAsFixed(0)} / wk',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.success,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 16),
      ],
    );
  }
}
