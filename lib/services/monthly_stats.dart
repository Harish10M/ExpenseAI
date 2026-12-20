import '../models/category.dart';
import '../models/expense.dart';

/// Recorded calendar-month totals. Income is excluded from spending/category totals.
/// This is not an account balance or forecast. Boundaries use local calendar dates.
class MonthlyStats {
  MonthlyStats._(
    this.month,
    this.spent,
    this.income,
    this.dailySpending,
    this.categories,
    this.count,
    this.expenseCount,
  );
  final DateTime month;
  final double spent;
  final double income;
  final List<double> dailySpending;
  final Map<ExpenseCategory, double> categories;
  final int count;
  final int expenseCount;
  double get net => income - spent;

  factory MonthlyStats.fromExpenses(
    Iterable<Expense> expenses,
    DateTime selectedMonth,
  ) {
    final start = DateTime(selectedMonth.year, selectedMonth.month);
    final end = DateTime(start.year, start.month + 1);
    return MonthlyStats.inPeriod(expenses, start, end);
  }

  factory MonthlyStats.inPeriod(
    Iterable<Expense> expenses,
    DateTime start,
    DateTime end,
  ) {
    final days = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final daily = List<double>.filled(days, 0);
    final categories = <ExpenseCategory, double>{};
    var spent = 0.0;
    var income = 0.0;
    var count = 0;
    var expenseCount = 0;
    for (final expense in expenses) {
      final date = expense.date.toLocal();
      if (date.isBefore(start) ||
          !date.isBefore(end) ||
          !expense.amount.isFinite ||
          expense.amount <= 0)
        continue;
      count++;
      if (expense.category == ExpenseCategory.income) {
        income += expense.amount;
      } else {
        expenseCount++;
        spent += expense.amount;
        daily[DateTime.utc(date.year, date.month, date.day)
                .difference(DateTime.utc(start.year, start.month, start.day))
                .inDays] +=
            expense.amount;
        categories.update(
          expense.category,
          (value) => value + expense.amount,
          ifAbsent: () => expense.amount,
        );
      }
    }
    final ordered = categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return MonthlyStats._(
      start,
      spent,
      income,
      List.unmodifiable(daily),
      Map.unmodifiable(Map.fromEntries(ordered)),
      count,
      expenseCount,
    );
  }
}

/// Monday–Sunday recorded spending, including weeks that cross a month/year.
class WeeklySpending {
  WeeklySpending._(this.start, this.daily, this.count);
  final DateTime start;
  final List<double> daily;
  final int count;
  double get total => daily.fold(0, (sum, amount) => sum + amount);
  factory WeeklySpending.fromExpenses(
    Iterable<Expense> expenses,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final end = DateTime(start.year, start.month, start.day + 7);
    final daily = List<double>.filled(7, 0);
    var count = 0;
    for (final expense in expenses) {
      final date = expense.date.toLocal();
      if (date.isBefore(start) ||
          !date.isBefore(end) ||
          expense.category == ExpenseCategory.income ||
          !expense.amount.isFinite ||
          expense.amount <= 0)
        continue;
      final day = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
      daily[day] += expense.amount;
      count++;
    }
    return WeeklySpending._(start, List.unmodifiable(daily), count);
  }
}
