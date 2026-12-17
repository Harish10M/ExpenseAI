import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/providers/app_lock_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/providers/theme_provider.dart';
import 'package:expense_tracker/screens/settings_screen.dart';
import 'package:expense_tracker/utils/formatters.dart';
import '../integration_test/design_reference_test.dart'
    show ReferenceBudget, ReferenceExpenses;

class _Lock extends ChangeNotifier implements AppLockProvider {
  @override
  bool dailyReminderEnabled = false;
  @override
  bool isEnabled = true;
  @override
  int timeoutMinutes = 5;
  @override
  Future<void> setDailyReminder(bool enabled) async {
    dailyReminderEnabled = enabled;
    notifyListeners();
  }

  @override
  Future<void> setTimeoutMinutes(int minutes) async {
    timeoutMinutes = minutes;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Budget extends ReferenceBudget {
  @override
  double getBudgetAmount(String category) => category == 'food' ? 500 : 0;
  @override
  Future<bool> setBudget({
    required String category,
    required double amount,
  }) async => false;
}

class _Expenses extends ReferenceExpenses {
  @override
  Map<ExpenseCategory, double> get categoryBreakdown => {
    ExpenseCategory.food: 240,
  };
  @override
  int get transactionImportSession => 1;
  @override
  int get pendingSyncCount => 1;
}

Future<void> mountSettings(
  WidgetTester t, {
  double width = 393,
  double height = 852,
  double scale = 1,
  bool light = false,
}) async {
  SharedPreferences.setMockInitialValues({
    'appThemeId': light ? 'light' : 'dark',
  });
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(() => CurrencyFormatter.updateSymbol('₹'));
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<AppLockProvider>(create: (_) => _Lock()),
        ChangeNotifierProvider<BudgetProvider>(create: (_) => _Budget()),
        ChangeNotifierProvider<ExpenseProvider>(create: (_) => _Expenses()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.of(theme.themeId),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const SettingsScreen(),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester t, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'preferences show current choices and keep secondary options hidden',
    (t) async {
      await mountSettings(t);
      expect(find.text('Light'), findsNothing);
      expect(find.text(r'Dollar · $'), findsNothing);
      expect(find.text('Monthly PDF report'), findsNothing);
      await tapLabel(t, 'Currency');
      await tapLabel(t, r'Dollar · $');
      expect(find.text(r'$15,000'), findsOneWidget);
      await tapLabel(t, 'Appearance');
      await tapLabel(t, 'Light');
      expect(
        Theme.of(t.element(find.text('Settings'))).brightness,
        Brightness.light,
      );
      await tapLabel(t, 'Daily reminder');
      expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tapLabel(t, 'Export data');
      expect(find.text('Monthly PDF report'), findsOneWidget);
      expect(find.text('Save CSV file'), findsOneWidget);
    },
  );
  testWidgets(
    'compact light theme keeps privacy, SMS and sign-out warning reachable',
    (t) async {
      await mountSettings(t, width: 320, height: 640, scale: 1.5, light: true);
      await tapLabel(t, 'Privacy & app lock');
      await tapLabel(t, 'Lock after');
      await tapLabel(t, '15 minutes');
      expect(find.text('15 minutes'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await tapLabel(t, 'Capture & SMS');
      await tapLabel(t, 'Capture history');
      expect(find.textContaining('Review rules apply'), findsOneWidget);
      await tapLabel(t, 'Capture history');
      await tapLabel(t, 'Import transaction SMS');
      expect(find.text('Scan SMS inbox'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await tapLabel(t, 'Sign out');
      expect(find.textContaining('only saved on this device'), findsOneWidget);
      await tapLabel(t, 'Cancel');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('budget retains input after invalid amount and failed save', (
    t,
  ) async {
    await mountSettings(t, width: 320, height: 640, scale: 1.3);
    await tapLabel(t, 'Budget & savings');
    await tapLabel(t, 'Food & Dining');
    await t.enterText(find.byType(TextField), '0');
    await tapLabel(t, 'Save limit');
    expect(find.textContaining('greater than zero'), findsOneWidget);
    await t.enterText(find.byType(TextField), '750');
    await tapLabel(t, 'Save limit');
    expect(find.textContaining('Could not update'), findsOneWidget);
    expect(find.text('750'), findsOneWidget);
    await tapLabel(t, 'Cancel');
    await t.drag(find.byType(ListView).first, const Offset(0, 600));
    await t.pumpAndSettle();
    await tapLabel(t, 'Spending by category');
    expect(t.takeException(), isNull);
  });
}
