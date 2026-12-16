import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/coach_provider.dart';
import '../providers/gamification_provider.dart';
import '../widgets/coach_goal_setup_widget.dart';
import '../widgets/coach_plan_widget.dart';
import '../widgets/coach_nudges_widget.dart';
import '../widgets/coach_streak_widget.dart';
import '../widgets/coach_path_widget.dart';
import '../utils/constants.dart';

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  bool _isEditingGoal = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CoachProvider>().loadData(
        gamification: context.read<GamificationProvider>(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CoachProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AI SAVINGS COACH',
          style: AppTextStyles.labelCaps,
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          if (provider.currentGoal != null && !_isEditingGoal)
            IconButton(
              icon: const Icon(Icons.edit_note_rounded, size: 28),
              onPressed: () {
                setState(() {
                  _isEditingGoal = true;
                });
              },
              tooltip: 'Edit Savings Goal',
            ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(provider, isDark),
      ),
    );
  }

  Widget _buildBody(CoachProvider provider, bool isDark) {
    // 1. Loading State (first load, when no goal exists yet)
    if (provider.isLoading && provider.currentGoal == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              color: AppColors.primaryStart,
              strokeWidth: 3,
            ),
            SizedBox(height: 20),
            Text(
              'Consulting your AI Coach...',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Designing savings plans & scanning trends',
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    // 2. Onboarding / Setup State (or Editing State)
    if (provider.currentGoal == null || _isEditingGoal) {
      return CoachGoalSetupWidget(
        isEditing: _isEditingGoal,
        onCancel: _isEditingGoal
            ? () {
                setState(() {
                  _isEditingGoal = false;
                });
              }
            : null,
      );
    }

    final goal = provider.currentGoal!;
    final difference = goal.deadline.difference(DateTime.now()).inDays;
    final monthsLeft = (difference / 30.0).ceil();

    // 3. Main Coach Dashboard
    return RefreshIndicator(
      onRefresh: () async {
        await provider.loadData(
          gamification: context.read<GamificationProvider>(),
          forceRefresh: true,
        );
      },
      color: AppColors.primaryStart,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Celebratory Auto-Upgrade Banner
            if (provider.isUpgradedBannerVisible) ...[
              _buildUpgradeBanner(provider, isDark),
              const SizedBox(height: 16),
            ],

            // Active Goal Hero Card
            _buildGoalHeroCard(goal, monthsLeft, provider, isDark),
            if (provider.dataSource == 'self_reported' || provider.dataSource == 'partial') ...[
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Estimated plan — updates as you log more expenses',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: isDark ? Colors.white60 : Colors.grey[600],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),

            // Monthly roadmap and interactive path
            const CoachPathWidget(),

            // Plan Loading State (e.g. while generating new plan)
            if (provider.isLoading && provider.goalPlan == null) ...[
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    children: [
                      CircularProgressIndicator(
                        color: AppColors.primaryStart,
                        strokeWidth: 2,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Generating Savings Action Plan...',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              // Savings Plan & Projections
              const CoachPlanWidget(),
            ],

            // Weekly Nudges
            if (provider.isLoading && provider.weeklyNudges == null) ...[
              const SizedBox(height: 20),
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              ),
            ] else ...[
              const CoachNudgesWidget(),
            ],

            // Savings Streak Milestone Progression
            const CoachStreakWidget(),

            const SizedBox(height: 60),
          ],
        ),
      ),
    );
  }

  Widget _buildGoalHeroCard(dynamic goal, int monthsLeft, CoachProvider provider, bool isDark) {
    final plan = provider.goalPlan;
    final confidence = plan != null ? ((plan['confidence'] as String?)?.toLowerCase() ?? 'medium') : 'medium';
    final monthlySavingsTarget = plan != null && plan['monthly_savings_target'] != null
        ? (plan['monthly_savings_target'] as num).toDouble()
        : (goal.monthlySavingsTarget ?? 0.0);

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

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryStart, AppColors.primaryMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryStart.withAlpha(77),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(51),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'ACTIVE TARGET',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withAlpha(242),
                    letterSpacing: 1,
                  ),
                ),
              ),
              Row(
                children: [
                  if (plan != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: confidenceColor.withAlpha(64),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: confidenceColor.withAlpha(128),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(confidenceIcon, size: 11, color: confidenceColor),
                          const SizedBox(width: 4),
                          Text(
                            confidence.toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: confidenceColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  const Icon(Icons.calendar_month_rounded, color: Colors.white70, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    '$monthsLeft Mo Left',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            goal.goalName,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Target: ',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withAlpha(204),
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                AppStrings.currency,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                goal.targetAmount.toStringAsFixed(0),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.savings_outlined,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                'Save ₹${monthlySavingsTarget.toStringAsFixed(0)} / month',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpgradeBanner(CoachProvider provider, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.error, AppColors.primaryStart],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.error.withAlpha(41),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Text(
                    '⚡',
                    style: TextStyle(fontSize: 20),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'COACH AUTO-UPGRADED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                onPressed: () {
                  provider.dismissUpgradeBanner();
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'You logged 4+ weeks of real transaction data! Your AI Coach has upgraded from self-reported estimates to precise transaction analysis.',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
