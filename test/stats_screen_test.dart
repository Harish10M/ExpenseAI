import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/stats_screen.dart';
import '../integration_test/design_reference_test.dart' show ReferenceExpenses;

void main() {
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
