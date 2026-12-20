import 'package:expense_tracker/screens/onboarding_screen.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/services/group_service.dart';
import 'dart:convert';
import 'package:expense_tracker/widgets/budget_status_card.dart';
import 'package:expense_tracker/widgets/money_form.dart';
import 'package:expense_tracker/screens/stats_screen.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/allocation.dart';
import 'package:expense_tracker/services/money_plan.dart';
import 'package:expense_tracker/services/monthly_stats.dart';
import 'package:expense_tracker/services/subscription_service.dart';
import 'package:expense_tracker/screens/plan_screen.dart';
import 'package:expense_tracker/screens/allocation_screen.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/group_provider.dart';
import 'package:expense_tracker/models/group.dart';
import 'package:expense_tracker/models/split_member.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget;

final date = DateTime(2026, 12, 10);
Expense expense({
  double amount = 1200,
  DateTime? at,
  String id = '1',
  ExpenseCategory category = ExpenseCategory.food,
}) => Expense(
  id: id,
  title: 'Lunch',
  amount: amount,
  category: category,
  date: at ?? date,
  source: ExpenseSource.sms,
);

class Records extends ReferenceExpenses {
  @override
  int get transactionImportSession => 7;
  @override
  final MoneyPlan plan = MoneyPlan();
  @override
  Future<void> updateExpense(Expense updated) async {
    expenses[0] = updated;
    notifyListeners();
  }

  @override
  Future<void> changePlan(void Function(MoneyPlan) change) async {
    change(plan);
    notifyListeners();
  }
}

class Groups extends GroupProvider {
  @override
  Future<void> loadGroups() async {}
  @override
  final groups = [
    Group(
      id: 'g',
      createdByUserId: 'me',
      name: 'Flatmates',
      members: [
        SplitMember(id: 'a', name: 'Asha'),
        SplitMember(id: 'b', name: 'Dev'),
      ],
    ),
  ];
}

Widget shell(Widget screen, Records records) => MultiProvider(
  providers: [
    ChangeNotifierProvider<ExpenseProvider>.value(value: records),
    ChangeNotifierProvider<BudgetProvider>(create: (_) => ReferenceBudget()),
    ChangeNotifierProvider<GroupProvider>(create: (_) => Groups()),
  ],
  child: MaterialApp(home: screen),
);

