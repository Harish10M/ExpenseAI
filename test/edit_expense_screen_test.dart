import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/edit_expense_screen.dart';
import 'package:expense_tracker/services/money_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Records extends ChangeNotifier implements ExpenseProvider {
  Expense? saved;
  @override
  final MoneyPlan plan = MoneyPlan();
  @override
  int get transactionImportSession => 1;
  @override
  Future<void> updateExpense(Expense updated) async {
    saved = updated;
  }

  @override
  Future<void> changePlan(void Function(MoneyPlan) change) async {
    change(plan);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final item = Expense(
    id: 'entry',
    title: 'Coffee',
    merchant: 'Bean House',
    amount: 245,
    category: ExpenseCategory.food,
    date: DateTime(2025, 2, 3, 11, 35),
  );
  Future<_Records> open(WidgetTester t, {bool dark = false}) async {
    final records = _Records();
    await t.pumpWidget(
      ChangeNotifierProvider<ExpenseProvider>(
        create: (_) => records,
        child: MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EditExpenseScreen(expense: item),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    return records;
  }

  testWidgets(
    'Theme and category sheet keep edits and save the rule only on request',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final records = await open(t);
      await t.enterText(find.byType(TextFormField).first, '155.25');
      await t.enterText(find.byType(TextFormField).at(1), 'Lunch');
      await t.enterText(find.byType(TextFormField).last, 'With friends');
      await t.tap(find.byTooltip('Switch theme'));
      await t.pumpAndSettle();
      await t.tap(find.text('Food & Dining'));
      await t.pumpAndSettle();
      await t.tap(find.text('Transport'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remember this category'));
      await t.pumpAndSettle();
      expect(records.saved, isNull);
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      expect(records.saved!.category, ExpenseCategory.transport);
      expect(records.saved!.date, item.date);
      expect(records.saved!.amount, 155.25);
      expect(records.saved!.title, 'Lunch');
      expect(records.saved!.notes, 'With friends');
      expect(records.plan.rules['bean house'], 'transport');
      expect(find.text('Open'), findsOneWidget);
    },
  );
  testWidgets('Invalid amounts and unsaved split stay in editor', (t) async {
    final records = await open(t, dark: true);
    await t.enterText(find.byType(TextFormField).first, '0');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect(find.text('Enter a valid amount'), findsOneWidget);
    await t.tap(find.text('Split or record a refund'));
    await t.pumpAndSettle();
    expect(
      find.text('Save your edits before managing this payment.'),
      findsOneWidget,
    );
    expect(records.saved, isNull);
  });
}
