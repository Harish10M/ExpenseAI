import 'package:flutter/material.dart';
import 'package:expense_tracker/widgets/weekly_spending_card.dart';
import 'package:expense_tracker/services/money_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/screens/stats_screen.dart';
import 'package:expense_tracker/screens/transactions_screen.dart';
import 'package:expense_tracker/widgets/expense_card.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget;

class _ReviewRecords extends ReferenceExpenses {
  @override
  int get transactionImportSession => 1;
  @override
  final MoneyPlan plan = MoneyPlan();
  @override
  Future<void> changePlan(void Function(MoneyPlan) change) async {
    change(plan);
    notifyListeners();
  }

  @override
  List<Expense> get expensesNeedingReview => expenses
      .where((row) => row.reviewStatus == ExpenseReviewStatus.needsReview)
      .toList();
  @override
  Future<void> updateExpense(Expense updated) async {
    expenses[expenses.indexWhere((row) => row.id == updated.id)] = updated;
    notifyListeners();
  }
}

void main() {
  testWidgets('Reduced motion keeps the selected day after returning', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: WeeklySpendingCard(
              expenses: const [],
              onRange: (range) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const Scaffold(body: Text('Activity destination')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('M'));
    await t.pumpAndSettle();
    expect(find.text('This week'), findsNothing);
    await t.tap(find.byTooltip('View this week’s expenses'));
    await t.pumpAndSettle();
    expect(find.text('Activity destination'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.text('This week'), findsNothing);
    await t.tap(find.text('M'));
    await t.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
  });
  testWidgets(
    'week selects and deselects days in place and arrow opens the week',
    (t) async {
      DateTimeRange? selection;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: WeeklySpendingCard(
                expenses: const [],
                onRange: (range) => selection = range,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('M'));
      await t.pumpAndSettle();
      expect(selection, isNull);
      expect(find.text('This week'), findsNothing);
      await t.tap(find.text('M'));
      await t.pumpAndSettle();
      expect(find.text('This week'), findsOneWidget);
      await t.tap(find.text('M'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('View this week’s expenses'));
      await t.pumpAndSettle();
      expect(selection?.start.weekday, DateTime.monday);
      expect(selection?.end.weekday, DateTime.sunday);
    },
  );
  testWidgets(
    'long press opens payment actions without making a second expense',
    (t) async {
      final records = _ReviewRecords();
      await t.pumpWidget(
        ChangeNotifierProvider<ExpenseProvider>.value(
          value: records,
          child: const MaterialApp(home: TransactionsScreen()),
        ),
      );
      await t.pumpAndSettle();
      await t.longPress(find.text('Coffee shop'));
      await t.pumpAndSettle();
      expect(find.text('Split payment'), findsOneWidget);
      expect(records.expenses.length, 4);
    },
  );
  testWidgets('review correction and Undo restore category and previous rule', (
    t,
  ) async {
    final records = _ReviewRecords();
    records.plan.rules['coffee shop'] = 'shopping';
    records.expenses[0] = records.expenses[0].copyWith(
      reviewStatus: ExpenseReviewStatus.needsReview,
    );
    await t.pumpWidget(
      ChangeNotifierProvider<ExpenseProvider>.value(
        value: records,
        child: const MaterialApp(
          home: TransactionsScreen(showReviewQueue: true),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Category'));
    await t.tap(find.text('Category'));
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<ExpenseCategory>));
    await t.pumpAndSettle();
    await t.tap(find.text('Transport').last);
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm payment'));
    await t.pumpAndSettle();
    expect(records.expenses.first.category, ExpenseCategory.transport);
    expect(records.plan.rules['coffee shop'], 'transport');
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(records.expensesNeedingReview.single.category, ExpenseCategory.food);
    expect(records.plan.rules['coffee shop'], 'shopping');
  });
  final now = DateTime.now();
  final expenses = ReferenceExpenses();
  expenses.expenses.clear();
  for (final (name, category, value, monthsAgo) in [
    ('Lunch', ExpenseCategory.food, 75.25, 0),
    ('Bus', ExpenseCategory.transport, 25.0, 0),
    ('Pay', ExpenseCategory.income, 2500.0, 0),
    ('Dinner', ExpenseCategory.food, 160.0, 1),
  ]) {
    expenses.expenses.add(
      Expense(
        id: name,
        title: name,
        category: category,
        amount: value,
        date: DateTime(now.year, now.month - monthsAgo, 1),
      ),
    );
  }
  Widget shell(Widget screen) => MultiProvider(
    providers: [
      ChangeNotifierProvider<ExpenseProvider>.value(value: expenses),
      ChangeNotifierProvider<BudgetProvider>(create: (_) => ReferenceBudget()),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(body: screen),
    ),
  );
  testWidgets('A previous month day opens the correct records', (tester) async {
    await tester.pumpWidget(shell(const StatsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('View spending by day'));
    await tester.tap(find.byTooltip('View spending by day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Lunch'), findsNothing);
  });

  testWidgets('Confirm removes the pending row and undo restores it', (
    tester,
  ) async {
    final records = _ReviewRecords();
    records.expenses[0] = records.expenses.first.copyWith(
      reviewStatus: ExpenseReviewStatus.needsReview,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseProvider>.value(
        value: records,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const TransactionsScreen(showReviewQueue: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Looks right'));
    await tester.tap(find.text('Looks right'));
    await tester.pumpAndSettle();
    expect(find.text('Review complete'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Coffee shop'), findsOneWidget);
    expect(records.expensesNeedingReview.single.amount, 240);
  });
  testWidgets(
    'A spending interval excludes income and clears back to all history',
    (tester) async {
      final start = DateTime(now.year, now.month, 1);
      await tester.pumpWidget(
        shell(
          TransactionsScreen(
            spendingRange: DateTimeRange(
              start: DateTime(start.year, start.month, 0),
              end: start,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Bus'), findsOneWidget);
      expect(find.text('Pay'), findsNothing);
      expect(find.text('Dinner'), findsNothing);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseCard), findsNWidgets(4));
    },
  );

  testWidgets('Week opens Monday through Sunday in Activity', (tester) async {
    await tester.pumpWidget(
      shell(const HomeScreen(animateSpendingWave: false)),
    );
    await tester.pumpAndSettle();
    final openWeek = find.byTooltip('View this week’s expenses');
    await tester.ensureVisible(openWeek);
    await tester.pumpAndSettle();
    await tester.tap(openWeek);
    await tester.pumpAndSettle();
    final range = tester
        .widget<TransactionsScreen>(find.byType(TransactionsScreen))
        .spendingRange!;
    expect(range.start.weekday, DateTime.monday);
    expect(range.end.weekday, DateTime.sunday);
    expect(
      range.start,
      DateTime(now.year, now.month, now.day - now.weekday + 1),
    );
  });
  testWidgets('category opens only this month and Clear all restores history', (
    tester,
  ) async {
    await tester.pumpWidget(
      shell(const HomeScreen(animateSpendingWave: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹100.25'), findsOneWidget);
    await tester.tap(find.text('Food & Dining'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsNothing);
    expect(find.text('Pay'), findsNothing);
    expect(find.text('Bus'), findsNothing);
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseCard), findsNWidgets(4));
  });
  testWidgets('amount sort stays global across months', (tester) async {
    await tester.pumpWidget(shell(const TransactionsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort transactions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Highest amount'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<ExpenseCard>(find.byType(ExpenseCard))
          .map((e) => e.expense.title),
      ['Pay', 'Dinner', 'Lunch', 'Bus'],
    );
  });
}
