import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/services/money_plan.dart';
import 'package:expense_tracker/widgets/weekly_recap_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Recap compares matching days and opens the largest category', (
    tester,
  ) async {
    ExpenseCategory? category;
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeeklyRecapPanel(
              recap: Recap(
                68000,
                100000,
                DateTime(2026, 12, 14),
                DateTime(2026, 12, 17),
                {ExpenseCategory.food: -32000},
              ),
              expenses: const [],
              incomplete: false,
              onWeek: () => opened = true,
              onCategory: (value) => category = value,
              onExplain: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('less this week'), findsOneWidget);
    expect(find.text('Same days last week'), findsOneWidget);
    await tester.tap(find.byType(ListTile));
    expect(category, ExpenseCategory.food);
    await tester.ensureVisible(find.text('View week in Activity'));
    await tester.tap(find.text('View week in Activity'));
    expect(opened, isTrue);
  });

  testWidgets('Incomplete data shows daily spending without comparisons', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeeklyRecapPanel(
              recap: Recap(
                68000,
                100000,
                DateTime(2026, 12, 14),
                DateTime(2026, 12, 17),
                {},
              ),
              expenses: const [],
              incomplete: true,
              onWeek: () {},
              onCategory: (_) {},
              onExplain: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Some payments may be missing.'), findsOneWidget);
    expect(find.text('Daily spending'), findsOneWidget);
    expect(find.text('Same days last week'), findsNothing);
  });
}
