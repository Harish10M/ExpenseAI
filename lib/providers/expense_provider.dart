import '../services/money_plan.dart';
import '../services/secure_session_storage.dart';
import '../services/push_notification_service.dart';
// ── filename: lib/providers/expense_provider.dart ──
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../services/expense_service.dart';
import '../services/monthly_stats.dart';
import '../services/expense_local_store.dart';
import '../data/expense_repository.dart';
import '../services/diagnostics_service.dart';
import '../services/notification_bridge_service.dart';
import '../services/notification_parser_service.dart';
import '../services/supabase_service.dart';
import '../services/transaction_sms_service.dart';

/// A single month's spending total used for the trend chart.
class MonthlySpend {
  final int year;
  final int month;
  final double total;
  const MonthlySpend(this.year, this.month, this.total);

  DateTime get dateTime => DateTime(year, month);
}

/// Shared state for expenses — all screens listen to this
class ExpenseProvider extends ChangeNotifier with WidgetsBindingObserver {
  MoneyPlan? _plan;
  MoneyPlan? get plan => _plan;
  bool _savingPlan = false;
  Future<void> changePlan(void Function(MoneyPlan) change) async {
    final id = _activeUserId;
    final epoch = _epoch;
    if (_savingPlan || id == null || _plan == null || !_current(epoch, id))
      throw StateError('Plan unavailable');
    final next = MoneyPlan.fromJson(_plan!.toJson());
    change(next);
    _savingPlan = true;
    try {
      await next.save(id);
      if (!_current(epoch, id)) return;
      _plan = next;
      notifyListeners();
      await PushNotificationService.refreshBills(next, _expenses);
    } finally {
      _savingPlan = false;
    }
  }

  Timer? _retryTimer;
  int? _since;
  bool get smsFallback => _since != null;
  bool listenerConnected = false;
  bool checking = false;
  String? trackingIssue;
  String lastCapture = 'No alerts processed this session';
  List<PaymentCapture> heldPayments = const [];
  DateTime? lastCheck;
  String _smsKey(String id) => 'sms_fallback_since_$id';

  Future<void> setFallback(bool enable) async {
    final user = _activeUserId;
    final epoch = _epoch;
    if (user == null || !_storageReady || checking) return;
    checking = true;
    notifyListeners();
    try {
      if (enable && !await TransactionSmsInbox.request()) {
        if (_current(epoch, user))
          trackingIssue = 'SMS permission was not granted.';
        return;
      }
      if (!_current(epoch, user)) return;
      final next = enable ? DateTime.now().millisecondsSinceEpoch : null;
      await SecureSessionStorage.storage.write(
        key: _smsKey(user),
        value: next?.toString(),
      );
      if (!_current(epoch, user)) return;
      _since = next;
      trackingIssue = null;
    } catch (_) {
      if (_current(epoch, user))
        trackingIssue = 'Could not update SMS access. Try again.';
    } finally {
      if (_current(epoch, user)) {
        checking = false;
        notifyListeners();
      }
    }
  }

  Map<String, String> captureInfo = const {};

  Future<void> setReviewRule(String key, bool enabled) async {
    final repo = _readyRepository();
    final epoch = _epoch;
    await repo.setReviewRule(key, enabled);
    if (_current(epoch, repo.userId)) await _readHeld(repo, epoch);
  }

  Future<void> _readHeld(ExpenseRepository repo, int epoch) async {
    final rows = await repo.reviewPayments();
    final info = await repo.captureInfo();
    if (_current(epoch, repo.userId)) {
      captureInfo = info;
      heldPayments = rows;
      notifyListeners();
    }
  }

  Future<void> decidePayment(PaymentCapture capture, bool add) async {
    if (!heldPayments.any(
      (c) => c.eventId == capture.eventId && c.expense.id == capture.expense.id,
    ))
      return;
    final repo = _readyRepository();
    final epoch = _epoch;
    if (add) {
      final result = await repo.capturePayments([capture], resolving: true);
      if (!_current(epoch, repo.userId)) return;
      _publish(result.state);
      unawaited(syncPendingChanges());
    } else {
      await repo.dismissPayment(capture);
    }
    await _readHeld(repo, epoch);
  }

