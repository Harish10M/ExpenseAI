import 'package:confetti/confetti.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/services/money_plan.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget;

import 'package:expense_tracker/models/goal.dart';
import 'package:expense_tracker/providers/goal_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/screens/goals_screen.dart';
import 'package:expense_tracker/screens/auth/signup_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/utils/motion.dart';
import 'package:expense_tracker/widgets/spending_hero.dart';
import 'package:expense_tracker/screens/startup_splash.dart';

Widget wrap(Widget child, {bool reduced = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child,
    ),
  ),
);

class GoalsFixture extends ChangeNotifier implements GoalProvider {
  final now = DateTime.now();
  @override
  bool get isLoading => false;
  @override
  List<FinancialGoal> get goals => [
    FinancialGoal(
      id: '1',
      userId: 'sample',
      title: 'Trip',
      targetAmount: 100,
      currentAmount: 100,
      deadline: now,
      createdAt: now,
      iconName: 'flight',
      colorHex: 'B18AFF',
      isCompleted: true,
    ),
    FinancialGoal(
      id: '2',
      userId: 'sample',
      title: 'Laptop',
      targetAmount: 100,
      currentAmount: 90,
      deadline: now,
      createdAt: now,
      iconName: 'laptop',
      colorHex: 'B18AFF',
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class PlanningFixture extends ReferenceExpenses {
  @override
  final MoneyPlan plan = MoneyPlan()..reserve = 100000;
  @override
  Future<void> changePlan(void Function(MoneyPlan) change) async {
    change(plan);
    notifyListeners();
  }
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets('Spending hero preserves exact paise on entry ($reduced)', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: SpendingHero(
              title: 'Spent this cycle',
              amount: 1234.56,
              action: 'View activity',
              onAction: () {},
            ),
          ),
          reduced: reduced,
        ),
      );
      expect(find.text('₹1,234.56'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('₹1,234.56'), findsOneWidget);
    });
  }
  testWidgets('spending wave loops independently of spending updates', (
    tester,
  ) async {
    var visible = true;
    var amount = 1234.56;
    var spendingRevision = 0;
    late StateSetter changeVisibility;
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              changeVisibility = setState;
              return TickerMode(
                enabled: visible,
                child: SpendingCardSurface(
                  animateWave: true,
                  child: SpendingHero(
                    title: 'Spent this cycle',
                    amount: amount,
                    action: 'View activity',
                    onAction: () {},
                    spendingRevision: spendingRevision,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(seconds: 15));
    expect(tester.binding.hasScheduledFrame, isTrue);
    expect(find.text('₹1,234.56'), findsOneWidget);

    changeVisibility(() => visible = false);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    changeVisibility(() => visible = true);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    expect(find.text('₹1,234.56'), findsOneWidget);

    changeVisibility(() => amount = 1230.56);
    await tester.pump();
    expect(find.text('₹1,230.56'), findsOneWidget);

    changeVisibility(() {
      amount = 1359.56;
      spendingRevision++;
    });
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('₹1,359.56'), findsOneWidget);
  });
  testWidgets('a chart starts its entrance when it scrolls into view', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    double elapsed = 0;
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: ListView(
            controller: scroll,
            cacheExtent: 400,
            children: [
              const SizedBox(height: 750),
              ChartEntrance(
                builder: (context, progress) => AnimatedBuilder(
                  animation: progress,
                  builder: (context, _) {
                    elapsed = progress.value;
                    return const SizedBox(height: 100);
                  },
                ),
              ),
              const SizedBox(height: 500),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(elapsed, 0);

    scroll.jumpTo(350);
    await tester.pumpAndSettle();
    expect(elapsed, 1);
  });
  testWidgets(
    'Planning a goal does not record a contribution or raise an existing reserve',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final data = PlanningFixture();
      final goals = GoalsFixture();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GoalProvider>.value(value: goals),
            ChangeNotifierProvider<ExpenseProvider>.value(value: data),
            ChangeNotifierProvider<BudgetProvider>(
              create: (_) => ReferenceBudget(),
            ),
            ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ],
          child: wrap(const GoalsScreen()),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Laptop'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Plan this payday'));
      await t.pumpAndSettle();
      await t.tap(find.text('Plan this payday'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '6');
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(data.plan.assignments(DateTime.now(), {'2'}), {'2': 600});
      expect(data.plan.reserve, 100000);
      expect(goals.goals.last.currentAmount, 90);
    },
  );
  for (final reduced in [false, true]) {
    testWidgets('press maintains layout and respects reduced motion $reduced', (
      t,
    ) async {
      await t.pumpWidget(
        wrap(
          const Center(
            child: PressFeedback(
              child: ColoredBox(
                color: Colors.blue,
                child: SizedBox(width: 140, height: 56),
              ),
            ),
          ),
          reduced: reduced,
        ),
      );
      final target = find.byType(PressFeedback);
      final before = t.getRect(target);
      final gesture = await t.startGesture(before.center);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      final transform = find.descendant(
        of: target,
        matching: find.byType(Transform),
      );
      expect(
        t.widget<Transform>(transform).transform.entry(0, 0),
        reduced ? 1 : .985,
      );
      expect(t.getRect(target), before);
      await gesture.cancel();
      await t.pumpAndSettle();
      expect(t.widget<Transform>(transform).transform.entry(0, 0), 1);
    });
  }
  testWidgets('returning to saved goals does not celebrate or loop', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<GoalProvider>(create: (_) => GoalsFixture()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: wrap(const GoalsScreen()),
      ),
    );
    await t.pump();
    final confetti = t.widget<ConfettiWidget>(find.byType(ConfettiWidget));
    expect(confetti.confettiController.state, ConfettiControllerState.stopped);
    await t.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    await t.tap(find.text('Laptop'));
    await t.pumpAndSettle();
    expect(find.text('Contribute'), findsOneWidget);
  });
  testWidgets('sign-up settles without an idle background animation', (
    t,
  ) async {
    await t.pumpWidget(wrap(const SignupScreen()));
    await t.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.text('Create Account'), findsWidgets);
  });

  testWidgets('splash reveals the wordmark, rupee, then dollar', (
    tester,
  ) async {
    final animation = AnimationController(
      vsync: tester,
      duration: StartupSplash.entranceDuration,
    );
    addTearDown(animation.dispose);
    await tester.pumpWidget(wrap(StartupSplash(progress: animation)));

    double opacityOf(String text) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Opacity))
              .first,
        )
        .opacity;

    animation.value = .40;
    await tester.pump();
    expect(opacityOf('harchu'), greaterThan(.95));
    expect(opacityOf('₹'), 0);
    expect(opacityOf(r'$'), 0);

    animation.value = 800 / StartupSplash.entranceDuration.inMilliseconds;
    await tester.pump();
    expect(opacityOf('₹'), greaterThan(0));
    expect(opacityOf(r'$'), 0);

    animation.value = 1;
    await tester.pump();
    final mark = find.byType(Image);
    final settled = tester.getCenter(mark);
    expect(opacityOf(r'$'), .92);

    animation.reset();
    await tester.pumpWidget(
      wrap(StartupSplash(progress: animation), reduced: true),
    );
    expect(opacityOf('harchu'), 1);
    expect(opacityOf('₹'), .92);
    expect(opacityOf(r'$'), .92);
    expect(tester.getCenter(mark), settled);
  });
  for (final reduced in [true, false]) {
    testWidgets(
      'tabs keep state, mute hidden screens and respect motion setting $reduced',
      (t) async {
        var index = 0;
        late StateSetter change;
        await t.pumpWidget(
          wrap(
            Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  change = setState;
                  return MotionTabs(
                    index: index,
                    children: const [
                      Center(child: TextField()),
                      Center(child: Text('Activity')),
                    ],
                  );
                },
              ),
            ),
            reduced: reduced,
          ),
        );
        await t.enterText(find.byType(TextField), 'draft');
        change(() => index = 1);
        await t.pump();
        final field = t.element(find.byType(TextField, skipOffstage: false));
        expect(TickerMode.valuesOf(field).enabled, isFalse);
        expect(
          TickerMode.valuesOf(t.element(find.text('Activity'))).enabled,
          isTrue,
        );
        final start = t.getCenter(find.text('Activity')).dx;
        await t.pumpAndSettle();
        expect(start, reduced ? 400 : greaterThan(400));
        change(() => index = 0);
        await t.pumpAndSettle();
        expect(find.text('draft'), findsOneWidget);
      },
    );
    testWidgets('progress interpolates only when motion is enabled $reduced', (
      t,
    ) async {
      Widget track(double value) => wrap(
        Scaffold(body: ProgressTrack(value: value)),
        reduced: reduced,
      );
      double value() => t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value!;
      await t.pumpWidget(track(.15));
      await t.pumpAndSettle();
      await t.pumpWidget(track(.85));
      await t.pump(const Duration(milliseconds: 100));
      expect(value(), reduced ? .85 : inExclusiveRange(.15, .85));
      await t.pumpAndSettle();
      expect(value(), .85);
    });
  }
}
