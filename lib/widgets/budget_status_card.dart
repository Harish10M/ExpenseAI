import '../widgets/home_privacy.dart';
import '../services/money_plan.dart';
import 'money_form.dart';
import '../utils/motion.dart';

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
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    HomePrivacy.mask(
                      context,
                      hasLimit
                          ? '${CurrencyFormatter.formatPrecise(remaining.abs())} ${overBudget ? 'over budget' : 'left in budget'}'
                          : budgetAvailable
                          ? 'No monthly budget set'
                          : 'Budget status unavailable',
                    ),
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
                builder: (context, value, _) => ExcludeSemantics(
                  excluding: HomePrivacy.of(context),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(6),
                    color: overBudget ? colors.error : colors.primary,
                    backgroundColor: colors.onSurface.withValues(alpha: .15),
                    semanticsLabel: 'Budget used',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                HomePrivacy.mask(
                  context,
                  '${CurrencyFormatter.formatPrecise(spent)} of ${CurrencyFormatter.formatPrecise(budget)} spent',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (showDaily && period != null) DailyAmounts(period!),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showPurchasePreview(BuildContext context, PlanPeriod plan) {
  int? amount = 0;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final dates = DateFormat('d MMM');
        final left = plan.left - (amount ?? 0);
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              22,
              20,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'What if I spend…',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'You have ${money(plan.daily)} per day until ${dates.format(plan.end)}. Try a price to see what changes.',
                ),
                const SizedBox(height: 16),
                TextField(
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Purchase amount',
                    prefixText: '${CurrencyFormatter.symbol} ',
                    errorText: amount == null ? 'Enter a valid amount' : null,
                  ),
                  onChanged: (v) => update(
                    () => amount = v.trim().isEmpty
                        ? 0
                        : paise(v, decimalComma: true),
                  ),
                ),
                const SizedBox(height: 16),
                if (amount != null && amount! > 0)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      left < 0
                          ? '${money(-left)} over plan'
                          : 'After buying it, you’d have ${money(plan.dailyAfter(amount!))} per day.',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        color: left < 0
                            ? Theme.of(ctx).colorScheme.error
                            : Theme.of(ctx).colorScheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Bills and savings stay set aside. This won’t add an expense.',
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class DailyAmounts extends StatelessWidget {
  const DailyAmounts(this.period, {super.key, this.interactive = true});
  final bool interactive;
  final PlanPeriod period;
  @override
  Widget build(BuildContext context) {
    final p = period;
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final target = p.reserve > 0;
    final hidden = HomePrivacy.of(context);
    final canPreview = interactive && !hidden && p.budget > 0;
    Widget lineDetail(String label, int value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(label),
          Text(money(value), style: t.textTheme.titleSmall),
        ],
      ),
    );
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
            HomePrivacy.mask(context, '${money(amount)}/day'),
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
          HomePrivacy.mask(
            context,
            '${p.days} ${p.days == 1 ? "day" : "days"} left · Resets ${DateFormat("d MMM").format(p.end)}',
          ),
          style: t.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        line(
          target ? 'Without saving' : 'Daily budget',
          p.dailyFull,
          accent: !target,
        ),
        if (target)
          line(
            HomePrivacy.mask(context, 'To save ${money(p.reserve)}'),
            p.daily,
            accent: true,
          ),
        if (interactive && p.budget > 0)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: canPreview
                    ? () => showPurchasePreview(context, p)
                    : null,
                child: const Text('Try a purchase'),
              ),
              TextButton(
                onPressed: hidden
                    ? null
                    : () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        useSafeArea: true,
                        builder: (ctx) => SafeArea(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Until payday',
                                  style: t.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 12),
                                lineDetail(
                                  'Budget remaining',
                                  p.budget - p.spent,
                                ),
                                if (p.pending > 0)
                                  lineDetail('Unpaid bills', p.pending),
                                if (target)
                                  lineDetail('Savings target', p.reserve),
                                const Divider(),
                                lineDetail('Available to spend', p.left),
                                const SizedBox(height: 16),
                                if (p.forecast case final estimate?) ...[
                                  lineDetail(
                                    estimate >= 0
                                        ? 'Estimated savings'
                                        : 'Estimated shortfall',
                                    estimate.abs(),
                                  ),
                                  const Text(
                                    'Based on your spending pace, counting each planned bill once.',
                                  ),
                                ] else
                                  const Text(
                                    'Your savings estimate appears after three days.',
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                child: const Text('Budget details'),
              ),
            ],
          ),
        if (target && p.left < 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              HomePrivacy.mask(
                context,
                'You’re ${money(-p.left)} short of your target after recorded spending and bills.',
              ),
              style: t.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
