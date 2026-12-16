import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/widgets/expense_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
  });

  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  for (final mode in Brightness.values) {
    testWidgets(
      'Signed amounts use red for spending and green for income in $mode',
      (tester) async {
        for (final income in [false, true]) {
          final expense = Expense(
            id: 'sample',
            title: 'Sample',
            amount: 100,
            category: income ? ExpenseCategory.income : ExpenseCategory.food,
            date: DateTime(2026),
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: mode),
              home: Scaffold(
                body: ExpenseCard(expense: expense, onTap: () {}),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final color = tester
              .widget<Text>(find.textContaining(income ? '+₹100' : '−₹100'))
              .style!
              .color!;
          expect(
            income ? color.g : color.r,
            greaterThan(income ? color.r : color.g),
          );
        }
      },
    );
  }

  testWidgets(
    'uncertain automatic transaction remains usable on small screens',
    (tester) async {
      final expense = Expense(
        id: 'captured-1',
        title: 'Unknown merchant with a very long transaction title',
        amount: 12599,
        category: ExpenseCategory.other,
        date: DateTime(2026, 9, 5),
        merchant: 'Unknown',
        source: ExpenseSource.notification,
        reviewStatus: ExpenseReviewStatus.needsReview,
      );

      await tester.pumpWidget(_testApp(expense, textScale: 1.5));
      await tester.pumpAndSettle();

      expect(find.text('Needs review'), findsOneWidget);
      expect(find.textContaining('₹12,599'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('manual transaction does not show an automatic source badge', (
    tester,
  ) async {
    final expense = Expense(
      id: 'manual-1',
      title: 'Coffee',
      amount: 180,
      category: ExpenseCategory.food,
      date: DateTime(2026, 9, 5),
    );

    await tester.pumpWidget(_testApp(expense));
    await tester.pumpAndSettle();

    expect(find.text('Automatically captured'), findsNothing);
    expect(find.text('Receipt scanned'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(Expense expense, {double textScale = 1}) {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        surface: Color(0xFF101722),
        onSurface: Color(0xFFF7F9FC),
        onSurfaceVariant: Color(0xFFA7B0BF),
        outline: Color(0xFF334155),
      ),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: ExpenseCard(expense: expense, onDelete: () {}, onTap: () {}),
      ),
    ),
  );
}
