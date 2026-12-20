import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/stats_screen.dart';
import 'package:expense_tracker/widgets/home_privacy.dart';
import 'package:expense_tracker/utils/motion.dart';
import 'package:expense_tracker/utils/formatters.dart';
import 'package:intl/intl.dart';
import '../integration_test/design_reference_test.dart' show ReferenceExpenses;

void main() {
  testWidgets(
    'Daily chart selection and both drilldowns respect hidden amounts',
    (tester) async {
      tester.view.physicalSize = const Size(390, 940);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final records = ReferenceExpenses();
      final now = DateTime.now();
      final first = DateTime(now.year, now.month);
      final coffee = records.expenses.first.copyWith(date: first);
      records.expenses
        ..clear()
        ..add(coffee);
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseProvider>(
          create: (_) => records,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HomePrivacy(hidden: true, child: StatsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      void checkHidden() => expect(
        find.textContaining(CurrencyFormatter.formatPrecise(coffee.amount)),
        findsNothing,
      );
      checkHidden();
      final chart = tester.getRect(find.byType(ChartEntrance).first);
      await tester.tapAt(chart.centerLeft + const Offset(2, 0));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('${DateFormat('d MMM').format(first)} · '),
        findsOneWidget,
      );
      expect(find.textContaining('Peak'), findsNothing);
      checkHidden();
      await tester.tap(find.byTooltip('View spending by day'));
      await tester.pumpAndSettle();
      checkHidden();
      await tester.tap(find.text(DateFormat('EEE, d MMM').format(first)));
      await tester.pumpAndSettle();
      expect(find.text('Coffee shop'), findsOneWidget);
      checkHidden();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(coffee.category.label));
      await tester.tap(find.text(coffee.category.label));
      await tester.pumpAndSettle();
      expect(find.text('Coffee shop'), findsOneWidget);
      checkHidden();
    },
  );

  testWidgets(
    'Stats is readable at narrow width with large text and has a real empty month',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final records = ReferenceExpenses();
      final now = DateTime.now();
      for (var i = 0; i < records.expenses.length; i++) {
        records.expenses[i] = records.expenses[i].copyWith(
          date: DateTime(now.year, now.month, i + 1),
        );
      }
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseProvider>(
          create: (_) => records,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const StatsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recorded spending'), findsOneWidget);
      expect(find.text('Net recorded'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('No records this month'), findsOneWidget);
      expect(find.text('Recorded spending'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
