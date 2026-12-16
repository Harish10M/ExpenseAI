import 'dart:async';
import '../services/budget_cache.dart';
// ── filename: lib/providers/budget_provider.dart ──
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/budget.dart';
import '../services/budget_service.dart';
import '../services/supabase_service.dart';

class BudgetProvider extends ChangeNotifier {
  static const overallCategory = '__overall__';

  final BudgetService _service = BudgetService();

  List<Budget> _budgets = [];
  bool _isLoading = false;
  String? _loadError;
  int _loadEpoch = 0;
  String? _scope;
  bool _hasSnapshot = false;
  String _scopeFor(String user, DateTime now) =>
      '$user/${now.year}/${now.month}';
  late final StreamSubscription<AuthState> _auth;
  @override
  void dispose() {
    _loadEpoch++;
    _auth.cancel();
    super.dispose();
  }

  List<Budget> get budgets => _budgets;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;

  BudgetProvider() {
    // Load if already signed in
    if (SupabaseService.client.auth.currentUser != null) loadBudgets();

    // React to sign-in / sign-out
    _auth = SupabaseService.client.auth.onAuthStateChange.listen((event) {
      if (event.event == AuthChangeEvent.signedIn ||
          event.event == AuthChangeEvent.initialSession) {
        loadBudgets();
      } else if (event.event == AuthChangeEvent.signedOut) {
        reset();
      }
    });
  }

  void reset() {
    _loadEpoch++;
    _loadError = null;
    _scope = null;
    _hasSnapshot = false;
    _budgets = [];
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadBudgets() async {
    final user = SupabaseService.client.auth.currentUser?.id;
    if (user == null) {
      reset();
      return;
    }
    final epoch = ++_loadEpoch;
    final now = DateTime.now();
    final scope = _scopeFor(user, now);
    if (_scope != scope) {
      _budgets = [];
      _hasSnapshot = false;
      _scope = scope;
    }
    _loadError = null;
    _isLoading = !_hasSnapshot;
    notifyListeners();
    if (!_hasSnapshot) {
      final cached = await BudgetCache.read(user, now);
      if (epoch != _loadEpoch) return;
      if (cached != null) {
        _budgets = cached;
        _hasSnapshot = true;
        _isLoading = false;
        notifyListeners();
      }
    }
    if (epoch != _loadEpoch ||
        SupabaseService.client.auth.currentUser?.id != user)
      return;
    try {
      final loaded = await _service.getBudgets(
        month: now.month,
        year: now.year,
      );
      if (epoch != _loadEpoch ||
          SupabaseService.client.auth.currentUser?.id != user)
        return;
      _budgets = loaded;
      _hasSnapshot = true;
      unawaited(BudgetCache.save(user, now, loaded));
    } catch (_) {
      if (epoch == _loadEpoch)
        _loadError = _hasSnapshot
            ? 'Offline · Showing saved budget.'
            : 'Could not load your monthly limit.';
    } finally {
      if (epoch == _loadEpoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void _afterEdit(String user, DateTime now) {
    ++_loadEpoch;
    _isLoading = false;
    _hasSnapshot = true;
    _loadError = null;
    unawaited(BudgetCache.save(user, now, _budgets));
    notifyListeners();
  }

  Budget? getBudgetFor(String category) {
    for (final b in _budgets) {
      if (b.category == category) return b;
    }
    return null;
  }

  double getBudgetAmount(String category) =>
      getBudgetFor(category)?.amount ?? 0;

  /// Uses an explicit monthly limit when present, otherwise falls back to the
  /// sum of category limits for users created before the overall limit existed.
  double get totalMonthlyBudget {
    final overall = getBudgetAmount(overallCategory);
    if (overall > 0) return overall;
    return _budgets
        .where(
          (budget) =>
              budget.category != overallCategory && budget.category != 'income',
        )
        .fold<double>(0, (sum, budget) => sum + budget.amount);
  }

  Future<bool> setOverallBudget(double amount) =>
      setBudget(category: overallCategory, amount: amount);

  Future<bool> setBudget({
    required String category,
    required double amount,
  }) async {
    final now = DateTime.now();
    final budget = await _service.setBudget(
      category: category,
      amount: amount,
      month: now.month,
      year: now.year,
    );
    if (budget == null ||
        budget.userId != SupabaseService.client.auth.currentUser?.id ||
        _scope != _scopeFor(budget.userId, now))
      return false;

    final idx = _budgets.indexWhere((b) => b.category == category);
    if (idx >= 0) {
      _budgets = List.from(_budgets)..[idx] = budget;
    } else {
      _budgets = [..._budgets, budget];
    }
    _afterEdit(budget.userId, now);
    return true;
  }

  Future<void> removeBudget(String category) async {
    final budget = getBudgetFor(category);
    if (budget == null) return;
    await _service.deleteBudget(budget.id);
    final now = DateTime.now();
    if (_scope != _scopeFor(budget.userId, now) ||
        budget.userId != SupabaseService.client.auth.currentUser?.id)
      return;
    _budgets = _budgets.where((b) => b.category != category).toList();
    _afterEdit(budget.userId, now);
  }
}
