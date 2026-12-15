import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/services/monthly_stats.dart';

Expense record(
  String id,
  double amount,
  DateTime date, [
  ExpenseCategory category = ExpenseCategory.food,
]) =>
    Expense(id: id, title: id, amount: amount, date: date, category: category);
void main() {
  test(
    'recorded month totals exclude income from categories and honor boundaries',
    () {
      final stats = MonthlyStats.fromExpenses([
        record('before', 100, DateTime(2026, 8, 31, 23, 59)),
        record('start', 12.5, DateTime(2026, 9, 1)),
        record('end', 7.5, DateTime(2026, 9, 30, 23, 59)),
        record('income', 1000, DateTime(2026, 9, 3), ExpenseCategory.income),
        record(
          'unknown',
          5,
          DateTime(2026, 9, 3),
          ExpenseCategory.uncategorized,
        ),
        record('next', 200, DateTime(2026, 10, 1)),
      ], DateTime(2026, 9));
      expect(stats.spent, 25);
      expect(stats.income, 1000);
      expect(stats.net, 975);
      expect(stats.count, 4);
      expect(stats.dailySpending.length, 30);
      expect(stats.dailySpending.first, 12.5);
      expect(stats.dailySpending.last, 7.5);
      expect(stats.categories.containsKey(ExpenseCategory.income), false);
      expect(stats.categories[ExpenseCategory.uncategorized], 5);
      expect(
        stats.categories.values.fold<double>(0, (a, b) => a + b),
        stats.spent,
      );
    },
  );
  test('empty leap February produces a complete zero-filled month', () {
    final stats = MonthlyStats.fromExpenses([], DateTime(2028, 2));
    expect(stats.dailySpending.length, 29);
    expect(stats.spent, 0);
    expect(stats.net, 0);
    expect(stats.categories, isEmpty);
  });
  test('weekly spending crosses year boundaries and excludes income', () {
    final week = WeeklySpending.fromExpenses([
      record('previous-week', 90, DateTime(2026, 12, 27)),
      record('december', 10, DateTime(2026, 12, 31)),
      record('january', 20, DateTime(2027, 1, 1)),
      record('income', 100, DateTime(2027, 1, 1), ExpenseCategory.income),
      record('next-week', 80, DateTime(2027, 1, 4)),
    ], DateTime(2027, 1, 1));
    expect(week.start, DateTime(2026, 12, 28));
    expect(week.total, 30);
    expect(week.count, 2);
    expect(week.daily[3], 10);
    expect(week.daily[4], 20);
  });
}
