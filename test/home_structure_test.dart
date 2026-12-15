import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/screens/add_expense_screen.dart';
import 'package:expense_tracker/utils/constants.dart';
import 'package:expense_tracker/widgets/app_tab_frame.dart';
import 'package:expense_tracker/widgets/bottom_nav.dart';
import 'package:expense_tracker/widgets/budget_status_card.dart';
import 'package:expense_tracker/widgets/expense_card.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget;

void main() {
  testWidgets('Empty Home opens quick add with the chosen category', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ExpenseProvider>(
            create: (_) => ReferenceExpenses()..expenses.clear(),
          ),
          ChangeNotifierProvider<BudgetProvider>(
            create: (_) => ReferenceBudget(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recent transactions'), findsNothing);
    expect(find.text('This week'), findsOneWidget);
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Food & Dining'), findsOneWidget);
    expect(find.byType(AddExpenseScreen), findsOneWidget);
  });

  testWidgets('Home has budget and weekly context with one Add bottom sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ExpenseProvider>(
            create: (_) => ReferenceExpenses(),
          ),
          ChangeNotifierProvider<BudgetProvider>(
            create: (_) => ReferenceBudget(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => AppTabFrame(
              currentIndex: 0,
              onTab: (_) {},
              onAdd: () => showQuickExpenseEntry(context),
              body: const HomeScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BudgetStatusCard), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseCard), findsNWidgets(3));
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(find.text('Coffee shop'), findsOneWidget);
    expect(find.text('Grocery store'), findsNothing);
    expect(find.text('View all'), findsOneWidget);
    for (final removed in [
      'Insights',
      'Budget',
      'Review shared expenses',
      'Start a purchase goal',
    ]) {
      expect(find.text(removed), findsNothing);
    }
    expect(find.byTooltip('Add transaction'), findsOneWidget);
    final viewport = find.byKey(const ValueKey('tab-viewport'));
    final beforeKeyboard = tester.getRect(viewport);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    tester.view.viewInsets = FakeViewPadding(
      bottom: 240 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getRect(viewport), beforeKeyboard);
    expect(
      tester.getBottomRight(find.text('Save expense')).dy,
      lessThan(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - 240,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'all tab viewports end above the dock at compact size and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final tab in [0, 1, 3, 4]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: AppTabFrame(
              currentIndex: tab,
              onTab: (_) {},
              onAdd: () {},
              body: ListView(
                children: List.generate(
                  50,
                  (i) => ListTile(title: Text('Row $i')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.appName), findsOneWidget);
        final dockWidget = find.byType(BottomNav);
        for (final label in ['Home', 'Activity', 'Stats', 'Goals']) {
          expect(
            find.descendant(of: dockWidget, matching: find.text(label)),
            findsOneWidget,
          );
        }
        final viewport = tester.getRect(
          find.byKey(const ValueKey('tab-viewport')),
        );
        final dock = tester.getRect(find.byType(BottomNav));
        expect(viewport.bottom, lessThanOrEqualTo(dock.top));
        await tester.drag(find.byType(ListView), const Offset(0, -1500));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const ValueKey('tab-viewport'))).bottom,
          lessThanOrEqualTo(dock.top),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Dock selection moves between tabs and respects reduced motion', (
    tester,
  ) async {
    for (final reducedMotion in [false, true]) {
      var currentIndex = 0;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(reducedMotion),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: StatefulBuilder(
            builder: (_, setState) => Scaffold(
              bottomNavigationBar: BottomNav(
                currentIndex: currentIndex,
                onTap: (index) => setState(() => currentIndex = index),
                onAddTap: () {},
              ),
            ),
          ),
        ),
      );
      final pill = find.descendant(
        of: find.byType(AnimatedSlide),
        matching: find.byType(DecoratedBox),
      );
      final start = tester.getTopLeft(pill).dx;
      await tester.tap(find.byTooltip('Activity'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final during = tester.getTopLeft(pill).dx;
      await tester.pumpAndSettle();
      final end = tester.getTopLeft(pill).dx;

      expect(end, greaterThan(start));
      expect(during, reducedMotion ? end : inExclusiveRange(start, end));
    }
  });

  testWidgets('budget progress handles unset and exceeded budgets', (
    tester,
  ) async {
    for (final budget in [0.0, 100.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: BudgetStatusCard(spent: 125, budget: budget)),
        ),
      );
      await tester.pumpAndSettle();
      final progress = find.byType(LinearProgressIndicator);
      if (budget == 0) {
        expect(progress, findsNothing);
      } else {
        expect(tester.widget<LinearProgressIndicator>(progress).value, 1);
      }
      expect(
        find.textContaining(
          budget == 0 ? 'No monthly budget set' : 'over budget',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
