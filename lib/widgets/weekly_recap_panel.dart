import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../services/money_plan.dart';
import '../utils/motion.dart';
import 'money_form.dart';

class WeeklyRecapPanel extends StatelessWidget {
  const WeeklyRecapPanel({
    super.key,
    required this.recap,
    required this.expenses,
    required this.incomplete,
    required this.onWeek,
    required this.onCategory,
    required this.onExplain,
    this.explanation,
  });

  final Recap recap;
  final List<Expense> expenses;
  final bool incomplete;
  final VoidCallback onWeek, onExplain;
  final ValueChanged<ExpenseCategory> onCategory;
  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dates = DateFormat('d MMM');
    final comparable = !incomplete && recap.previous > 0;
    final delta = recap.current - recap.previous;
    final changes = recap.changes.entries.where((e) => e.value != 0).toList()
      ..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    final daily = List<int>.filled(7, 0);
    for (final expense in expenses) {
      if (expense.category == ExpenseCategory.income) continue;
      final date = expense.date.toLocal();
      final index = daysBetween(recap.start, date);
      if (index >= 0 && index <= recap.end.weekday - 1) {
        daily[index] += (expense.amount * 100).round();
      }
    }
    final peak = comparable
        ? (recap.current > recap.previous ? recap.current : recap.previous)
        : daily.fold<int>(0, (a, b) => b > a ? b : a);
    final headline = comparable
        ? delta == 0
              ? 'Spending is steady'
              : '${money(delta.abs())} ${delta < 0 ? 'less' : 'more'} this week'
        : '${money(recap.current)} this week';

    Widget bar(String label, int value, Color color) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
              Text(money(value), style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: ColoredBox(
              color: colors.surfaceContainerHighest,
              child: SizedBox(
                height: 9,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: peak > 0 ? value / peak : 0),
                    duration: AppMotion.duration(context, AppMotion.chart),
                    curve: AppMotion.curve,
                    builder: (_, t, __) => FractionallySizedBox(
                      widthFactor: t.clamp(0.0, 1.0),
                      child: ColoredBox(
                        color: color,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${dates.format(recap.start)} – ${dates.format(recap.end)}',
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headline,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                incomplete
                    ? 'Some payments may be missing.'
                    : comparable
                    ? 'Compared with the same days last week.'
                    : 'Your recorded spending so far.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (comparable) ...[
                bar('This week', recap.current, colors.primary),
                bar('Same days last week', recap.previous, colors.outline),
              ] else ...[
                const SizedBox(height: 18),
                Text('Daily spending', style: theme.textTheme.titleSmall),
                for (var i = 0; i <= recap.end.weekday - 1; i++)
                  bar(
                    DateFormat('EEE').format(
                      DateTime(
                        recap.start.year,
                        recap.start.month,
                        recap.start.day + i,
                      ),
                    ),
                    daily[i],
                    colors.primary,
                  ),
              ],
            ],
          ),
        ),
        if (comparable && changes.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Largest category change', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: colors.primaryContainer,
              child: Icon(
                changes.first.key.icon,
                color: colors.onPrimaryContainer,
              ),
            ),
            title: Text(changes.first.key.label),
            subtitle: Text(
              '${money(changes.first.value.abs())} ${changes.first.value > 0 ? 'more' : 'less'} than last week',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onCategory(changes.first.key),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.tonalIcon(
          onPressed: onWeek,
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('View week in Activity'),
        ),
        if (comparable && recap.current > 0)
          TextButton(
            onPressed: onExplain,
            child: const Text('Explain with AI'),
          ),
        if (explanation != null)
          Text(explanation!, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
