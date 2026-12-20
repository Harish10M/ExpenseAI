// Run these tests only as an isolated Android test application.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/screens/transactions_screen.dart';
import 'package:expense_tracker/screens/stats_screen.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/screens/goals_screen.dart';
import 'package:expense_tracker/providers/goal_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/services/money_plan.dart';

import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../test/money_plan_test.dart' show Records, shell;
import '../test/quick_entry_test.dart' show RecordingExpenses, openEntry;
import '../test/motion_test.dart' show GoalsFixture;
import 'design_preview.dart' show PreviewSettings;
import 'stage1_test.dart' as native;
import 'design_reference_test.dart' as reference;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  native.main();
  reference.main();
  testWidgets('Retry with grouped input on Android', (t) async {
    final data = RecordingExpenses()..fail = true;
    await openEntry(t, data);
    await t.enterText(find.byKey(const ValueKey('entry-amount')), '1,518.20');
    await t.tap(find.text('Save expense'));
    await t.pumpAndSettle();
    expect(find.textContaining('Could not save.'), findsOneWidget);
    data.fail = false;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(data.saved?.amount, 1518.2);
    expect(data.attempts, 2);
  });
  testWidgets('Review, remember a merchant and undo', (t) async {
    final data = Records();
    data.expenses[0] = data.expenses.first.copyWith(
      reviewStatus: ExpenseReviewStatus.needsReview,
    );
    await t.pumpWidget(
      shell(const TransactionsScreen(showReviewQueue: true), data),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Category'));
    await t.pumpAndSettle();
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
    expect(data.plan.rules['coffee shop'], 'transport');
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(data.expenses.first.category, ExpenseCategory.food);
    expect(data.plan.rules, isEmpty);
  });
  testWidgets('Preview, bills and back', (t) async {
    final data = Records();
    data.expenses.clear();
    data.plan.bills.add(const Bill('Rent', 200000, 15));
    await t.pumpWidget(
      shell(const Scaffold(body: HomeScreen(animateSpendingWave: false)), data),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Try a purchase'));
    await t.pumpAndSettle();
    await t.tap(find.text('Try a purchase'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '14,000');
    await t.pumpAndSettle();
    expect(find.textContaining('over plan'), findsOneWidget);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(data.expenses, isEmpty);
    await t.ensureVisible(find.text('Bills & subscriptions'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bills & subscriptions'));
    await t.pumpAndSettle();
    expect(find.textContaining('Rent'), findsWidgets);
  });
  testWidgets('Cycle dates and day drill-down', (t) async {
    final data = Records();
    data.plan.payday = 26;
    data.expenses.first = data.expenses.first.copyWith(date: DateTime.now());
    await t.pumpWidget(shell(const StatsScreen(), data));
    await t.pumpAndSettle();
    await t.tap(find.text(DateFormat('MMMM yyyy').format(DateTime.now())));
    await t.pumpAndSettle();
    await t.tap(find.text('Pay cycle'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byTooltip('View spending by day'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('View spending by day'));
    await t.pumpAndSettle();
    await t.tap(find.byType(ListTile).hitTestable().last);
    await t.pumpAndSettle();
    expect(find.byType(TransactionsScreen), findsOneWidget);
  });
  testWidgets('Private split through Activity long press', (t) async {
    final data = Records();
    await t.pumpWidget(shell(const TransactionsScreen(), data));
    await t.pumpAndSettle();
    await t.longPress(find.text('Coffee shop'));
    await t.pumpAndSettle();
    await t.tap(find.text('Split payment'));
    await t.pumpAndSettle();
    await t.tap(find.text('Flatmates'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('I paid as'));
    await t.pumpAndSettle();
    await t.tap(find.text('I paid as'));
    await t.pumpAndSettle();
    await t.tap(find.text('Asha').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Save private split'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save private split'));
    await t.pumpAndSettle();
    expect(data.expenses.first.amount, 120);
    expect(data.expenses.first.grossAmount, 240);
    expect(data.expenses.length, 4);
  });
  testWidgets('Plan without changing contribution history', (t) async {
    final data = Records();
    data.plan.reserve = 100000;
    final goals = GoalsFixture();
    await t.pumpWidget(
      shell(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GoalProvider>.value(value: goals),
            ChangeNotifierProvider<SettingsProvider>(
              create: (_) => PreviewSettings(),
            ),
          ],
          child: const GoalsScreen(),
        ),
        data,
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Laptop'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Plan this payday'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plan this payday'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '6');
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(data.plan.assignedFor(DateTime.now()), 600);
    expect(goals.goals.last.currentAmount, 90);
  });
  tearDownAll(() {
    debugPrint('KHARCHU_CHECKS_COMPLETE');
  });
}
