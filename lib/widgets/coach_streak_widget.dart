import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/coach_provider.dart';
import '../utils/constants.dart';

class CoachStreakWidget extends StatelessWidget {
  const CoachStreakWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CoachProvider>();
    final streak = provider.streakCount;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final monthlySavingsTarget = provider.goalPlan?['monthly_savings_target'] != null
        ? (provider.goalPlan!['monthly_savings_target'] as num).toDouble()
        : (provider.currentGoal?.monthlySavingsTarget ?? 0.0);
    final weeklyTarget = monthlySavingsTarget / 4.0;
    final progressPercent = weeklyTarget > 0 ? (provider.thisWeekSavedAmount / weeklyTarget) * 100 : 0.0;
    Color targetColor;
    if (progressPercent >= 100) {
      targetColor = AppColors.success;
    } else if (progressPercent >= 50) {
      targetColor = AppColors.warning;
    } else {
      targetColor = AppColors.error;
    }

    // Define next milestone
    double progress = 0.0;
    String milestoneText = 'Next milestone: 4 Weeks';
    String milestoneRewardText = '+200 XP & Bronze Reward';

    if (streak < 4) {
      progress = streak / 4.0;
      milestoneText = '4-Week Milestone';
      milestoneRewardText = '+200 XP Milestone Bonus';
    } else if (streak < 8) {
      progress = (streak - 4) / 4.0;
      milestoneText = '8-Week Milestone';
      milestoneRewardText = '+500 XP Milestone Bonus';
    } else if (streak < 12) {
      progress = (streak - 8) / 4.0;
      milestoneText = '12-Week Milestone';
      milestoneRewardText = '+1000 XP & "Consistent Saver" Badge';
    } else {
      progress = 1.0;
      milestoneText = 'All Milestones Unlocked!';
      milestoneRewardText = 'Grand Saver Status Achieved! 🔥';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SAVINGS STREAK',
          style: AppTextStyles.labelCaps,
        ),
        const SizedBox(height: 12),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceCard : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102),
            ),
          ),
          child: Column(
            children: [
              // Main Streak Row
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Flame Counter inside a beautiful progress ring
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 80,
                        height: 80,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 72,
                              height: 72,
                              child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 6,
                                backgroundColor: (isDark ? Colors.grey[800] : Colors.grey[200])!,
                                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accent),
                                strokeCap: StrokeCap.round,
                              ),
                            ),
                            // Inner content
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text(
                                  '🔥',
                                  style: TextStyle(fontSize: 24),
                                ),
                                Text(
                                  '$streak',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "This week's target:\n₹${weeklyTarget.toStringAsFixed(0)}",
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: targetColor,
                          height: 1.25,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                  const SizedBox(width: 20),

                  // Explanatory Text
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$streak Week Savings Streak',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'You maintain your streak by logging enough savings to meet 1/4 of your monthly target every week.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.grey[400] : AppColors.lightTextMuted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 16),

              // Milestone Target
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        milestoneText,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        milestoneRewardText,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    streak >= 12 ? '100%' : '${(progress * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Visual Roadmaps of Milestones (4, 8, 12 weeks)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildMilestoneCheck(
                    week: 4,
                    label: '4 Wks',
                    reward: '+200 XP',
                    isUnlocked: streak >= 4,
                    isDark: isDark,
                  ),
                  _buildMilestoneDivider(isUnlocked: streak >= 8, isDark: isDark),
                  _buildMilestoneCheck(
                    week: 8,
                    label: '8 Wks',
                    reward: '+500 XP',
                    isUnlocked: streak >= 8,
                    isDark: isDark,
                  ),
                  _buildMilestoneDivider(isUnlocked: streak >= 12, isDark: isDark),
                  _buildMilestoneCheck(
                    week: 12,
                    label: '12 Wks',
                    reward: '🔥 Badge',
                    isUnlocked: streak >= 12,
                    isDark: isDark,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildMilestoneCheck({
    required int week,
    required String label,
    required String reward,
    required bool isUnlocked,
    required bool isDark,
  }) {
    return Column(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: isUnlocked
                ? AppColors.accent.withAlpha(31)
                : (isDark ? Colors.black.withAlpha(51) : Colors.grey[100]),
            shape: BoxShape.circle,
            border: Border.all(
              color: isUnlocked ? AppColors.accent : (isDark ? Colors.grey[800] : Colors.grey[300])!,
              width: 1.5,
            ),
          ),
          child: Center(
            child: isUnlocked
                ? const Icon(Icons.check_rounded, color: AppColors.accent, size: 20)
                : Text(
                    '$week',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white60 : Colors.grey[600],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(
          reward,
          style: TextStyle(
            fontSize: 9,
            color: isUnlocked ? AppColors.accent : Colors.grey,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildMilestoneDivider({required bool isUnlocked, required bool isDark}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Container(
          height: 2,
          color: isUnlocked
              ? AppColors.accent
              : (isDark ? Colors.grey[800] : Colors.grey[300]),
        ),
      ),
    );
  }
}
