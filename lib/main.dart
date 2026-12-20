import 'utils/motion.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_theme.dart';
import 'utils/constants.dart';

import 'providers/expense_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/budget_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/custom_category_provider.dart';
import 'providers/group_provider.dart';
// V4A providers
import 'providers/goal_provider.dart';
import 'providers/app_lock_provider.dart';
import 'screens/home_screen.dart';

import 'screens/transactions_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/goals_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/startup_splash.dart';
import 'screens/lock_screen.dart';
import 'services/supabase_service.dart';
import 'services/push_notification_service.dart';
import 'widgets/app_tab_frame.dart';
import 'widgets/expense_storage_gate.dart';
import 'services/diagnostics_service.dart';
import 'services/home_widget_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _AppBootstrap());
}

class _AppBootstrap extends StatefulWidget {
  const _AppBootstrap();

  @override
  State<_AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<_AppBootstrap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _launch = AnimationController(
    vsync: this,
    duration: StartupSplash.entranceDuration,
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _playLaunch());
  }

  Future<void> _playLaunch() async {
    if (!mounted) return;
    await Future.wait([
      WidgetsBinding.instance.waitUntilFirstFrameRasterized,
      precacheImage(StartupSplash.mark, context),
    ]);
    if (mounted) _launch.forward();
  }

  @override
  void dispose() {
    _launch.dispose();
    super.dispose();
  }

  late Future<void> _startup = _initialize();

  Future<void> _initialize() async {
    await SupabaseService.initialize();
    unawaited(PushNotificationService.start(_initializeMessaging));

    FlutterError.onError = (details) {
      if (kDebugMode) FlutterError.presentError(details);
      unawaited(DiagnosticsService.record(DiagnosticCode.uncaughtFailure));
    };
  }

  static Future<void> _initializeMessaging() async {
    await Firebase.initializeApp();
    await Future.wait([
      DiagnosticsService.initialize(),
      PushNotificationService.initialize(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        final finished = snapshot.connectionState == ConnectionState.done;
        if (finished && !snapshot.hasError) {
          return ExpenseTrackerApp(launch: _launch);
        }

        return MaterialApp(
          title: AppStrings.appName,
          debugShowCheckedModeBanner: false,
          home: finished
              ? ExpenseStorageGate(
                  error:
                      'Secure sign-in storage is unavailable. Unlock your device and retry. Existing records have been kept.',
                  onRetry: () => setState(() => _startup = _initialize()),
                )
              : StartupSplash(progress: _launch),
        );
      },
    );
  }
}

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({
    super.key,
    this.launch = const AlwaysStoppedAnimation(1),
  });
  final Animation<double> launch;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => GroupProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => ExpenseProvider()),
        ChangeNotifierProvider(create: (_) => BudgetProvider()),
        ChangeNotifierProvider(create: (_) => CustomCategoryProvider()),
        ChangeNotifierProvider(create: (_) => GoalProvider()),
        ChangeNotifierProvider(create: (_) => AppLockProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          final isDark = themeProvider.isDark;

          SystemChrome.setSystemUIOverlayStyle(
            SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
              systemNavigationBarColor: isDark
                  ? AppColors.background
                  : AppColors.lightBackground,
              systemNavigationBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
            ),
          );

          return MaterialApp(
            title: AppStrings.appName,
            debugShowCheckedModeBanner: false,
            // Use AppTheme.of() so all 6 themes are supported.
            // themeMode forced to dark so MaterialApp always uses [theme].
            theme: AppTheme.of(themeProvider.themeId),
            themeMode: ThemeMode.system,
            // Light theme still available as fallback
            darkTheme: AppTheme.of(themeProvider.themeId),
            home: AuthGate(launch: launch),
          );
        },
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.launch = const AlwaysStoppedAnimation(1)});
  final Animation<double> launch;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool? _showOnboarding;
  late final StreamSubscription<AuthState> _authSubscription;

  @override
  void initState() {
    super.initState();
    _checkOnboarding();

    _authSubscription = SupabaseService.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (data.session == null) {
        _resetAllProviders();
      }
    });
  }

  void _resetAllProviders() {
    if (!mounted) return;
    context.read<ExpenseProvider>().reset();
    context.read<BudgetProvider>().reset();
    context.read<GoalProvider>().reset();
    context.read<GroupProvider>().reset();
    context.read<CustomCategoryProvider>().reset();
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  Future<void> _checkOnboarding() async {
    final show = await OnboardingScreen.shouldShow();
    if (mounted) setState(() => _showOnboarding = show);
  }

  @override
  Widget build(BuildContext context) {
    if (kDebugMode &&
        const bool.fromEnvironment('DESIGN_PREVIEW', defaultValue: false)) {
      return const AppShell();
    }

    return StreamBuilder<AuthState>(
      stream: SupabaseService.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting ||
            _showOnboarding == null) {
          return StartupSplash(progress: widget.launch);
        }

        final session = snapshot.data?.session;
        return AnimatedBuilder(
          animation: widget.launch,
          builder: (context, _) {
            if (widget.launch.value < 1 &&
                !MediaQuery.disableAnimationsOf(context)) {
              return StartupSplash(progress: widget.launch);
            }
            if (session == null) return const Reveal(child: LoginScreen());

            if (_showOnboarding == true) {
              return OnboardingScreen(
                onComplete: () => setState(() => _showOnboarding = false),
              );
            }

            return const LockScreen(child: Reveal(child: AppShell()));
          },
        );
      },
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String? _widgetSignature;

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    final budget = context.watch<BudgetProvider>().totalMonthlyBudget;
    final user = SupabaseService.client.auth.currentUser?.id;
    final now = DateTime.now();
    final today = expenses.expenses
        .where(
          (e) =>
              e.date.year == now.year &&
              e.date.month == now.month &&
              e.date.day == now.day,
        )
        .fold(0.0, (sum, e) => sum + e.amount);
    final signature = '$user|$today|${expenses.monthlyTotal}|$budget';
    if (expenses.storageReady && _widgetSignature != signature) {
      _widgetSignature = signature;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          HomeWidgetService.updateWidgets(
            todaySpend: today,
            monthlySpend: expenses.monthlyTotal,
            monthlyBudget: budget,
            topCategory: '—',
            expectedUserId: user,
          ),
        );
      });
    }
    if (!expenses.storageReady &&
        !(kDebugMode && const bool.fromEnvironment('DESIGN_PREVIEW'))) {
      return ExpenseStorageGate(
        error: expenses.storageError,
        onRetry: expenses.loadData,
      );
    }
    return const _TabNavigation();
  }
}

// Tab selection must not recompute transaction totals for Android widgets.
class _TabNavigation extends StatefulWidget {
  const _TabNavigation();

  @override
  State<_TabNavigation> createState() => _TabNavigationState();
}

class _TabNavigationState extends State<_TabNavigation> {
  int _currentIndex = 0;
  // Home | Activity | [Add — action] | Stats | Goals
  late final List<Widget> _screens = [
    HomeScreen(
      onStats: () => _selectTab(3),
      onShowActivity: () => _selectTab(1),
    ),
    TransactionsScreen(onStats: () => _selectTab(3)),
    kDebugMode ? const _DebugBlankTab() : const SizedBox.shrink(),
    const StatsScreen(),
    const GoalsScreen(),
  ];

  void _selectTab(int index) {
    if (index == 2 || index == _currentIndex) return;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return AppTabFrame(
      body: MotionTabs(index: _currentIndex, children: _screens),
      currentIndex: _currentIndex,
      onTab: _selectTab,
      onAdd: () => showQuickExpenseEntry(context),
    );
  }
}

class _DebugBlankTab extends StatelessWidget {
  const _DebugBlankTab();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.red,
      body: Center(
        child: Text(
          "⚠ TAB INDEX 2 RENDERED — THIS IS A BUG",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
