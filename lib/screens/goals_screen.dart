import '../services/money_plan.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../widgets/money_form.dart';
import '../utils/motion.dart';
import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/goal.dart';
import '../providers/goal_provider.dart';
import '../providers/settings_provider.dart';
import '../services/ai_service.dart';
import '../utils/constants.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  late final ConfettiController _confettiController;

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(
      duration: const Duration(milliseconds: 850),
    );
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  void _celebrateGoal() {
    if (!mounted) return;
    if (!MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      _confettiController.play();
    }
    HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsProvider>().currencySymbol;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: const Text('Savings goals'),
            actions: [
              IconButton.filledTonal(
                tooltip: 'New goal',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _showAddGoalSheet(context, currency),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Consumer<GoalProvider>(
            builder: (context, provider, _) {
              if (provider.isLoading) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryStart,
                    strokeWidth: 2,
                  ),
                );
              }
              if (provider.goals.isEmpty) {
                return _EmptyGoalsState(
                  onAdd: () => _showAddGoalSheet(context, currency),
                );
              }
              return RefreshIndicator(
                onRefresh: provider.load,
                color: AppColors.primaryStart,
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    _SummaryHeader(goals: provider.goals, currency: currency),
                    const SizedBox(height: 20),
                    ...provider.goals.map(
                      (goal) => _GoalCard(
                        goal: goal,
                        currency: currency,
                        onContribute: () => _showContributeSheet(
                          context,
                          goal,
                          provider,
                          currency,
                        ),
                        onDelete: () => _confirmDelete(context, goal, provider),
                        key: ValueKey(goal.id),
                        onAiCoach: () =>
                            _loadAiCoaching(context, goal, provider, currency),
                        aiCoaching: provider.aiCoachingFor(goal.id),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),

        // ── Confetti overlay ──────────────────────────────────────────────
        Align(
          alignment: Alignment.topCenter,
          child: ConfettiWidget(
            confettiController: _confettiController,
            blastDirectionality: BlastDirectionality.explosive,
            shouldLoop: false,
            colors: const [
              AppColors.primaryStart,
              AppColors.primaryEnd,
              Color(0xFFF59E0B),
              Color(0xFF10B981),
              Color(0xFFEF4444),
            ],
            numberOfParticles: 12,
            gravity: 0.3,
          ),
        ),
      ],
    );
  }

  Future<void> _loadAiCoaching(
    BuildContext context,
    FinancialGoal goal,
    GoalProvider provider,
    String currency,
  ) async {
    final now = DateTime.now();
    final daysLeft = goal.deadline.difference(now).inDays;
    final remaining = goal.remainingAmount;

    if (daysLeft <= 0) {
      provider.setAiCoaching(
        goal.id,
        '⚠️ This goal is overdue. Consider extending the deadline or increasing contributions.',
      );
      return;
    }

    final monthlySavingsNeeded = remaining / (daysLeft / 30.0);
    final dailySavingsNeeded = remaining / daysLeft;

    final prompt =
        '''
You are a friendly financial coach. A user has this savings goal:
- Goal: "${goal.title}"
- Target: $currency${goal.targetAmount.toStringAsFixed(0)}
- Saved so far: $currency${goal.currentAmount.toStringAsFixed(0)} (${(goal.progressPercent * 100).toInt()}%)
- Remaining: $currency${remaining.toStringAsFixed(0)}
- Deadline: ${DateFormat('d MMM yyyy').format(goal.deadline)} ($daysLeft days left)
- Monthly savings needed: $currency${monthlySavingsNeeded.toStringAsFixed(0)}
- Daily savings needed: $currency${dailySavingsNeeded.toStringAsFixed(0)}

Give a SHORT (2-3 sentences) motivational coaching message. Include specific numbers. Be concise and friendly.
''';

    provider.setAiCoaching(goal.id, '⏳ Getting AI advice...');
    try {
      final advice = await AIService.generateText(prompt);
      provider.setAiCoaching(
        goal.id,
        advice ?? 'Keep going! You\'re making progress.',
      );
    } catch (_) {
      provider.setAiCoaching(
        goal.id,
        'Save $currency${monthlySavingsNeeded.toStringAsFixed(0)}/month or $currency${dailySavingsNeeded.toStringAsFixed(0)}/day to hit your goal on time!',
      );
    }
  }

  void _showAddGoalSheet(BuildContext context, String currency) {
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddGoalSheet(currency: currency),
    );
  }

  void _showContributeSheet(
    BuildContext context,
    FinancialGoal goal,
    GoalProvider provider,
    String currency,
  ) {
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ContributeSheet(
        goal: goal,
        currency: currency,
        onContribute: (amount, note) async {
          final wasComplete = goal.isCompleted;
          final ok = await provider.addContribution(
            goalId: goal.id,
            amount: amount,
            note: note,
          );
          if (mounted && ok && !wasComplete) {
            final updated = provider.goals
                .where((g) => g.id == goal.id)
                .firstOrNull;
            if (updated != null && updated.progressPercent >= 1.0) {
              _celebrateGoal();
            } else {
              HapticFeedback.lightImpact();
            }
          }
          return ok;
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    FinancialGoal goal,
    GoalProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete Goal?',
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Are you sure you want to delete "${goal.title}"? All contributions will also be deleted.',
            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Delete',
                style: TextStyle(
                  color: AppColors.accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await provider.deleteGoal(goal.id);
    }
  }
}

// ── Summary header ─────────────────────────────────────────────────────────

class _SummaryHeader extends StatelessWidget {
  final List<FinancialGoal> goals;
  final String currency;
  const _SummaryHeader({required this.goals, required this.currency});

  @override
  Widget build(BuildContext context) {
    final active = goals.where((g) => !g.isCompleted).length;
    final completed = goals.where((g) => g.isCompleted).length;
    final totalTarget = goals.fold<double>(0, (s, g) => s + g.targetAmount);
    final totalSaved = goals.fold<double>(0, (s, g) => s + g.currentAmount);

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total saved',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$currency${totalSaved.toStringAsFixed(2)}',
              style: theme.textTheme.displaySmall,
            ),
          ),
          const SizedBox(height: 16),
          ProgressTrack(
            value: totalTarget > 0
                ? (totalSaved / totalTarget).clamp(0.0, 1.0)
                : 0,
            height: 9,
            label: 'Total saved',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text('Target $currency${totalTarget.toStringAsFixed(2)}'),
              Text('$active active · $completed complete'),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _planGoal(BuildContext context, FinancialGoal goal) async {
  final data = context.read<ExpenseProvider>();
  final goals = context.read<GoalProvider>();
  final plan = data.plan;
  final message = ScaffoldMessenger.of(context);
  if (plan == null || goals.isLoading || goals.error != null) {
    message.showSnackBar(
      const SnackBar(content: Text('Refresh your goals and try again.')),
    );
    return;
  }
  final now = DateTime.now();
  final ids = goals.goals.where((g) => !g.isCompleted).map((g) => g.id).toSet();
  final assigned = plan.assignments(now, ids);
  final current = assigned[goal.id] ?? 0;
  final other = assigned.values.fold<int>(0, (a, b) => a + b) - current;
  final period = plan.period(
    now,
    data.expenses,
    (context.read<BudgetProvider>().totalMonthlyBudget * 100).round(),
  );
  if (period.budget <= 0) {
    message.showSnackBar(
      const SnackBar(content: Text('Set a budget on Home first.')),
    );
    return;
  }
  final result = await moneyForm(
    context,
    'Plan this payday',
    ['Amount for ${goal.title}'],
    [(current / 100).toStringAsFixed(2)],
    (v) {
      final n = paise(v.first);
      if (n == null) return 'Enter an amount or zero to remove the plan.';
      if (n + other > period.budget) return 'This exceeds your cycle budget.';
      return null;
    },
    help:
        '${money(plan.reserve)} reserved · ${money(plan.reserve - other - current)} unassigned. This is for this cycle only. No contribution will be recorded.',
  );
  if (result == null || !context.mounted) return;
  final n = paise(result.first)!;
  final reserve = other + n > plan.reserve ? other + n : plan.reserve;
  if (reserve > plan.reserve &&
      !await agree(
        context,
        'Increase savings reserve?',
        'Reserve ${money(reserve)} per cycle. This leaves ${money(period.dailyAfter(reserve - plan.reserve))} per day this cycle. The goal assignment ends on reset.',
        'Increase reserve',
      ))
    return;
  if (!context.mounted) return;
  try {
    if (data.plan != plan ||
        plan.cycleKey(DateTime.now()) != plan.cycleKey(now) ||
        !goals.goals.any((g) => g.id == goal.id && !g.isCompleted))
      throw StateError('Plan changed');
    await data.changePlan((p) {
      p.reserve = reserve;
      p.assign(now, ids, goal.id, n);
    });
    if (context.mounted)
      message.showSnackBar(
        SnackBar(
          content: SavedMessage(
            'Plan saved · ${money(reserve - other - n)} unassigned',
          ),
        ),
      );
  } catch (_) {
    if (context.mounted)
      message.showSnackBar(
        const SnackBar(
          content: Text('Could not update the plan. Reopen it and try again.'),
        ),
      );
  }
}

class _GoalCard extends StatefulWidget {
  final FinancialGoal goal;
  final String currency;
  final VoidCallback onContribute;
  final VoidCallback onDelete;

  final VoidCallback onAiCoach;
  final String? aiCoaching;

  const _GoalCard({
    required this.goal,
    required this.currency,
    required this.onContribute,
    required this.onDelete,
    super.key,
    required this.onAiCoach,
    this.aiCoaching,
  });

  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  bool _expanded = false;
  Color get _goalColor {
    try {
      return Color(int.parse('FF${widget.goal.colorHex}', radix: 16));
    } catch (_) {
      return AppColors.primaryStart;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goal = widget.goal;
    final daysLeft = goal.daysRemaining;
    final pct = (goal.progressPercent * 100).toInt();

    final count = contributionCount(
      DateTime.now(),
      goal.deadline,
      goal.frequency,
    );
    final unit = goal.frequency == 'weekly' ? 'week' : 'month';
    String rate(int n) =>
        '${widget.currency}${((goal.remainingAmount * 100 / n).ceil() / 100).toStringAsFixed(2)}';
    final targetSpeedText = goal.isCompleted || count == 0
        ? ''
        : '${rate(count)} / $unit';
    final progressWidget = ProgressTrack(
      value: goal.progressPercent,
      height: 8,
      color: _goalColor,
      background: _goalColor.withValues(alpha: .1),
      label: '${goal.title} saved',
    );
    return AnimatedSize(
      duration: AppMotion.duration(context, AppMotion.page),
      curve: AppMotion.curve,
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: goal.isCompleted
                ? _goalColor.withValues(alpha: 0.5)
                : cs.outline.withValues(alpha: isDark ? 0.2 : 0.1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.03 : 0.01),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _expanded = !_expanded);
              },
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _goalColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _iconFromName(goal.iconName),
                        color: _goalColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  goal.title,
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (goal.isCompleted)
                                const Text(
                                  '🎉',
                                  style: TextStyle(fontSize: 16),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            goal.isCompleted
                                ? 'Goal completed!'
                                : daysLeft <= 0
                                ? 'Overdue'
                                : '$daysLeft days left • ${DateFormat('d MMM').format(goal.deadline)}',
                            style: TextStyle(
                              color: daysLeft <= 0 && !goal.isCompleted
                                  ? AppColors.accent
                                  : cs.onSurface.withValues(alpha: 0.5),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (targetSpeedText.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _goalColor.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _goalColor.withValues(alpha: 0.15),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        goal.frequency == 'weekly'
                                            ? Icons.rotate_right_rounded
                                            : Icons.calendar_today_rounded,
                                        size: 10,
                                        color: _goalColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        targetSpeedText,
                                        style: TextStyle(
                                          color: _goalColor,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${widget.currency}${goal.currentAmount.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: _goalColor,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          '/ ${widget.currency}${goal.targetAmount.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.4),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── Progress bar ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  progressWidget,
                  if (count > 1 && !goal.isCompleted)
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Contribution preview'),
                          content: Text(
                            'With $count contributions left, plan for ${rate(count)} per $unit. If you skip one, the remaining ${count - 1} rise to ${rate(count - 1)} each. No savings have been recorded.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('What if I skip one?'),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    '$pct% saved',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.45),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            // ── Expanded section ─────────────────────────────────────────
            if (_expanded) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!goal.isCompleted &&
                        context.watch<ExpenseProvider?>()?.plan != null)
                      TextButton.icon(
                        icon: const Icon(Icons.event_note_outlined),
                        label: const Text('Plan this payday'),
                        onPressed: () => _planGoal(context, goal),
                      ),
                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.add_rounded,
                            label: 'Contribute',
                            color: _goalColor,
                            onTap: widget.onContribute,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.psychology_rounded,
                            label: 'AI Coach',
                            color: AppColors.primaryEnd,
                            onTap: widget.onAiCoach,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ActionButton(
                          icon: Icons.delete_outline_rounded,
                          label: '',
                          color: AppColors.accent,
                          onTap: widget.onDelete,
                          iconOnly: true,
                        ),
                      ],
                    ),

                    // AI coaching
                    if (widget.aiCoaching != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primaryStart.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.primaryStart.withValues(
                              alpha: 0.2,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('🤖 ', style: TextStyle(fontSize: 14)),
                            Expanded(
                              child: Text(
                                widget.aiCoaching!,
                                style: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.85),
                                  fontSize: 13,
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _iconFromName(String name) {
    const map = {
      'savings': Icons.savings_rounded,
      'home': Icons.home_rounded,
      'car': Icons.directions_car_rounded,
      'school': Icons.school_rounded,
      'flight': Icons.flight_rounded,
      'health': Icons.favorite_rounded,
      'shopping': Icons.shopping_bag_rounded,
      'business': Icons.business_center_rounded,
      'emergency': Icons.emergency_rounded,
      'phone': Icons.phone_android_rounded,
    };
    return map[name] ?? Icons.savings_rounded;
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool iconOnly;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: 10,
          horizontal: iconOnly ? 12 : 16,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            if (!iconOnly && label.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Add goal bottom sheet ──────────────────────────────────────────────────

class _AddGoalSheet extends StatefulWidget {
  final String currency;
  const _AddGoalSheet({required this.currency});

  @override
  State<_AddGoalSheet> createState() => _AddGoalSheetState();
}

class _AddGoalSheetState extends State<_AddGoalSheet> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  DateTime _deadline = DateTime.now().add(const Duration(days: 180));
  String _selectedIcon = 'savings';
  String _selectedColor = '7C3AED';
  String _selectedFrequency = 'monthly';
  bool _isSaving = false;

  static const _icons = [
    ('savings', Icons.savings_rounded),
    ('home', Icons.home_rounded),
    ('car', Icons.directions_car_rounded),
    ('school', Icons.school_rounded),
    ('flight', Icons.flight_rounded),
    ('health', Icons.favorite_rounded),
    ('shopping', Icons.shopping_bag_rounded),
    ('business', Icons.business_center_rounded),
    ('emergency', Icons.emergency_rounded),
    ('phone', Icons.phone_android_rounded),
  ];

  static const _colors = [
    '7C3AED',
    '06B6D4',
    'EF4444',
    '10B981',
    'F59E0B',
    '8B5CF6',
    'EC4899',
    '3B82F6',
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) return;
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) return;

    setState(() => _isSaving = true);
    final provider = context.read<GoalProvider>();
    await provider.addGoal(
      FinancialGoal(
        id: '',
        userId: '',
        title: _titleCtrl.text.trim(),
        targetAmount: amount,
        currentAmount: 0,
        deadline: _deadline,
        iconName: _selectedIcon,
        colorHex: _selectedColor,
        createdAt: DateTime.now(),
        frequency: _selectedFrequency,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'New Goal',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            // Title
            _TextField(
              controller: _titleCtrl,
              label: 'Goal title',
              hint: 'e.g. Emergency Fund',
            ),
            const SizedBox(height: 14),

            // Amount
            _TextField(
              controller: _amountCtrl,
              label: 'Target amount (${widget.currency})',
              hint: 'e.g. 50000',
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 14),

            // Deadline
            Text(
              'Deadline',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _deadline,
                  firstDate: DateTime.now().add(const Duration(days: 1)),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
                );
                if (picked != null) {
                  setState(() => _deadline = picked);
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('d MMMM yyyy').format(_deadline),
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Tracking Frequency (Weekly vs Monthly)
            Text(
              'Track Money Saved By',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.onSurface.withValues(alpha: 0.06)),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedFrequency = 'weekly');
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: AppMotion.duration(context),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selectedFrequency == 'weekly'
                              ? AppColors.primaryStart
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _selectedFrequency == 'weekly'
                              ? [
                                  BoxShadow(
                                    color: AppColors.primaryStart.withValues(
                                      alpha: 0.3,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            'Week',
                            style: TextStyle(
                              color: _selectedFrequency == 'weekly'
                                  ? Colors.white
                                  : cs.onSurface.withValues(alpha: 0.7),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedFrequency = 'monthly');
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: AppMotion.duration(context),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selectedFrequency == 'monthly'
                              ? AppColors.primaryStart
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _selectedFrequency == 'monthly'
                              ? [
                                  BoxShadow(
                                    color: AppColors.primaryStart.withValues(
                                      alpha: 0.3,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            'Month',
                            style: TextStyle(
                              color: _selectedFrequency == 'monthly'
                                  ? Colors.white
                                  : cs.onSurface.withValues(alpha: 0.7),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Icon picker
            Text(
              'Icon',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _icons.map((e) {
                final selected = e.$1 == _selectedIcon;
                return InkWell(
                  onTap: () => setState(() => _selectedIcon = e.$1),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primaryStart.withValues(alpha: 0.15)
                          : cs.onSurface.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: selected
                          ? Border.all(color: AppColors.primaryStart, width: 2)
                          : null,
                    ),
                    child: Icon(
                      e.$2,
                      color: selected
                          ? AppColors.primaryStart
                          : cs.onSurface.withValues(alpha: 0.5),
                      size: 20,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Color picker
            Text(
              'Color',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _colors.map((hex) {
                final color = Color(int.parse('FF$hex', radix: 16));
                final selected = hex == _selectedColor;
                return InkWell(
                  onTap: () => setState(() => _selectedColor = hex),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: cs.onSurface, width: 3)
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Create Goal',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Contribute sheet ───────────────────────────────────────────────────────

class _ContributeSheet extends StatefulWidget {
  final FinancialGoal goal;
  final String currency;
  final Future<bool> Function(double amount, String? note) onContribute;

  const _ContributeSheet({
    required this.goal,
    required this.currency,
    required this.onContribute,
  });

  @override
  State<_ContributeSheet> createState() => _ContributeSheetState();
}

class _ContributeSheetState extends State<_ContributeSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final amount = paise(_amountCtrl.text);
    if (amount == null || amount <= 0) {
      setState(() => _issue = 'Enter a positive amount.');
      return;
    }
    setState(() {
      _isSaving = true;
      _issue = null;
    });
    final ok = await widget.onContribute(
      amount / 100,
      _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isSaving = false;
        _issue = 'Could not save. Check goal history before retrying.';
      });
    }
  }

  String? _issue;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add Contribution',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              widget.goal.title,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.5),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),
            _TextField(
              controller: _amountCtrl,
              label: 'Amount (${widget.currency})',
              hint: '0',
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            _TextField(
              controller: _noteCtrl,
              label: 'Note (optional)',
              hint: 'e.g. Monthly savings transfer',
            ),
            if (_issue != null)
              Semantics(
                liveRegion: true,
                child: Text(_issue!, style: TextStyle(color: cs.error)),
              ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Save',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ────────────────────────────────────────────────────────────

class _EmptyGoalsState extends StatelessWidget {
  const _EmptyGoalsState({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(
              Icons.savings_outlined,
              size: 54,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 20),
            Text(
              'What are you saving for?',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            Text(
              'Set a target, then record each contribution to see how much is left.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Create a goal'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboardType;
  final bool autofocus;

  const _TextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: cs.onSurface.withValues(alpha: 0.6),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          autofocus: autofocus,
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.35),
              fontWeight: FontWeight.w500,
            ),
            filled: true,
            fillColor: cs.onSurface.withValues(alpha: 0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }
}
