import 'package:expense_tracker/services/budget_cache.dart';
import 'package:expense_tracker/models/budget.dart';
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
import 'package:expense_tracker/widgets/spending_breakdown.dart';
import 'package:expense_tracker/widgets/spending_hero.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget;

class _Refreshing extends ReferenceBudget {
  void loadBudgetsForTest() => notifyListeners();
  @override
  bool get isLoading => true;
}

void main() {
  test('Saved budget is valid only for the right month and account', () {
    final month = DateTime(2026, 12);
    final raw = BudgetCache.encode(month, [
      Budget(
        id: 'id',
        userId: 'a',
        category: 'food',
        amount: 125.50,
        month: 12,
        year: 2026,
      ),
    ]);
    expect(BudgetCache.decode(raw, 'a', month)!.single.amount, 125.50);
    expect(BudgetCache.decode(raw, 'b', month), isNull);
    expect(BudgetCache.decode(raw, 'a', DateTime(2027, 1)), isNull);
    expect(BudgetCache.decode('broken', 'a', month), isNull);
  });
  testWidgets('Home keeps saved figures during refresh and enters once', (
    t,
  ) async {
    final budget = _Refreshing();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ExpenseProvider>(
            create: (_) => ReferenceExpenses(),
          ),
          ChangeNotifierProvider<BudgetProvider>.value(value: budget),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HomeScreen(animateSpendingWave: false)),
        ),
      ),
    );
    final hero = find.byType(BudgetStatusCard);
    expect(hero, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final start = t.getTopLeft(hero);
    await t.pumpAndSettle();
    final end = t.getTopLeft(hero);
    expect(end.dy, lessThan(start.dy));
    final breakdown = t.getRect(find.byType(SpendingBreakdown));
    final banner = t.getRect(find.byType(SpendingHero));
    final surface = t.getRect(find.byType(SpendingCardSurface));
    expect(banner.topLeft, breakdown.topLeft);
    expect(breakdown.topLeft, surface.topLeft);
    expect(banner.width, surface.width);
    budget.loadBudgetsForTest();
    await t.pump();
    expect(t.getTopLeft(hero), end);
  });

  testWidgets('Eye masks numbers without hiding Home or blocking navigation', (
    tester,
  ) async {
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
          home: AppTabFrame(
            body: const HomeScreen(animateSpendingWave: false),
            currentIndex: 0,
            onTab: (_) {},
            onAdd: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final numbers = find.byWidgetPredicate(
      (w) => w is Text && RegExp(r'[0-9]').hasMatch(w.data ?? ''),
    );
    expect(numbers, findsWidgets);
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(numbers, findsNothing);
    expect(find.textContaining('•••'), findsWidgets);
    expect(find.byType(BudgetStatusCard), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(numbers, findsNothing);
    await tester.tap(find.byTooltip('Show amounts'));
    await tester.pumpAndSettle();
    expect(numbers, findsWidgets);
  });
  testWidgets('Only the budget button opens the editor', (tester) async {
    var opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BudgetStatusCard(
            spent: 20,
            budget: 100,
            onSetBudget: () => opens++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('left in budget'));
    await tester.tap(find.byType(LinearProgressIndicator));
    await tester.tap(find.textContaining('spent'));
    expect(opens, 0);
    await tester.tap(find.text('Edit budget'));
    expect(opens, 1);
  });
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
          home: const Scaffold(body: HomeScreen(animateSpendingWave: false)),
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
              body: const HomeScreen(animateSpendingWave: false),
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
      final semantics = tester.ensureSemantics();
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
        expect(find.bySemanticsLabel(AppStrings.appName), findsOneWidget);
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
      semantics.dispose();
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
