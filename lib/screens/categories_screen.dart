import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/expense_provider.dart';
import '../services/monthly_stats.dart';
import '../utils/formatters.dart';
import '../utils/transitions.dart';
import 'transactions_screen.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    final stats = MonthlyStats.fromExpenses(expenses.expenses, DateTime.now());
    final categories = stats.categories.entries
        .where((entry) => entry.value > 0)
        .toList();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Spending by category')),
      body: SafeArea(
        top: false,
        child: expenses.isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Text(
                    DateFormat('MMMM yyyy').format(stats.month),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (categories.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Text(
                        'No expenses recorded this month.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else ...[
                    Center(
                      child: SizedBox.square(
                        dimension: 232,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ExcludeSemantics(
                              child: PieChart(
                                PieChartData(
                                  startDegreeOffset: -90,
                                  centerSpaceRadius: 78,
                                  sectionsSpace: 2,
                                  pieTouchData: PieTouchData(
                                    touchCallback: (event, response) {
                                      final i =
                                          response
                                              ?.touchedSection
                                              ?.touchedSectionIndex ??
                                          -1;
                                      if (event is FlTapUpEvent &&
                                          i >= 0 &&
                                          i < categories.length) {
                                        Navigator.push(
                                          context,
                                          sharedAxisRoute(
                                            TransactionsScreen(
                                              initialCategory:
                                                  categories[i].key,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                  sections: [
                                    for (final entry in categories)
                                      PieChartSectionData(
                                        color: entry.key.color,
                                        value: entry.value,
                                        radius: 22,
                                        showTitle: false,
                                      ),
                                  ],
                                ),
                                swapAnimationDuration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 200),
                              ),
                            ),
                            SizedBox(
                              width: 140,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  CurrencyFormatter.formatPrecise(stats.spent),
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final entry in categories)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          entry.key.icon,
                          color: theme.brightness == Brightness.dark
                              ? entry.key.color
                              : colors.onSurfaceVariant,
                        ),
                        title: Text(entry.key.label),
                        subtitle: Text(
                          '${(entry.value * 100 / stats.spent).toStringAsFixed(1)}% of spending',
                        ),
                        trailing: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .3,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              CurrencyFormatter.formatPrecise(entry.value),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          sharedAxisRoute(
                            TransactionsScreen(initialCategory: entry.key),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}
