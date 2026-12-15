import 'package:confetti/confetti.dart';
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
import 'package:expense_tracker/screens/startup_splash.dart';
import 'package:expense_tracker/utils/constants.dart';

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

void main() {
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

  testWidgets('launch keeps mark centered, then makes room for the name', (
    tester,
  ) async {
    final animation = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 480),
    );
    addTearDown(animation.dispose);
    await tester.pumpWidget(wrap(StartupSplash(progress: animation)));
    final mark = find.byType(Image);
    final x = tester.getCenter(mark).dx;
    expect(x, 400);
    animation.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    final middle = tester.getCenter(mark).dx;
    await tester.pumpAndSettle();
    final end = tester.getCenter(mark).dx;
    expect(middle, inExclusiveRange(end, x));
    expect(find.text(AppStrings.appName), findsOneWidget);
    animation.reset();
    await tester.pumpWidget(
      wrap(StartupSplash(progress: animation), reduced: true),
    );
    expect(tester.getCenter(mark).dx, end);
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
