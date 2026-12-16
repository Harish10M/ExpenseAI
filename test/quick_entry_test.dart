import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/merchant_category_matcher.dart';
import 'package:expense_tracker/widgets/app_tab_frame.dart';
import 'package:expense_tracker/widgets/expense_card.dart';
import 'package:expense_tracker/screens/transactions_screen.dart';
import '../integration_test/design_reference_test.dart' show ReferenceExpenses;

class RecordingExpenses extends ReferenceExpenses {
  Expense? saved;
  bool fail = false;
  int attempts = 0;
  Duration latency = Duration.zero;
  @override
  Future<Expense> addExpense({
    required String title,
    required double amount,
    required ExpenseCategory category,
    required DateTime date,
    String? notes,
    String? customCategoryId,
    String? merchant,
    ExpenseSource source = ExpenseSource.manual,
    ExpenseReviewStatus reviewStatus = ExpenseReviewStatus.confirmed,
  }) async {
    attempts++;
    if (latency != Duration.zero) await Future<void>.delayed(latency);
    if (fail) throw StateError('test failure');
    saved = Expense(
      id: 'saved',
      title: title,
      amount: amount,
      category: category,
      date: date,
      notes: notes,
      merchant: merchant,
      source: source,
    );
    return saved!;
  }
}

Future<void> openEntry(WidgetTester tester, RecordingExpenses data) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<ExpenseProvider>.value(
      value: data,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuickExpenseEntry(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('compact Add keeps 48px targets and rejects duplicate submits', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 700);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final data = RecordingExpenses()
      ..latency = const Duration(milliseconds: 450);
    await openEntry(t, data);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await t.enterText(find.byKey(const ValueKey('entry-amount')), '70');
    await t.tap(find.text('Save expense'));
    await t.tap(find.text('Save expense'));
    await t.pump(const Duration(milliseconds: 175));
    await t.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(data.attempts, 1);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Split'), findsOneWidget);
    expect(data.saved?.amount, 70);
  });
  testWidgets('invalid paste cannot submit the amount it replaced', (t) async {
    final data = RecordingExpenses();
    await openEntry(t, data);
    final field = find.byKey(const ValueKey('entry-amount'));
    await t.enterText(field, '12');
    await t.enterText(field, '1,23,4');
    await t.tap(find.text('Save expense'));
    await t.pumpAndSettle();
    expect(data.attempts, 0);
    expect(find.textContaining('Check the amount'), findsOneWidget);
  });
  testWidgets('grouped paste replaces the old amount', (tester) async {
    final data = RecordingExpenses();
    await openEntry(tester, data);
    final field = find.byKey(const ValueKey('entry-amount'));
    await tester.enterText(field, '12');
    await tester.enterText(field, '1,23,456.78');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(data.saved?.amount, 123456.78);
  });
  test(
    'matching is conservative and Uncategorized persists separately from Other',
    () {
      for (final merchant in ['', 'Unknown', 'Superuber shop']) {
        expect(
          MerchantCategoryMatcher.match(merchant),
          ExpenseCategory.uncategorized,
        );
      }
      expect(
        MerchantCategoryMatcher.match('UBER * TRIP'),
        ExpenseCategory.transport,
      );
      expect(
        MerchantCategoryMatcher.match('Zomato Delivery'),
        ExpenseCategory.food,
      );
      final expense = Expense(
        id: 'x',
        title: 'Uncategorized',
        amount: 12,
        category: ExpenseCategory.uncategorized,
        date: DateTime(2026),
      );
      expect(
        Expense.fromJson(expense.toJson()).category,
        ExpenseCategory.uncategorized,
      );
      expect(ExpenseCategory.fromString('other'), ExpenseCategory.other);
    },
  );
  testWidgets(
    'amount-only entry saves Uncategorized and hidden details stay hidden',
    (tester) async {
      final data = RecordingExpenses();
      await openEntry(tester, data);
      expect(find.text('Uncategorized'), findsOneWidget);
      expect(find.text('Scan receipt with AI'), findsNothing);
      expect(find.text('Date & time'), findsNothing);
      expect(find.byKey(const ValueKey('entry-notes')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('entry-amount')),
        '12.50',
      );
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(data.saved?.amount, 12.5);
      expect(data.saved?.category, ExpenseCategory.uncategorized);
      expect(data.saved?.merchant, isNull);
      expect(data.saved?.source, ExpenseSource.manual);
    },
  );
  testWidgets('Keyboard moves from amount to optional merchant and saves', (
    tester,
  ) async {
    final data = RecordingExpenses();
    await openEntry(tester, data);
    final amount = find.byKey(const ValueKey('entry-amount'));
    final merchant = find.byKey(const ValueKey('entry-merchant'));
    expect(tester.widget<TextField>(amount).focusNode!.hasFocus, isTrue);

    await tester.enterText(amount, '249.50');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(merchant).focusNode!.hasFocus, isTrue);
    await tester.enterText(merchant, 'Coffee shop');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(data.saved?.amount, 249.5);
    expect(data.saved?.merchant, 'Coffee shop');
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('manual category wins and details survive collapsing', (
    tester,
  ) async {
    await openEntry(tester, RecordingExpenses());
    await tester.tap(find.text('More details'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('entry-merchant')),
      'Uber',
    );
    await tester.pumpAndSettle();
    expect(find.text('Suggested: Transport'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('category-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('entry-merchant')),
      'Netflix',
    );
    await tester.pumpAndSettle();
    expect(find.text('Food & Dining'), findsOneWidget);
    expect(find.text('Suggested: Entertainment'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('entry-notes')));
    await tester.enterText(
      find.byKey(const ValueKey('entry-notes')),
      'Keep this note',
    );
    await tester.ensureVisible(find.text('Less details'));
    await tester.tap(find.text('Less details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More details'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('entry-notes')))
          .controller!
          .text,
      'Keep this note',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('invalid amount and save failure preserve the entry', (
    tester,
  ) async {
    final data = RecordingExpenses()..fail = true;
    await openEntry(tester, data);
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('entry-amount')), '42');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '42',
    );
  });
  testWidgets(
    'compact Activity shows a complete row and Type is independent of Source',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseProvider>(
          create: (_) => ReferenceExpenses(),
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: AppTabFrame(
              currentIndex: 1,
              onTab: (_) {},
              onAdd: () {},
              body: const TransactionsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final firstRow = tester.getRect(find.byType(ExpenseCard).first);
      expect(
        firstRow.bottom,
        lessThan(
          tester.getRect(find.byKey(const ValueKey('tab-viewport'))).bottom,
        ),
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Income').last);
      await tester.pumpAndSettle();
      expect(find.text('Monthly salary'), findsOneWidget);
      expect(find.text('Coffee shop'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Source'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Source'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Receipt').last);
      await tester.pumpAndSettle();
      expect(find.text('No matching transactions'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All sources').last);
      await tester.pumpAndSettle();
      expect(find.text('Monthly salary'), findsOneWidget);
      expect(find.text('Coffee shop'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('compact default offers merchant and protects a nonempty draft', (
    tester,
  ) async {
    await openEntry(tester, RecordingExpenses());
    expect(find.byKey(const ValueKey('entry-merchant')), findsOneWidget);
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(440));
    await tester.enterText(find.byKey(const ValueKey('entry-amount')), '75');
    await tester.tap(find.byTooltip('Close entry'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '75',
    );
    await tester.tap(find.byTooltip('Close entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });
  testWidgets('income is explicit and category search excludes income', (
    tester,
  ) async {
    final data = RecordingExpenses();
    await openEntry(tester, data);
    await tester.tap(find.byKey(const ValueKey('category-chip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('category-income')), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search categories'),
      'food',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('category-food')), findsOneWidget);
    expect(find.byKey(const ValueKey('category-transport')), findsNothing);
    await tester.tap(find.byTooltip('Close category picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('entry-amount')), '1500');
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(data.saved?.category, ExpenseCategory.income);
    expect(find.text('Income saved'), findsOneWidget);
  });
}
