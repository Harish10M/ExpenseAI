import '../widgets/home_privacy.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../services/monthly_stats.dart';
import '../utils/formatters.dart';

class WeeklySpendingCard extends StatelessWidget {
  const WeeklySpendingCard({
    super.key,
    required this.expenses,
    required this.onRange,
  });

  final List<Expense> expenses;
  final ValueChanged<DateTimeRange> onRange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hidden = HomePrivacy.of(context);
    final now = DateTime.now();
    final week = WeeklySpending.fromExpenses(expenses, now);
    final peak = week.daily.fold<double>(
      0,
      (max, day) => day > max ? day : max,
    );
    final colors = theme.colorScheme;
    final monday = now.day - now.weekday + 1;
    Future<void> chooseDay() async {
      final picked = await showModalBottomSheet<DateTime>(
        context: context,
        sheetAnimationStyle: AppMotion.sheet(context),
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: 7,
            itemBuilder: (ctx, i) {
              final date = DateTime(now.year, now.month, monday + i);
              return ListTile(
                title: Text(
                  hidden
                      ? 'MTWTFSS'[i]
                      : MaterialLocalizations.of(ctx).formatFullDate(date),
                ),
                subtitle: Text(
                  hidden
                      ? '•••'
                      : CurrencyFormatter.formatPrecise(week.daily[i]),
                ),
                onTap: () => Navigator.pop(ctx, date),
              );
            },
          ),
        ),
      );
      if (context.mounted && picked != null)
        onRange(DateTimeRange(start: picked, end: picked));
    }

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onRange(
          DateTimeRange(
            start: week.start,
            end: DateTime(now.year, now.month, monday + 6),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'This week',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerRight,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        HomePrivacy.mask(
                          context,
                          CurrencyFormatter.formatPrecise(week.total),
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    color: colors.primary,
                    semanticLabel: 'View this week’s expenses',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, bounds) {
                  final compact =
                      bounds.maxWidth < 7 * kMinInteractiveDimension;
                  final chart = Row(
                    children: [
                      for (final (i, value) in week.daily.indexed)
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final today = i == now.weekday - 1;
                              final date = DateTime(
                                now.year,
                                now.month,
                                monday + i,
                              );
                              return InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => onRange(
                                  DateTimeRange(start: date, end: date),
                                ),
                                child: Semantics(
                                  button: true,
                                  excludeSemantics: true,
                                  label: HomePrivacy.mask(
                                    context,
                                    '${MaterialLocalizations.of(context).formatFullDate(date)}, ${CurrencyFormatter.formatPrecise(value)}',
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        'MTWTFSS'[i],
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: today
                                                  ? colors.primary
                                                  : colors.onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        alignment: Alignment.center,
                                        height: MediaQuery.textScalerOf(
                                          context,
                                        ).scale(30),
                                        decoration: today
                                            ? BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: colors.primary,
                                              )
                                            : null,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            HomePrivacy.mask(
                                              context,
                                              '${date.day}',
                                            ),
                                            style: theme.textTheme.labelLarge
                                                ?.copyWith(
                                                  color: today
                                                      ? colors.onPrimary
                                                      : colors.onSurface,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      SizedBox(
                                        height: peak > 0 ? 44 : 4,
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          child: AnimatedContainer(
                                            duration: AppMotion.duration(
                                              context,
                                              AppMotion.chart,
                                            ),
                                            curve: AppMotion.curve,
                                            width: 18,
                                            height: value > 0 && peak > 0
                                                ? 4 + 40 * value / peak
                                                : 3,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              color: value > 0
                                                  ? colors.primary.withValues(
                                                      alpha: today ? 1 : .72,
                                                    )
                                                  : colors.onSurface.withValues(
                                                      alpha: .17,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  );
                  if (!compact) return chart;
                  return Semantics(
                    button: true,
                    label: 'Choose a day to view spending',
                    onTap: chooseDay,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: chooseDay,
                      child: ExcludeFocus(child: IgnorePointer(child: chart)),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
