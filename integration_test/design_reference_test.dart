import 'package:flutter/material.dart';
import 'package:expense_tracker/data/expense_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/goal.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/goal_provider.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/screens/transactions_screen.dart';
import 'package:expense_tracker/widgets/app_tab_frame.dart';

class ReferenceExpenses extends ChangeNotifier implements ExpenseProvider {
  @override
  Map<String, String> captureInfo = const {};
  @override
  final expenses = [
    Expense(
      id: 'reference-1',
      title: 'Coffee shop',
      merchant: 'Coffee shop',
      amount: 240,
      category: ExpenseCategory.food,
      date: DateTime(2026, 9, 8, 10, 15),
    ),
    Expense(
      id: 'reference-2',
      title: 'Monthly salary',
      amount: 42500,
      category: ExpenseCategory.income,
      date: DateTime(2026, 9, 7, 9, 30),
    ),
    Expense(
      id: 'reference-3',
      title: 'Spotify Premium',
      amount: 119,
      category: ExpenseCategory.entertainment,
      date: DateTime(2026, 9, 6, 11, 47),
    ),
    Expense(
      id: 'reference-4',
      title: 'Grocery store',
      amount: 1640,
      category: ExpenseCategory.shopping,
      date: DateTime(2026, 8, 29, 18, 20),
    ),
  ];
  @override
  bool get isLoading => false;
  @override
  bool get isSyncing => false;
  @override
  int get pendingSyncCount => 0;
  @override
  String? get loadError => null;
  @override
  bool get hasNotificationPermission => true;
  @override
  bool listenerConnected = true;
  @override
  bool checking = false;
  @override
  bool get storageReady => true;
  @override
  bool get smsFallback => false;
  @override
  String lastCapture = 'No alerts processed this session';
  @override
  List<PaymentCapture> heldPayments = [];
  @override
  Future<void> checkTracking() async {}
  @override
  Future<void> setFallback(bool enabled) async {}
  @override
  Future<void> recheckNotificationPermission() async {}
  @override
  Future<void> loadData() async {}
  @override
  double get monthlyTotal => 359;
  @override
  List<Expense> get expensesNeedingReview => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class ReferenceBudget extends ChangeNotifier implements BudgetProvider {
  @override
  bool get isLoading => false;
  @override
  double get totalMonthlyBudget => 15000;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class ReferenceGoals extends ChangeNotifier implements GoalProvider {
  @override
  List<FinancialGoal> get activeGoals => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class ReferenceShell extends StatefulWidget {
  const ReferenceShell({super.key, this.initialIndex = 0});
  final int initialIndex;
  @override
  State<ReferenceShell> createState() => _ReferenceShellState();
}

class _ReferenceShellState extends State<ReferenceShell> {
  late int index = widget.initialIndex;
  @override
  Widget build(BuildContext context) => AppTabFrame(
    currentIndex: index,
    body: IndexedStack(
      index: index,
      children: const [
        HomeScreen(animateSpendingWave: false),
        TransactionsScreen(),
      ],
    ),
    onTab: (value) {
      if (value < 2) setState(() => index = value);
    },
    onAdd: () => showQuickExpenseEntry(context),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('reference screens render and dock filters work on Android', (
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
          ChangeNotifierProvider<GoalProvider>(create: (_) => ReferenceGoals()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const ReferenceShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Activity'));
    await tester.pump(const Duration(milliseconds: 150));

    await tester.pumpAndSettle();
    expect(find.text('Activity'), findsWidgets);

    await tester.ensureVisible(find.byTooltip('Type'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expense').last);
    await tester.pumpAndSettle();
    expect(find.text('Monthly salary').hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
