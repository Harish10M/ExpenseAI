import 'package:expense_tracker/services/money_plan.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Payday and optional target use one amount and persist on finish',
    (tester) async {
      final data = _TestExpenses();
      final budgets = _TestBudget();
      await _open(tester, data, budgets, () {});
      await tap(tester, 'On payday');
      await tap(tester, '25');
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField), '20000');
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField), '21000');
      await tap(tester, 'Next');
      expect(find.textContaining('Enter a target up to'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '4600');
      await tester.pumpAndSettle();
      expect(find.text('To save ₹4,600'), findsOneWidget);
      await tap(tester, 'Next');
      await tap(tester, 'Enter payments manually');
      expect(data.plan.payday, 25);
      expect(data.plan.limit, 2000000);
      expect(data.plan.reserve, 460000);
      expect(budgets.saved, isEmpty);
    },
  );
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Validates the limit, keeps the draft on Back and saves on finish',
    (tester) async {
      final budget = _TestBudget();
      final expenses = _TestExpenses();
      var completed = false;
      await _open(tester, expenses, budget, () => completed = true);

      expect(_progress(tester), .25);
      await tap(tester, 'Next');
      expect(_progress(tester), .5);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter a budget greater than zero, with up to two decimal places.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), '20,000.50');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(_progress(tester), .75);
      await tap(tester, 'Next');
      expect(_progress(tester), 1);
      expect(find.byType(TextField), findsNothing);
      expect(budget.saved, isEmpty);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_progress(tester), .5);
      expect(find.text('20,000.50'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tap(tester, 'Next');
      await tester.tap(find.text('Enter payments manually'));
      await tester.pumpAndSettle();

      expect(budget.saved, [20000.50]);
      expect(expenses.requests, 0);
      expect(completed, isTrue);
      expect(await OnboardingScreen.shouldShow(), isFalse);
    },
  );

  testWidgets('Checks notification access on return and lets setup finish', (
    tester,
  ) async {
    final budget = _TestBudget();
    final expenses = _TestExpenses();
    var completed = false;
    await _open(tester, expenses, budget, () => completed = true);

    await tester.tap(find.text('Skip budget setup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Android settings'));
    await tester.pumpAndSettle();
    expect(expenses.requests, 1);
    expect(completed, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(expenses.rechecks, 1);
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(budget.saved, isEmpty);
  });

  testWidgets('A failed budget save returns to the same editable question', (
    tester,
  ) async {
    final budget = _TestBudget(saveSucceeds: false);
    await _open(tester, _TestExpenses(), budget, () => fail('Setup completed'));

    await tap(tester, 'Next');
    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tap(tester, 'Next');
    await tester.tap(find.text('Enter payments manually'));
    await tester.pumpAndSettle();

    expect(_progress(tester), .5);
    expect(find.text('5000'), findsOneWidget);
    expect(
      find.text(
        'Could not save your budget. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(await OnboardingScreen.shouldShow(), isTrue);
  });
}

Future<void> _open(
  WidgetTester tester,
  _TestExpenses expenses,
  _TestBudget budget,
  VoidCallback onComplete,
) {
  return tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ExpenseProvider>.value(value: expenses),
        ChangeNotifierProvider<BudgetProvider>.value(value: budget),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: OnboardingScreen(onComplete: onComplete),
      ),
    ),
  );
}

double? _progress(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .value;

class _TestBudget extends ChangeNotifier implements BudgetProvider {
  _TestBudget({this.saveSucceeds = true});

  final bool saveSucceeds;
  final saved = <double>[];

  @override
  Future<bool> setOverallBudget(double amount) async {
    saved.add(amount);
    return saveSucceeds;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestExpenses extends ChangeNotifier implements ExpenseProvider {
  @override
  final MoneyPlan plan = MoneyPlan();
  @override
  final expenses = <Expense>[];
  @override
  int get transactionImportSession => 1;
  @override
  bool get isLoading => false;
  @override
  String? get loadError => null;
  @override
  String? get captureError => null;
  @override
  Future<void> changePlan(void Function(MoneyPlan) fn) async {
    fn(plan);
  }

  int requests = 0;
  int rechecks = 0;

  @override
  bool get hasNotificationPermission => rechecks > 0;

  @override
  Future<void> requestNotificationPermission() async => requests++;

  @override
  Future<void> recheckNotificationPermission() async {
    rechecks++;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
