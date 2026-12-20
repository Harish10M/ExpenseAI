import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/app_theme.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/goal_provider.dart';
import 'package:expense_tracker/providers/group_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/models/goal.dart';
import 'package:expense_tracker/models/group.dart';
import 'package:expense_tracker/screens/home_screen.dart';
import 'package:expense_tracker/screens/transactions_screen.dart';
import 'package:expense_tracker/screens/groups_screen.dart';
import 'package:expense_tracker/screens/goals_screen.dart';
import 'package:expense_tracker/widgets/app_tab_frame.dart';
import 'design_reference_test.dart'
    show ReferenceExpenses, ReferenceBudget, ReferenceGoals;

class PreviewGoals extends ReferenceGoals {
  @override
  bool get isLoading => false;
  @override
  final goals = [
    FinancialGoal(
      id: 'sample-goal',
      userId: 'sample',
      title: 'New laptop',
      targetAmount: 60000,
      currentAmount: 32450,
      deadline: DateTime(2026, 12, 31),
      iconName: 'laptop',
      colorHex: 'B18AFF',
      createdAt: DateTime(2026, 6, 1),
    ),
  ];
  @override
  List<FinancialGoal> get activeGoals => goals;
}

class PreviewGroups extends ChangeNotifier implements GroupProvider {
  @override
  bool get isLoading => false;
  @override
  List<Group> get groups => [];
  @override
  Future<void> loadGroups() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class PreviewSettings extends ChangeNotifier implements SettingsProvider {
  @override
  String get currencySymbol => '₹';
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class PreviewShell extends StatefulWidget {
  const PreviewShell({super.key});
  @override
  State<PreviewShell> createState() => _PreviewShellState();
}

class _PreviewShellState extends State<PreviewShell> {
  int index = 0;
  @override
  Widget build(BuildContext context) => AppTabFrame(
    currentIndex: index,
    body: [
      const HomeScreen(animateSpendingWave: false),
      const TransactionsScreen(),
      const SizedBox(),
      const GroupsScreen(),
      const GoalsScreen(),
    ][index],
    onTab: (value) => setState(() => index = value),
    onAdd: () => showQuickExpenseEntry(context),
  );
}

// Synthetic screenshot fixture, isolated from the production application/data.
void main() => runApp(
  MultiProvider(
    providers: [
      ChangeNotifierProvider<ExpenseProvider>(
        create: (_) => ReferenceExpenses(),
      ),
      ChangeNotifierProvider<BudgetProvider>(create: (_) => ReferenceBudget()),
      ChangeNotifierProvider<GoalProvider>(create: (_) => PreviewGoals()),
      ChangeNotifierProvider<GroupProvider>(create: (_) => PreviewGroups()),
      ChangeNotifierProvider<SettingsProvider>(
        create: (_) => PreviewSettings(),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const PreviewShell(),
    ),
  ),
);