  Future<void> checkTracking() async {
    final repo = _repository;
    if (checking || repo == null || !_storageReady || _disposed) return;
    final epoch = _epoch;
    final user = repo.userId;
    checking = true;
    try {
      await _readHeld(repo, epoch);
      if (!_current(epoch, user)) return;
      final permission = await _notificationBridge.isPermissionGranted();
      if (!_current(epoch, user)) return;
      _hasNotificationPermission = permission;
      if (permission && _nativeReady) _notificationBridge.startListening();
      await _notificationBridge.retry();
      if (!_current(epoch, user)) return;
      final connected =
          permission && _nativeReady && await _notificationBridge.connected();
      if (!_current(epoch, user)) return;
      listenerConnected = connected;
      final stored = await SecureSessionStorage.storage.read(
        key: _smsKey(user),
      );
      if (!_current(epoch, user)) return;
      final since = _since = int.tryParse(stored ?? '');
      trackingIssue = _notificationBridge.retryNeeded
          ? 'An alert could not be saved. Another attempt is scheduled.'
          : null;
      if (since != null) {
        final start = DateTime.now().millisecondsSinceEpoch;
        final scan = await TransactionSmsInbox.scan(since: since);
        if (!_current(epoch, user)) return;
        if (scan == null) {
          trackingIssue =
              'SMS access is off. Re-enable fallback to grant access.';
          return;
        }
        final messages = scan.messages.reversed.toList();
        if (messages.isNotEmpty) {
          final result = await repo.capturePayments(
            [
              for (final m in messages)
                (
                  expense: _capturedExpense(m.payment, m.date, fromSms: true),
                  eventId: m.eventId,
                  referenceKey: m.referenceKey,
                  allowPossibleDuplicate: false,
                ),
            ],
            automatic: true,
            uncertain: {
              for (final m in messages)
                if (!m.isBankDebit) m.eventId,
            },
          );
          if (!_current(epoch, user)) return;
          if (result.addedIds.isNotEmpty) {
            _publish(result.state);
            unawaited(syncPendingChanges());
          }
          await _readHeld(repo, epoch);
          if (!_current(epoch, user)) return;
          lastCapture =
              '${result.addedIds.length} new SMS payments · others matched or held for review';
        }
        if (scan.limitReached ||
            start - since > const Duration(days: 30).inMilliseconds) {
          trackingIssue = 'Scan limit reached. Review older messages manually.';
        }
        // Overlap consecutive scans so a delayed inbox write is not lost.
        final next = start - const Duration(minutes: 5).inMilliseconds;
        if (next > since) {
          await SecureSessionStorage.storage.write(
            key: _smsKey(user),
            value: next.toString(),
          );
          if (!_current(epoch, user)) return;
          _since = next;
        }
      }
      lastCheck = DateTime.now();
    } catch (_) {
      if (_current(epoch, user))
        trackingIssue = 'Check incomplete. Saved alerts will retry.';
    } finally {
      if (_current(epoch, user)) {
        checking = false;
        notifyListeners();
      }
    }
  }

  int _attentionCount = 0;
  int get attentionCount => _attentionCount;
  Future<List<({String label, String status, DateTime queuedAt})>>
  syncHealth() async {
    final rows = await _readyRepository().syncHealth();
    return rows.map((row) {
      final operation = ExpenseSyncOperation.fromJson(
        Map<String, dynamic>.from(jsonDecode(row.payload) as Map),
      );
      return (
        label: operation.expense?.title ?? 'Deleted expense',
        status: row.status,
        queuedAt: operation.queuedAt,
      );
    }).toList();
  }

