import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../services/monthly_stats.dart';
import '../utils/formatters.dart';
import '../utils/motion.dart';
import 'home_privacy.dart';

class WeeklySpendingCard extends StatefulWidget {
  const WeeklySpendingCard({
    super.key,
    required this.expenses,
    required this.onRange,
  });

  final List<Expense> expenses;
  final ValueChanged<DateTimeRange> onRange;

  @override
  State<WeeklySpendingCard> createState() => _WeeklySpendingCardState();
}

class _WeeklySpendingCardState extends State<WeeklySpendingCard> {
  DateTime? _selected;
  DateTime? _weekStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = DateTime.now();
    final week = WeeklySpending.fromExpenses(widget.expenses, now);
    final start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    if (_weekStart != start) {
      _weekStart = start;
      _selected = null;
    }
    final days = List.generate(
      7,
      (i) => DateTime(start.year, start.month, start.day + i),
    );
    final selectedIndex = _selected == null ? -1 : days.indexOf(_selected!);
    final peak = week.daily.fold<double>(0, (a, b) => b > a ? b : a);
    final amount = selectedIndex < 0 ? week.total : week.daily[selectedIndex];
    final duration = AppMotion.duration(context, AppMotion.chart);
    final dateFormat = MaterialLocalizations.of(context);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selectedIndex < 0
                            ? 'This week'
                            : HomePrivacy.mask(
                                context,
                                dateFormat.formatMediumDate(
                                  days[selectedIndex],
                                ),
                              ),
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        HomePrivacy.mask(
                          context,
                          CurrencyFormatter.formatPrecise(amount),
                        ),
                        style: theme.textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'View this week’s expenses',
                  onPressed: () => widget.onRange(
                    DateTimeRange(start: start, end: days.last),
                  ),
                  icon: Icon(Icons.chevron_right, color: colors.primary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ChartEntrance(
              replayOnActivation: false,
              builder: (context, progress) => LayoutBuilder(
                builder: (context, bounds) {
                  final width = (bounds.maxWidth / 7).clamp(
                    48.0,
                    double.infinity,
                  );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < 7; i++)
                          SizedBox(
                            width: width,
                            child: Semantics(
                              button: true,
                              selected: i == selectedIndex,
                              excludeSemantics: true,
                              label:
                                  '${dateFormat.formatFullDate(days[i])}, ${HomePrivacy.mask(context, CurrencyFormatter.formatPrecise(week.daily[i]))}',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => setState(
                                  () => _selected = selectedIndex == i
                                      ? null
                                      : days[i],
                                ),
                                child: AnimatedContainer(
                                  duration: duration,
                                  curve: AppMotion.curve,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: i == selectedIndex
                                        ? colors.primaryContainer
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        'MTWTFSS'[i],
                                        style: theme.textTheme.labelSmall,
                                      ),
                                      SizedBox(
                                        height: 10,
                                        child: Center(
                                          child:
                                              days[i].day == now.day &&
                                                  days[i].month == now.month
                                              ? Container(
                                                  width: 5,
                                                  height: 5,
                                                  decoration: BoxDecoration(
                                                    color: colors.primary,
                                                    shape: BoxShape.circle,
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                      Text(
                                        HomePrivacy.mask(
                                          context,
                                          '${days[i].day}',
                                        ),
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color:
                                                  days[i].day == now.day &&
                                                      days[i].month == now.month
                                                  ? colors.primary
                                                  : colors.onSurface,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        height: 44,
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          child: ChartEntrance.bar(
                                            progress: progress,
                                            index: i,
                                            child: AnimatedContainer(
                                              duration: duration,
                                              curve: AppMotion.curve,
                                              width: 18,
                                              height:
                                                  peak > 0 && week.daily[i] > 0
                                                  ? 4 +
                                                        40 *
                                                            week.daily[i] /
                                                            peak
                                                  : 3,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                color: i == selectedIndex
                                                    ? colors.primary
                                                    : week.daily[i] > 0
                                                    ? colors.primary.withValues(
                                                        alpha: .65,
                                                      )
                                                    : colors.onSurface
                                                          .withValues(
                                                            alpha: .17,
                                                          ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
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
      ),
    );
  }
}