void main() {
  testWidgets('skipped dates stay out of the bill list but can be restored', (
    tester,
  ) async {
    final records = Records();
    final now = DateTime.now();
    records.plan.payday = 1;
    records.plan.bills.add(const Bill('Internet', 140000, 1).toggle(now));
    await tester.pumpWidget(shell(const PlanScreen(), records));
    await tester.pumpAndSettle();
    expect(find.textContaining('Internet ·'), findsOneWidget);
    expect(find.text('Next cycle'), findsOneWidget);
    await tester.ensureVisible(find.text('Show skipped dates'));
    await tester.tap(find.text('Show skipped dates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Internet ·'), findsNWidgets(2));
  });
  test('December bills never reserve November when payday is the 31st', () {
    final added = DateTime(2026, 12, 17, 15);
    final p = MoneyPlan()..payday = 31;
    p.bills.addAll([
      Bill('slce', 320000, 30, startsOn: added),
      Bill('wifi', 140000, 31, startsOn: added),
    ]);
    final restored = MoneyPlan.fromJson(p.toJson());
    final current = restored.period(added, [], 0);
    expect(current.start, DateTime(2026, 11, 30));
    expect(current.bills.single.due, DateTime(2026, 12, 30));
    expect(current.pending, 320000);
    final next = restored.period(current.end, [], 0);
    expect(next.bills.first.due, DateTime(2026, 12, 31));
    expect(next.pending, 460000);
    restored.bills[0] = restored.bills.first.toggle(current.bills.single.due);
    expect(restored.period(added, [], 0).pending, 0);
  });

  test('same day, short month, and existing overdue bills remain valid', () {
    final p = MoneyPlan()
      ..bills.add(
        Bill('wifi', 140000, 31, startsOn: DateTime(2028, 2, 29, 19)),
      );
    expect(
      p.period(DateTime(2028, 2, 29), [], 0).bills.single.due,
      DateTime(2028, 2, 29),
    );
    expect(p.period(DateTime(2028, 1, 31), [], 0).bills, isEmpty);
    p.bills.add(Bill.fromJson({'name': 'old', 'paise': 100, 'day': 5}));
    expect(
      p.period(DateTime(2028, 1, 31), [], 0).bills.single.due,
      DateTime(2028, 1, 5),
    );
  });
  test(
    'Forecast excludes paid bills from the daily pace and reserves pending bills once',
    () {
      final plan = MoneyPlan()
        ..limit = 100000
        ..reserve = 20000;
      plan.bills.addAll([
        const Bill('Internet', 10000, 2),
        const Bill('Rent', 20000, 20),
      ]);
      final rows = [
        Expense(
          id: 'paid',
          title: 'Internet',
          amount: 100,
          category: ExpenseCategory.food,
          date: DateTime(2026, 9, 2),
        ),
        Expense(
          id: 'lunch',
          title: 'Lunch',
          amount: 50,
          category: ExpenseCategory.food,
          date: DateTime(2026, 9, 1),
        ),
      ];
      expect(plan.period(DateTime(2026, 9, 2), rows, 0).forecast, isNull);
      expect(plan.period(DateTime(2026, 9, 5), rows, 0).forecast, 40000);
    },
  );
  test('grouped amounts and invalid paste', () {
    expect(paise('1,518', decimalComma: true), 151800);
    expect(paise('1,23,456.78'), 12345678);
    expect(paise('10,20,3'), isNull);
    expect(paise('12,5', decimalComma: true), 1250);
    expect(paise('1.234'), isNull);
  });
  test(
    'goal assignments survive local serialization without double deduction',
    () {
      final p = MoneyPlan()
        ..payday = 26
        ..reserve = 100000
        ..limit = 900000;
      final now = DateTime(2026, 12, 27);
      final before = p.period(now, [], 0);
      p.assign(now, {'trip', 'laptop'}, 'trip', 60000);
      final copy = MoneyPlan.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(copy.period(now, [], 0).daily, before.daily);
      expect(copy.assignments(DateTime(2027, 1, 25), {'trip'}), {
        'trip': 60000,
      });
      expect(copy.assignments(DateTime(2027, 1, 26), {'trip'}), isEmpty);
      expect(copy.assignments(now, {'laptop'}), isEmpty);
      expect(
        () => copy.assign(now, {'trip', 'laptop'}, 'laptop', 40001),
        throwsStateError,
      );
      copy.assign(now, {'trip', 'laptop'}, 'laptop', 40000);
      expect(copy.assignedFor(now), 100000);
      copy.payday = 5;
      expect(copy.assignments(now, {'trip', 'laptop'}), isEmpty);
    },
  );
  test(
    'one matched bill releases the reserve once and exposes the payment',
    () {
      final p = MoneyPlan()
        ..limit = 800000
        ..bills.add(const Bill('Lunch', 120000, 10));
      final due = p.period(date, [], 0);
      final paid = p.period(date, [expense()], 0);
      expect(due.left, paid.left);
      expect(paid.bills.single.matchedId, '1');
      expect(paid.pending, 0);
    },
  );
  testWidgets('purchase preview is reversible and handles an overage', (
    t,
  ) async {
    final p = PlanPeriod(
      DateTime(2026, 12, 1),
      DateTime(2027),
      10,
      900000,
      100000,
      0,
      [
        (
          bill: const Bill('Rent', 200000, 25),
          due: DateTime(2026, 12, 25),
          paid: false,
          skipped: false,
          matchedId: null,
        ),
      ],
    );
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DailyAmounts(p))));
    await t.tap(find.textContaining('To save'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Try a purchase'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '1,200');
    await t.pumpAndSettle();
    expect(find.textContaining('480 per day'), findsOneWidget);
    await t.enterText(find.byType(TextField), '6400');
    await t.pumpAndSettle();
    expect(find.textContaining('400 over plan'), findsOneWidget);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(p.daily, 60000);
    expect(p.spent, 0);
  });
  testWidgets('Stats selector uses the exact payday range', (t) async {
    final records = Records();
    records.plan.payday = 26;
    final start = records.plan.cycleStart(DateTime.now());
    records.expenses
      ..clear()
      ..add(expense(at: start, amount: 80.2))
      ..add(expense(id: '2', at: start.subtract(const Duration(days: 1))));
    await t.pumpWidget(shell(const StatsScreen(), records));
    await t.pumpAndSettle();
    await t.tap(find.text(DateFormat('MMMM yyyy').format(DateTime.now())));
    await t.pumpAndSettle();
    await t.tap(find.text('Pay cycle'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Previous cycle'), findsOneWidget);
    expect(find.textContaining('80.20'), findsWidgets);
    await t.tap(find.byTooltip('Previous cycle'));
    await t.pumpAndSettle();
    expect(find.textContaining('1,200'), findsWidgets);
  });
  testWidgets('Budget fields retain focus as the keyboard opens', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    final data = Records();
    data.plan
      ..payday = 25
      ..limit = 2000000;
    await t.pumpWidget(shell(const OnboardingScreen.editBudget(), data));
    for (final text in ['21000', '4500']) {
      await t.tap(find.text('Next'));
      await t.pumpAndSettle();
      final input = find.byType(EditableText);
      await t.tap(input);
      await t.pumpAndSettle();
      final focus = t.widget<EditableText>(input).focusNode;
      expect(focus.hasFocus, isTrue);
      for (final height in [40.0, 300.0]) {
        t.view.viewInsets = FakeViewPadding(bottom: height);
        await t.pumpAndSettle();
        expect(t.widget<EditableText>(input).focusNode, same(focus));
        expect(focus.hasFocus, isTrue);
        expect(t.testTextInput.isVisible, isTrue);
      }
      t.testTextInput.enterText(text);
      await t.pumpAndSettle();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('Home opens Bills and an existing bill can be edited', (t) async {
    final data = Records();
    data.plan.bills.add(const Bill('Rent', 600000, 15));
    final copy = MoneyPlan.fromJson(data.plan.toJson());
    expect(copy.bills.single.name, 'Rent');
    await t.pumpWidget(
      shell(const HomeScreen(animateSpendingWave: false), data),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Bills & subscriptions'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('Bills & subscriptions'));
    await t.tap(find.text('Bills & subscriptions'));
    await t.pumpAndSettle();
    expect(find.text('Add monthly bill'), findsOneWidget);
    await t.tap(find.textContaining('Rent').first);
    await t.pumpAndSettle();
    expect(find.text('Monthly bill'), findsOneWidget);
    expect(find.text('6000.00'), findsOneWidget);
  });
  testWidgets(
    'Existing users edit the same cycle and savings from Home without tracking setup',
    (t) async {
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final data = Records();
      data.expenses
        ..clear()
        ..add(expense(amount: 11500, at: DateTime.now()));
      data.plan
        ..payday = 25
        ..limit = 2000000
        ..reserve = 460000;
      await t.pumpWidget(
        shell(const HomeScreen(animateSpendingWave: false), data),
      );
      await t.pumpAndSettle();
      expect(find.text('To save ₹4,600'), findsOneWidget);
      expect(find.text('Without saving'), findsOneWidget);
      await t.tap(find.textContaining('Resets '));
      await t.pumpAndSettle();
      expect(find.text('1 of 3'), findsNothing);
      await t.tap(find.text('Edit budget'));
      await t.pumpAndSettle();
      expect(find.text('1 of 3'), findsOneWidget);
      await t.tap(find.text('On payday'));
      await t.pumpAndSettle();
      await t.tap(find.text('28'));
      await t.pumpAndSettle();
      await t.tap(find.text('Next'));
      await t.pumpAndSettle();
      expect(find.text('20000'), findsOneWidget);
      await t.tap(find.text('Next'));
      await t.pumpAndSettle();
      expect(find.text('4600'), findsOneWidget);
      await t.tap(find.text('20%'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save budget'));
      await t.pumpAndSettle();
      expect(data.plan.payday, 28);
      expect(data.plan.reserve, 400000);
      expect(find.text('To save ₹4,000'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'Daily estimates reserve unpaid bills, then protect the optional savings target',
    () {
      final p = MoneyPlan()
        ..reserve = 460000
        ..bills.add(const Bill('Rent', 150000, 22));
      final period = p.period(DateTime(2026, 12, 19), [
        expense(amount: 10000),
      ], 2000000);
      expect(period.dailyFull, 65384);
      expect(period.daily, 30000);
      final short = p.period(DateTime(2026, 12, 31), [
        expense(amount: 18000),
      ], 2000000);
      expect(short.daily, 0);
      expect(short.dailyFull, 50000);
      expect(short.left, -410000);
    },
  );
  test(
    'Payday comparison rounds down and never allocates the savings target twice',
    () {
      final plan = MoneyPlan()
        ..payday = 25
        ..limit = 2000000
        ..reserve = 460000;
      final p = plan.period(DateTime(2026, 12, 12), [
        expense(amount: 11500),
      ], 0);
      expect(p.days, 13);
      expect(p.dailyFull, 65384);
      expect(p.daily, 30000);
      expect(
        plan.period(DateTime(2026, 12, 25), [expense(amount: 11500)], 0).spent,
        0,
      );
    },
  );
  test(
    'Group suggestions offset mutual shares without inventing a third-party debt',
    () {
      SplitExpense share(String from, String to, double amount) => SplitExpense(
        title: 'Room',
        totalAmount: amount,
        paidByMemberId: to,
        date: date,
        shares: {from: amount},
        settlementStatus: {from: false},
      );
      final direct = GroupService.directDebts([
        share('a', 'b', 120),
        share('b', 'a', 19.99),
        share('b', 'c', 50),
      ], []);
      expect(direct.map((d) => (d.fromMemberId, d.toMemberId, d.amount)), [
        ('a', 'b', 100.01),
        ('b', 'c', 50.0),
      ]);
    },
  );
  test('A confirmed merchant rule survives a secure settings round-trip', () {
    final plan = MoneyPlan()..rules['corner store'] = 'shopping';
    final restored = MoneyPlan.fromJson(jsonDecode(jsonEncode(plan.toJson())));
    expect(
      restored.categoryFor('Corner Store', ExpenseCategory.other),
      ExpenseCategory.shopping,
    );
    expect(
      SubscriptionService.detect([
        expense(),
        expense(at: DateTime(2026, 11, 10)),
      ]).single.monthCount,
      2,
    );
  });
  test(
    'Splitting preserves gross, cash and personal figures after partial repayment and sync',
    () {
      final a = Allocation(
        groupId: 'g',
        payer: 'A',
        names: const {'A': 'A', 'B': 'B', 'C': 'C'},
        shares: Allocation.equal(120000, ['A', 'B', 'C']),
        payments: [
          (member: 'B', paise: 40000, at: date),
          (member: 'C', paise: 15000, at: date),
        ],
      );
      final row = expense().copyWith(allocation: a);
      final restored = Expense.fromJson(
        jsonDecode(jsonEncode(row.toJson())),
      ).copyWith(title: 'Food');
      expect(restored.amount, 400);
      expect(restored.grossAmount, 1200);
      expect(restored.source, ExpenseSource.sms);
      expect(restored.allocation!.outstanding, 25000);
      expect(restored.allocation!.cash(restored.grossPaise), 65000);
      expect(MonthlyStats.fromExpenses([restored], date).spent, 400);
      expect(WeeklySpending.fromExpenses([restored], date).total, 400);
      expect(
        () => expense().copyWith(
          allocation: a.withPayments([(member: 'C', paise: 40001, at: date)]),
        ),
        throwsArgumentError,
      );
      expect(() => row.copyWith(amount: 1201), throwsArgumentError);
    },
  );
  test('Receipt assignment preserves the last paise', () {
    expect(Allocation.equal(10000, ['a', 'b', 'c']), {
      'a': 3334,
      'b': 3333,
      'c': 3333,
    });
    const a = Allocation(
      groupId: 'g',
      payer: 'a',
      names: {'a': 'A', 'b': 'B'},
      shares: {'a': 2501, 'b': 7499},
      items: [
        (label: 'Shared', paise: 5001, members: ['a', 'b']),
        (label: 'Drink', paise: 4999, members: ['b']),
      ],
    );
    a.validate(10000);
    expect(
      Allocation.fromJson(jsonDecode(jsonEncode(a.toJson()))).personal(10000),
      2501,
    );
  });
  test('Full refund leaves no category or phantom income', () {
    final a = Allocation(payments: [(member: '', paise: 120000, at: date)]);
    final stats = MonthlyStats.fromExpenses([
      expense().copyWith(allocation: a),
    ], date);
    expect(stats.spent, 0);
    expect(stats.income, 0);
    expect(stats.categories, isEmpty);
    expect(
      () => expense(amount: 100).copyWith(allocation: a),
      throwsArgumentError,
    );
  });
  test('Paid bills replace reserves, repeated payments stay ambiguous', () {
    final plan = MoneyPlan()
      ..reserve = 10000
      ..bills.add(const Bill('Lunch', 120000, 10));
    final sum = plan.period(date, [], 200000);
    expect(sum.left, 70000);
    expect(sum.daily, 70000 ~/ 22);
    final posted = plan.period(date, [expense()], 200000);
    expect(posted.left, sum.left);
    expect(posted.pending, 0);
    expect(
      plan.period(date, [expense(), expense(id: '2')], 200000).pending,
      120000,
    );
    plan.bills[0] = plan.bills[0].toggle(date);
    expect(
      MoneyPlan.fromJson(
        jsonDecode(jsonEncode(plan.toJson())),
      ).period(date, [], 200000).pending,
      0,
    );
  });
  test('Payday clamps to short months and keeps calendar boundaries', () {
    final p = MoneyPlan()
      ..payday = 31
      ..limit = 50000;
    final cycle = p.period(DateTime(2028, 2, 29), [], 0);
    expect(cycle.start, DateTime(2028, 2, 29));
    expect(cycle.end, DateTime(2028, 3, 31));
    expect(cycle.days, 31);
    expect(p.period(DateTime(2027, 1, 1), [], 0).start, DateTime(2026, 12, 31));
    expect(
      contributionCount(
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        'monthly',
      ),
      2,
    );
    expect(contributionCount(date, DateTime(2026, 12, 17), 'weekly'), 2);
  });
  test(
    'Merchant matching is exact and ignores income and payment processors',
    () {
      final plan = MoneyPlan()
        ..rules['tea shop'] = 'food'
        ..rules['paytm'] = 'food';
      for (final name in ['Paytm', 'tea shop 2', 'unknown']) {
        expect(
          plan.categoryFor(name, ExpenseCategory.other),
          ExpenseCategory.other,
        );
      }
      expect(
        plan.categoryFor(' Tea   SHOP ', ExpenseCategory.other),
        ExpenseCategory.food,
      );
      expect(
        plan.categoryFor('Tea Shop', ExpenseCategory.income),
        ExpenseCategory.income,
      );
      expect(
        SubscriptionService.detect([
          expense(),
          expense(at: DateTime(2026, 11, 10), category: ExpenseCategory.income),
        ]),
        isEmpty,
      );
    },
  );
  test('Recap compares only the same weekdays and excludes income', () {
    final r = Recap.forDate([
      expense(),
      expense(amount: 550, at: DateTime(2026, 12, 3)),
      expense(at: DateTime(2026, 12, 4)),
      expense(category: ExpenseCategory.income),
    ], date);
    expect(r.current, 120000);
    expect(r.previous, 55000);
    expect(r.changes[ExpenseCategory.food], 65000);
  });
  testWidgets('Subscription calendar marks upcoming bills and changes months', (
    tester,
  ) async {
    final r = Records();
    r.plan.bills.add(Bill('Monthly pass', 3500, DateTime.now().day));
    await tester.pumpWidget(shell(const PlanScreen(), r));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subscription calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly pass'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly pass'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Subscription calendar'), findsOneWidget);
  });
  testWidgets('Spending plan supports a short month and narrow layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final r = Records();
    r.plan.bills.add(const Bill('Rent', 600000, 31));
    await tester.pumpWidget(shell(const PlanScreen(), r));
    await tester.pumpAndSettle();
    expect(find.text('Bills this cycle'), findsOneWidget);
    expect(find.text('Add monthly bill'), findsOneWidget);
    expect(find.text('Weekly recap'), findsNothing);
    expect(find.text('Merchant rules'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Linked group split saves one record and keeps original debit', (
    tester,
  ) async {
    final r = Records();
    final row = r.expenses.first;
    await tester.pumpWidget(shell(AllocationScreen(row), r));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flatmates'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('I paid as'));
    await tester.tap(find.text('I paid as'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asha').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save private split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save private split'));
    await tester.pumpAndSettle();
    expect(r.expenses.first.amount, 120);
    expect(r.expenses.first.grossAmount, 240);
    expect(r.expenses.first.allocation!.outstanding, 12000);
  });
}