  Future<void> retrySync() async {
    await _repository?.retryPending();
    await syncPendingChanges();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPendingChanges());
      unawaited(checkTracking());
    }
  }

  final ExpenseService _service = ExpenseService();
  ExpenseRepository? _repository;
  Future<void> _opening = Future.value();
  int _epoch = 0;
  bool _disposed = false;
  bool _storageReady = false;
  String? _storageError;
  StreamSubscription<AuthState>? _authSubscription;
  bool get storageReady => _storageReady;
  String? get storageError => _storageError;
  final Uuid _uuid = const Uuid();
  late final NotificationBridgeService _notificationBridge;

  List<Expense> _expenses = [];
  Map<ExpenseCategory, double> _categoryBreakdown = {};
  Map<String, double> _customCategoryBreakdown = {};
  double _monthlyTotal = 0;
  double _monthlyIncome = 0;
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _loadError;
  String? _syncError;
  List<ExpenseSyncOperation> _pendingOperations = [];
  String? _activeUserId;

  bool _hasNotificationPermission = false;
  bool _nativeReady = false;
  String? _captureError;
  String? get captureError => _captureError;
  ParsedTransaction? _lastAutoTransaction;

  List<Expense> get expenses => _expenses;
  Map<ExpenseCategory, double> get categoryBreakdown => _categoryBreakdown;
  Map<String, double> get customCategoryBreakdown => _customCategoryBreakdown;
  double get monthlyTotal => _monthlyTotal;
  double get monthlyIncome => _monthlyIncome;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  String? get loadError => _loadError;
  String? get syncError => _syncError;
  int get pendingSyncCount => _pendingOperations.length;
  bool get hasLocalData => _expenses.isNotEmpty;
  List<Expense> get expensesNeedingReview => _expenses
      .where(
        (expense) => expense.reviewStatus == ExpenseReviewStatus.needsReview,
      )
      .toList();
  bool get hasNotificationPermission => _hasNotificationPermission;
  ParsedTransaction? get lastAutoTransaction => _lastAutoTransaction;

  // ── Analytics Getters ─────────────────────────────────────────────────────

  /// Monthly totals for the last [months] calendar months (oldest first).
  List<MonthlySpend> monthlyTrend({int months = 6}) {
    final now = DateTime.now();
    final result = <MonthlySpend>[];
    for (int i = months - 1; i >= 0; i--) {
      int m = now.month - i;
      int y = now.year;
      while (m <= 0) {
        m += 12;
        y -= 1;
      }
      final total = _expenses
          .where((e) => e.date.month == m && e.date.year == y)
          .fold(0.0, (s, e) => s + e.amount);
      result.add(MonthlySpend(y, m, total));
    }
    return result;
  }

  /// Average daily spending this month (total / days passed).
  double get dailyAverage {
    final daysPassed = DateTime.now().day;
    return daysPassed > 0 ? _monthlyTotal / daysPassed : 0.0;
  }

  /// Remaining days in the current month.
  int get remainingDaysInMonth {
    final now = DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    return lastDay - now.day;
  }

  /// How much is safe to spend per day given a total remaining budget.
  /// Returns null if no budget provided or nothing remaining.
  double? safeToSpendToday(double remainingBudget) {
    final days = remainingDaysInMonth + 1; // include today
    if (days <= 0 || remainingBudget <= 0) return 0;
    return remainingBudget / days;
  }

  ExpenseProvider() {
    WidgetsBinding.instance.addObserver(this);
    _retryTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      unawaited(syncPendingChanges());
      if (timer.tick % 4 == 0 &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
        unawaited(checkTracking());
    });
    _initNotificationListener();
    if (SupabaseService.client.auth.currentUser != null) loadData();
    _authSubscription = SupabaseService.client.auth.onAuthStateChange.listen((
      event,
    ) {
      if (event.event == AuthChangeEvent.signedIn ||
          event.event == AuthChangeEvent.initialSession) {
        loadData();
      } else if (event.event == AuthChangeEvent.signedOut) {
        reset();
      }
    });
  }

  void reset() {
    _epoch++;
    _since = null;
    heldPayments = const [];
    captureInfo = const {};
    checking = false;
    listenerConnected = false;
    lastCheck = null;
    trackingIssue = null;
    lastCapture = 'No alerts processed this session';
    if (_plan != null) unawaited(PushNotificationService.clearBills());
    _plan = null;
    _nativeReady = false;
    _captureError = null;
    _storageReady = false;
    _storageError = null;
    final previous = _repository;
    _repository = null;
    if (previous != null) _opening = _opening.then((_) => previous.close());
    _notificationBridge.stopListening();
    unawaited(_notificationBridge.setAccount(null).catchError((Object _) {}));
    _expenses = [];
    _categoryBreakdown = {};
    _customCategoryBreakdown = {};
    _monthlyTotal = 0.0;
    _monthlyIncome = 0.0;
    _isLoading = true;
    _isSyncing = false;
    _loadError = null;
    _syncError = null;
    _pendingOperations = [];
    _activeUserId = null;
    _hasNotificationPermission = false;
    _lastAutoTransaction = null;
    notifyListeners();
  }

  // ── Notification Listener ─────────────────────────────────────────────────

  Future<void> _initNotificationListener() async {
    _notificationBridge = NotificationBridgeService(
      onTransaction: _onAutoTransaction,
    );
    _hasNotificationPermission = await _notificationBridge
        .isPermissionGranted();
    if (_disposed) return;
    notifyListeners();
    if (_hasNotificationPermission && _storageReady && _nativeReady)
      _notificationBridge.startListening();
  }

  Future<void> _onAutoTransaction(
    ParsedTransaction? parsed,
    String eventId,
    DateTime occurredAt,
  ) async {
    final repository = _readyRepository();
    final epoch = _epoch;
    if (parsed == null ||
        parsed.isIncome ||
        !parsed.amount.isFinite ||
        parsed.amount >= 1000000000) {
      await repository.capture(null, eventId);
      if (_current(epoch, repository.userId)) {
        lastCapture = parsed?.isIncome == true
            ? 'Skipped incoming payment'
            : 'Skipped unsupported or unconfirmed alert';
        notifyListeners();
      }
      return;
    }

    final expense = _capturedExpense(parsed, occurredAt);
    final result = await repository.capturePayments(
      [
        (
          expense: expense,
          eventId: eventId,
          referenceKey: TransactionMessage.referenceFor(parsed.rawText),
          allowPossibleDuplicate: false,
        ),
      ],
      automatic: true,
      origins: {eventId: parsed.origin},
      uncertain: !parsed.confident ? {eventId} : const {},
    );
    if (!_current(epoch, repository.userId)) return;
    if (result.addedIds.isEmpty) {
      await _readHeld(repository, epoch);
      if (!_current(epoch, repository.userId)) return;
      final ref = TransactionMessage.referenceFor(parsed.rawText);
      lastCapture =
          heldPayments.any(
            (c) =>
                c.eventId == eventId || (ref != null && ref == c.referenceKey),
          )
          ? 'Held for review · check source, payee or duplicate'
          : 'Skipped a previously handled payment';
      notifyListeners();
      return;
    }
    if (parsed.origin.isNotEmpty)
      captureInfo = {...captureInfo, 'origin:${expense.id}': parsed.origin};
    lastCapture =
        'Payment saved from ${ParsedTransaction.apps[parsed.origin] ?? parsed.origin}';
    _lastAutoTransaction = ParsedTransaction(
      amount: parsed.amount,
      merchant: parsed.merchant,
      rawText: '',
      suggestedCategory: parsed.suggestedCategory,
    );
    _publish(result.state);
    unawaited(syncPendingChanges());
  }

  Expense _capturedExpense(
    ParsedTransaction payment,
    DateTime date, {
    String? id,
    bool fromSms = false,
  }) {
    final category =
        _plan?.categoryFor(payment.merchant, payment.suggestedCategory) ??
        payment.suggestedCategory;
    return Expense(
      id: id ?? const Uuid().v4(),
      title: payment.merchant,
      amount: payment.amount,
      category: category,
      date: date.toLocal(),
      merchant: payment.merchant,
      notes: fromSms
          ? 'Imported from transaction SMS'
          : 'Auto-detected from notification',
      source: fromSms ? ExpenseSource.sms : ExpenseSource.notification,
      reviewStatus: category == ExpenseCategory.other
          ? ExpenseReviewStatus.needsReview
          : ExpenseReviewStatus.confirmed,
    );
  }

  int get transactionImportSession => _epoch;

  bool isPossibleSmsDuplicate(TransactionMessage message) {
    final candidate = _capturedExpense(message.payment, message.date, id: '');
    return heldPayments.any(
          (c) =>
              c.eventId == message.eventId ||
              (message.referenceKey != null &&
                  message.referenceKey == c.referenceKey),
        ) ||
        _expenses.any(
          (expense) => TransactionMessage.matchesNearby(expense, candidate),
        );
  }

  Future<int> importTransactionSms(
    List<({TransactionMessage message, bool includePossibleDuplicate})>
    entries, {
    required int session,
  }) async {
    if (session != _epoch) throw StateError('The account changed.');
    final repository = _readyRepository();
    final epoch = _epoch;
    final result = await repository.capturePayments([
      for (final entry in entries)
        (
          expense: _capturedExpense(
            entry.message.payment,
            entry.message.date,
            fromSms: true,
          ),
          eventId: entry.message.eventId,
          referenceKey: entry.message.referenceKey,
          allowPossibleDuplicate: entry.includePossibleDuplicate,
        ),
    ]);
    if (!_current(epoch, repository.userId)) return 0;
    if (result.addedIds.isNotEmpty) {
      _publish(result.state);
      unawaited(syncPendingChanges());
    }
    unawaited(checkTracking());
    return result.addedIds.length;
  }

  Future<void> requestNotificationPermission() async =>
      _notificationBridge.requestPermission();

  Future<void> recheckNotificationPermission() async {
    final granted = await _notificationBridge.isPermissionGranted();
    if (granted && _storageReady && _nativeReady) {
      _notificationBridge.startListening();
    }
    _hasNotificationPermission = granted;
    notifyListeners();
  }

  void clearLastAutoTransaction() {
    _lastAutoTransaction = null;
    notifyListeners();
  }

  // ── Derived Data ──────────────────────────────────────────────────────────

  void _recomputeDerivedData() {
    final now = DateTime.now();
    final monthly = _expenses.where(
      (e) => e.date.month == now.month && e.date.year == now.year,
    );

    final totals = MonthlyStats.fromExpenses(_expenses, now);
    _monthlyTotal = totals.spent;
    _monthlyIncome = totals.income;

    final breakdown = <ExpenseCategory, double>{};
    final customBreakdown = <String, double>{};
    for (final e in monthly) {
      if (e.customCategoryId != null) {
        customBreakdown[e.customCategoryId!] =
            (customBreakdown[e.customCategoryId!] ?? 0) + e.amount;
      } else {
        breakdown[e.category] = (breakdown[e.category] ?? 0) + e.amount;
      }
    }
    _categoryBreakdown = breakdown;
    _customCategoryBreakdown = customBreakdown;
  }

  // ── CRUD ──────────────────────────────────────────────────────────────────

  bool _current(int epoch, String userId) =>
      !_disposed &&
      epoch == _epoch &&
      _activeUserId == userId &&
      SupabaseService.client.auth.currentUser?.id == userId;

  void _publish(ExpenseLocalState state) {
    _expenses = state.expenses;
    if (_plan case final plan?) {
      if (plan.bills.any((b) => b.remind))
        unawaited(PushNotificationService.refreshBills(plan, _expenses));
    }
    _pendingOperations = state.pendingOperations;
    _recomputeDerivedData();
    notifyListeners();
  }

  Future<void> loadData() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null || _disposed) return;
    if (_activeUserId != userId) reset();
    final epoch = _epoch;
    _activeUserId = userId;
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    final opening = _opening.then((_) async {
      if (!_current(epoch, userId)) return;
      if (_repository != null) return;
      final repository = await ExpenseRepository.open(userId);
      if (!_current(epoch, userId)) {
        await repository.close();
        return;
      }
      _repository = repository;
    });
    _opening = opening.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    try {
      await opening;
      if (!_current(epoch, userId)) return;
      final repository = _repository!;
      if (_plan == null) {
        try {
          final loaded = await MoneyPlan.read(userId);
          if (!_current(epoch, userId)) return;
          _plan ??= loaded;
        } catch (_) {
          /* Keep the ledger usable if settings are unavailable. */
        }
      }
      final local = await repository.read();
      if (!_current(epoch, userId)) return;
      try {
        await _notificationBridge.setAccount(userId);
        _nativeReady = true;
        _captureError = null;
      } catch (_) {
        _nativeReady = false;
        _captureError =
            'Automatic capture is unavailable. You can keep adding expenses manually.';
      }
      if (!_current(epoch, userId)) return;
      _storageReady = true;
      _storageError = null;
      _isLoading = false;
      _publish(local);
      _hasNotificationPermission = await _notificationBridge
          .isPermissionGranted();
      if (!_current(epoch, userId)) return;
      if (_hasNotificationPermission && _nativeReady)
        _notificationBridge.startListening();
      if (_nativeReady &&
          await _notificationBridge.captureNeedsAttention() &&
          _current(epoch, userId)) {
        _captureError =
            'Capture needs review: some older or overflowed notifications may be missing.';
      }
      await syncPendingChanges();
      if (!_current(epoch, userId)) return;
      unawaited(checkTracking());
      final generation = repository.generation;
      try {
        final since = await repository.syncSince();
        if (!_current(epoch, userId)) return;
        final remote = await _service.getChanges(userId, since);
        if (!_current(epoch, userId)) return;
        final merged = await repository.mergeChanges(
          remote,
          generation,
          reconcile: since == null,
        );
        if (merged != null && _current(epoch, userId)) _publish(merged);
      } catch (_) {
        if (_current(epoch, userId)) {
          _loadError = 'Could not refresh transactions. Showing saved data.';
        }
      }
    } catch (error, stack) {
      if (kDebugMode || const bool.fromEnvironment('STORAGE_DIAGNOSTICS')) {
        // Do not print exception messages: SQLite errors can contain payloads.
        debugPrint('Expense storage open failed: ${error.runtimeType}');
        debugPrintStack(stackTrace: stack, maxFrames: 12);
      }
      if (_current(epoch, userId)) {
        _storageReady = false;
        _storageError =
            'Your saved records could not be opened safely. Retry after unlocking your device. Your existing files have been kept.';
        _notificationBridge.stopListening();
        final failed = _repository;
        _repository = null;
        if (failed != null) await failed.close();
      }
    } finally {
      if (_current(epoch, userId)) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  ExpenseRepository _readyRepository() {
    if (!_storageReady ||
        _repository == null ||
        SupabaseService.client.auth.currentUser?.id != _activeUserId) {
      throw StateError('Expense storage is not ready. Please retry from Home.');
    }
    return _repository!;
  }

  Future<void> _commit(
    Future<ExpenseLocalState> Function(ExpenseRepository) action,
  ) async {
    final repository = _readyRepository();
    final epoch = _epoch;
    final state = await action(repository);
    if (!_current(epoch, repository.userId)) {
      throw StateError(
        'Account changed. The change was saved to the original account.',
      );
    }
    _publish(state);
    unawaited(syncPendingChanges());
  }

  Future<Expense> addExpense({
    required String title,
    required double amount,
    required ExpenseCategory category,
    required DateTime date,
    String? notes,
    String? customCategoryId,
    String? merchant,
    ExpenseSource source = ExpenseSource.manual,
    ExpenseReviewStatus reviewStatus = ExpenseReviewStatus.confirmed,
  }) async {
    final saved = Expense(
      id: _uuid.v4(),
      title: title,
      amount: amount,
      category: category,
      date: date,
      notes: notes,
      customCategoryId: customCategoryId,
      merchant: merchant,
      source: source,
      reviewStatus: reviewStatus,
    );
    await _commit((repository) => repository.save(saved));
    return saved;
  }

  Future<void> updateExpense(Expense updated) =>
      _commit((repository) => repository.save(updated));

  Future<void> deleteExpense(String id) =>
      _commit((repository) => repository.delete(id));

  Future<void> syncPendingChanges() async {
    if (_isSyncing || !_storageReady || _repository == null) return;
    final repository = _repository!;
    final epoch = _epoch;
    final userId = repository.userId;
    if (!_current(epoch, userId)) return;
    _isSyncing = true;
    var acknowledged = false;
    _syncError = null;
    notifyListeners();
    try {
      while (_current(epoch, userId)) {
        final row = await repository.nextReady(DateTime.now().toUtc());
        if (!_current(epoch, userId) || row == null) break;
        final operation = ExpenseSyncOperation.fromJson(
          Map<String, dynamic>.from(jsonDecode(row.payload) as Map),
        );
        try {
          final expected = await repository.prepare(row);
          if (!_current(epoch, userId)) return;
          final revision = await _service.applyOperation(
            operation,
            expected,
            userId,
          );
          if (!_current(epoch, userId)) return;
          await repository.acknowledgeQueued(operation, revision);
          acknowledged = true;
        } catch (error) {
          if (!_current(epoch, userId)) return;
          await repository.recordFailure(row, error, DateTime.now().toUtc());
          unawaited(DiagnosticsService.record(DiagnosticCode.syncFailure));
        }
      }
    } catch (_) {
      if (_current(epoch, userId)) {
        _syncError = 'Some changes are saved on this device and will retry.';
      }
    } finally {
      if (_current(epoch, userId)) {
        try {
          if (acknowledged) {
            final saved = await repository.read();
            if (!_current(epoch, userId)) return;
            _publish(saved);
          }
          final count = await repository.attentionCount();
          if (_current(epoch, userId)) _attentionCount = count;
        } catch (_) {
          if (_current(epoch, userId))
            _syncError =
                'Could not read sync status. Your stored changes have been kept.';
        }
        if (!_current(epoch, userId)) return;
        _isSyncing = false;
        if (_pendingOperations.isNotEmpty)
          _syncError = _attentionCount > 0
              ? 'Some changes need attention. Check your connection or sign in again; revision conflicts require review.'
              : 'Changes are saved locally and waiting to sync.';
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _disposed = true;
    _epoch++;
    _authSubscription?.cancel();
    _notificationBridge.stopListening();
    final repository = _repository;
    _repository = null;
    if (repository != null) unawaited(repository.close());
    super.dispose();
  }
}
