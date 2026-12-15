import '../services/money_plan.dart';
import 'money_form.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import '../utils/formatters.dart';

class BudgetStatusCard extends StatelessWidget {
  const BudgetStatusCard({
    super.key,
    required this.spent,
    this.period,
    this.showDaily = true,
    required this.budget,
    this.onSetBudget,
    this.budgetAvailable = true,
  });

  final PlanPeriod? period;
  final bool showDaily;
  final double spent;
  final double budget;
  final VoidCallback? onSetBudget;
  final bool budgetAvailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final hasLimit = budgetAvailable && budget > 0;
    final remaining = budget - spent;
    final overBudget = remaining < 0;
    final progress = hasLimit ? (spent / budget).clamp(0.0, 1.0) : 0.0;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onSetBudget,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      hasLimit
                          ? '${CurrencyFormatter.formatPrecise(remaining.abs())} ${overBudget ? 'over budget' : 'left in budget'}'
                          : budgetAvailable
                          ? 'No monthly budget set'
                          : 'Budget status unavailable',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: hasLimit && overBudget
                            ? colors.error
                            : colors.onSurface,
                      ),
                    ),
                  ),
                  if (onSetBudget != null)
                    TextButton(
                      onPressed: onSetBudget,
                      child: Text(
                        hasLimit || !budgetAvailable
                            ? 'Edit budget'
                            : 'Set budget',
                      ),
                    ),
                ],
              ),
              if (hasLimit) ...[
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: reduceMotion ? progress : 0.0,
                    end: progress,
                  ),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(6),
                    color: overBudget ? colors.error : colors.primary,
                    backgroundColor: colors.onSurface.withValues(alpha: .15),
                    semanticsLabel: 'Budget used',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${CurrencyFormatter.formatPrecise(spent)} of ${CurrencyFormatter.formatPrecise(budget)} spent',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (showDaily && period != null) DailyAmounts(period!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DailyAmounts extends StatelessWidget {
  const DailyAmounts(this.period, {super.key});
  final PlanPeriod period;
  @override
  Widget build(BuildContext context) {
    final p = period;
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final target = p.reserve > 0;
    Widget line(String label, int amount, {bool accent = false}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 3,
        children: [
          Text(label, style: t.textTheme.bodyMedium),
          Text(
            '${money(amount)}/day',
            style: t.textTheme.titleMedium?.copyWith(
              color: accent ? cs.primary : cs.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          '${p.days} ${p.days == 1 ? "day" : "days"} left · Resets ${DateFormat("d MMM").format(p.end)}',
          style: t.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (p.pending > 0)
          Text(
            '${money(p.pending)} set aside for bills',
            style: t.textTheme.bodySmall,
          ),
        line(
          target ? 'Without saving' : 'Daily budget',
          p.dailyFull,
          accent: !target,
        ),
        if (target) line('To save ${money(p.reserve)}', p.daily, accent: true),
        if (target && p.left < 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'You’re ${money(-p.left)} short of your target after recorded spending and bills.',
              style: t.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
