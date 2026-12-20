import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/expense.dart';
import '../services/expense_local_store.dart';
import 'local/app_database.dart';
import 'local/legacy_expense_migrator.dart';
import '../domain/sync/retry_policy.dart';
import '../services/secure_legacy_preferences.dart';
import '../services/transaction_sms_service.dart';

typedef PaymentCapture = ({
  Expense expense,
  String eventId,
  String? referenceKey,
  bool allowPossibleDuplicate,
});

/// Owns one account handle. All mutations and snapshots are serialized.
class ExpenseRepository {
  ExpenseRepository(this.userId, this.database);
  final String userId;
  final AppDatabase database;
  Future<void> _tail = Future.value();
  bool _closed = false;
  bool _closing = false;
  Future<void>? _closeFuture;
  int generation = 0;

  static Future<ExpenseRepository> open(String userId) async {
    final db = await AppDatabase.openForAccount(userId);
    try {
      await SecureLegacyPreferences.migrate();
      final prefs = await SharedPreferences.getInstance();
      final key = 'expense_local_state_v1:$userId';
      await LegacyExpenseMigrator(db).migrate(
        readLegacy: () async => prefs.getString(key),
        deleteLegacy: () async {
          if (prefs.containsKey(key) && !await prefs.remove(key)) {
            throw StateError('Legacy cleanup failed');
          }
        },
      );
      return ExpenseRepository(userId, db);
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<T> _serial<T>(Future<T> Function() work) {
    if (_closing || _closed)
      return Future.error(StateError('Account storage is closed'));
    final result = _tail.then((_) {
      if (_closed) throw StateError('Account storage is closed');
      return work();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<ExpenseLocalState> _snapshot() async {
    final rows = await (database.select(
      database.localTransactions,
    )..where((r) => r.deletedAt.isNull())).get();
    final queue = await (database.select(
      database.localOutbox,
    )..orderBy([(r) => OrderingTerm.asc(r.sequence)])).get();
    final expenses =
        rows
            .map(
              (r) => Expense.fromJson({
                ...Map<String, dynamic>.from(jsonDecode(r.payload) as Map),
                'revision': r.serverRevision,
              }),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return ExpenseLocalState(
      expenses: expenses,
      pendingOperations: queue
          .map(
            (r) => ExpenseSyncOperation.fromJson(
              Map<String, dynamic>.from(jsonDecode(r.payload) as Map),
            ),
          )
          .toList(),
    );
  }

  Future<ExpenseLocalState> read() => _serial(_snapshot);

  LocalTransactionsCompanion _row(Expense expense, int revision) =>
      LocalTransactionsCompanion.insert(
        id: expense.id,
        amountPaise: expenseAmountPaise(expense.grossAmount),
        payload: jsonEncode(expense.toJson()),
        serverRevision: Value(revision),
        deletedAt: const Value(null),
      );

  Future<void> _put(Expense expense) async {
    final prior = await (database.select(
      database.localTransactions,
    )..where((r) => r.id.equals(expense.id))).getSingleOrNull();
    await database
        .into(database.localTransactions)
        .insertOnConflictUpdate(
          _row(expense, prior?.serverRevision ?? expense.revision),
        );
  }

  Future<ExpenseLocalState> save(Expense expense) =>
      _mutate(expense.id, expense);
  Future<ExpenseLocalState> delete(String id) => _mutate(id, null);

  Future<ExpenseLocalState> capture(Expense? expense, String eventId) =>
      expense == null
      ? _serial(() async {
          await database
              .into(database.captureReceipts)
              .insert(
                CaptureReceiptsCompanion.insert(
                  eventId: eventId,
                  outcome: 'ignored',
                ),
                mode: InsertMode.insertOrIgnore,
              );
          return _snapshot();
        })
      : _mutate(expense.id, expense, eventId: eventId);

  Future<ExpenseLocalState> _mutate(
    String id,
    Expense? expense, {
    String? eventId,
  }) => _serial(() async {
    await database.transaction(() async {
      if (eventId != null) {
        final prior = await (database.select(
          database.captureReceipts,
        )..where((r) => r.eventId.equals(eventId))).getSingleOrNull();
        if (prior != null) return;
      }
      await _writeMutation(id, expense);
      if (eventId != null)
        await database
            .into(database.captureReceipts)
            .insert(
              CaptureReceiptsCompanion.insert(
                eventId: eventId,
                outcome: 'saved',
              ),
            );
    });
    generation++;
    return _snapshot();
  });

  /// Checks the same ledger snapshot for live capture and SMS import, so a
  /// notification arriving during an import cannot insert the same payment.
  Future<({ExpenseLocalState state, Set<String> addedIds})> capturePayments(
    List<PaymentCapture> captures, {
    bool automatic = false,
    Set<String> uncertain = const {},
    bool resolving = false,
    Map<String, String> origins = const {},
  }) => _serial(() async {
    final addedIds = <String>{};
    await database.transaction(() async {
      final existing = (await _snapshot()).expenses;
      for (final capture in captures) {
        final expense = capture.expense;
        final reference = capture.referenceKey;
        final origin =
            origins[capture.eventId] ??
            (expense.source == ExpenseSource.sms ? 'sms' : '');
        final rule = ruleKey(origin, expense);
        final learned =
            automatic && rule != null && await _captureReceipt(rule) != null;
        final key = reviewKey(capture);
        final held = await _captureReceipt(key);
        if (resolving && held == null) continue;
        if (held != null && capture.allowPossibleDuplicate) {
          await (database.delete(
            database.captureReceipts,
          )..where((r) => r.eventId.equals(key))).go();
        }
        if (await _captureReceipt(capture.eventId) != null ||
            (reference != null &&
                await _captureReceipt('payment:$reference') != null)) {
          continue;
        }

        if (!capture.allowPossibleDuplicate &&
            (held != null ||
                learned ||
                uncertain.contains(capture.eventId) ||
                await _hasNearbyPayment(existing, expense, reference))) {
          if (automatic && held == null) {
            await _rememberOrigin(expense, origin);
            await _recordCapture(
              key,
              jsonEncode({
                'expense': expense.toJson(),
                'event': capture.eventId,
                'reference': reference,
              }),
            );
          }
          continue;
        }

        await _rememberOrigin(expense, origin);
        await _writeMutation(expense.id, expense);
        await _recordCapture(capture.eventId, 'saved');
        if (reference != null) {
          await _recordCapture('payment:$reference', 'saved');
          await _recordCapture('payment-of:${expense.id}', reference);
        }
        existing.add(expense);
        addedIds.add(expense.id);
      }
    });
    if (addedIds.isNotEmpty) generation++;
    return (state: await _snapshot(), addedIds: addedIds);
  });

  // Local per-account metadata. No notification text enters the history.
  Future<void> _rememberOrigin(Expense expense, String origin) async {
    if (origin.isNotEmpty &&
        await _captureReceipt('origin:${expense.id}') == null) {
      await _recordCapture('origin:${expense.id}', origin);
    }
  }

  static String? ruleKey(String origin, Expense e) {
    final merchant = e.merchant?.trim().toLowerCase();
    if (origin.isEmpty ||
        merchant == null ||
        merchant.isEmpty ||
        merchant == 'unknown')
      return null;
    return 'review-rule:$origin:$merchant';
  }

  Future<Map<String, String>> captureInfo() => _serial(() async {
    final rows =
        await (database.select(database.captureReceipts)..where(
              (r) =>
                  r.eventId.like('origin:%') | r.eventId.like('review-rule:%'),
            ))
            .get();
    return {for (final row in rows) row.eventId: row.outcome};
  });

  Future<void> setReviewRule(String key, bool enabled) => _serial(() async {
    if (!key.startsWith('review-rule:')) throw ArgumentError('Invalid rule');
    if (enabled) {
      if (await _captureReceipt(key) == null)
        await _recordCapture(key, 'review');
    } else {
      await (database.delete(
        database.captureReceipts,
      )..where((r) => r.eventId.equals(key))).go();
    }
  });

  static String reviewKey(PaymentCapture c) =>
      'hold:${c.referenceKey ?? c.eventId}';

  Future<List<PaymentCapture>> reviewPayments() => _serial(() async {
    final rows = await (database.select(
      database.captureReceipts,
    )..where((r) => r.eventId.like('hold:%'))).get();
    return rows.map((row) {
      final data = jsonDecode(row.outcome);
      return (
        expense: Expense.fromJson(data['expense']),
        eventId: data['event'] as String,
        referenceKey: data['reference'] as String?,
        allowPossibleDuplicate: true,
      );
    }).toList();
  });

  Future<void> dismissPayment(PaymentCapture c) => _serial(
    () => database.transaction(() async {
      final key = reviewKey(c);
      if (await _captureReceipt(key) == null) return;
      await (database.delete(
        database.captureReceipts,
      )..where((r) => r.eventId.equals(key))).go();
      for (final id in [
        c.eventId,
        if (c.referenceKey != null) 'payment:${c.referenceKey}',
      ]) {
        if (await _captureReceipt(id) == null)
          await _recordCapture(id, 'dismissed');
      }
    }),
  );

  Future<bool> _hasNearbyPayment(
    List<Expense> existing,
    Expense candidate,
    String? reference,
  ) async {
    for (final prior in existing) {
      if (!TransactionMessage.matchesNearby(prior, candidate)) continue;
      final priorReference = reference == null
          ? null
          : await _captureReceipt('payment-of:${prior.id}');
      if (priorReference == null || priorReference == reference) return true;
    }
    return false;
  }

  Future<String?> _captureReceipt(String eventId) async {
    final receipt = await (database.select(
      database.captureReceipts,
    )..where((receipt) => receipt.eventId.equals(eventId))).getSingleOrNull();
    return receipt?.outcome;
  }

  Future<void> _recordCapture(String eventId, String outcome) async {
    await database
        .into(database.captureReceipts)
        .insert(
          CaptureReceiptsCompanion.insert(eventId: eventId, outcome: outcome),
        );
  }

  Future<void> _writeMutation(String id, Expense? expense) async {
    if (expense != null) {
      await _put(expense);
    } else {
      await (database.update(
        database.localTransactions,
      )..where((r) => r.id.equals(id))).write(
        LocalTransactionsCompanion(deletedAt: Value(DateTime.now().toUtc())),
      );
    }
    final last =
        await (database.select(database.localOutbox)
              ..orderBy([(r) => OrderingTerm.desc(r.sequence)])
              ..limit(1))
            .getSingleOrNull();
    final operation = ExpenseSyncOperation(
      id: const Uuid().v4(),
      type: expense == null
          ? ExpenseSyncOperationType.delete
          : ExpenseSyncOperationType.upsert,
      expenseId: id,
      expense: expense,
      queuedAt: DateTime.now().toUtc(),
    );
    await database
        .into(database.localOutbox)
        .insert(
          LocalOutboxCompanion.insert(
            id: operation.id,
            expenseId: id,
            payload: jsonEncode(operation.toJson()),
            sequence: (last?.sequence ?? -1) + 1,
          ),
        );
  }

  /// An old acknowledgement never overwrites a newer local edit.
  Future<ExpenseLocalState> acknowledge(
    ExpenseSyncOperation operation, {
    int? revision,
  }) => _serial(() async {
    await _ack(operation, revision);
    return _snapshot();
  });

  /// Publish a single fresh ledger after draining the queue.
  Future<void> acknowledgeQueued(
    ExpenseSyncOperation operation,
    int revision,
  ) => _serial(() => _ack(operation, revision));

  Future<void> _ack(ExpenseSyncOperation operation, int? revision) async {
    await database.transaction(() async {
      final pending = await (database.select(
        database.localOutbox,
      )..where((r) => r.id.equals(operation.id))).getSingleOrNull();
      // A delayed duplicate acknowledgement cannot regress a later revision.
      if (pending == null) return;
      if (revision != null) {
        await (database.update(database.localTransactions)
              ..where((r) => r.id.equals(operation.expenseId)))
            .write(LocalTransactionsCompanion(serverRevision: Value(revision)));
      }
      await (database.delete(
        database.localOutbox,
      )..where((r) => r.id.equals(operation.id))).go();
    });
    generation++;
  }

  Future<LocalOutboxData?> nextReady(DateTime now) => _serial(() async {
    // An earlier blocked edit must also block newer edits to the same expense.
    final row = await database
        .customSelect(
          """
      SELECT q.* FROM local_outbox q
      WHERE q.status IN ('pending','offline')
        AND (q.next_attempt_at IS NULL OR q.next_attempt_at <= ?)
        AND NOT EXISTS (SELECT 1 FROM local_outbox earlier
          WHERE earlier.expense_id=q.expense_id AND earlier.sequence<q.sequence)
      ORDER BY q.sequence LIMIT 1
    """,
          variables: [Variable.withDateTime(now)],
        )
        .getSingleOrNull();
    return row == null ? null : database.localOutbox.map(row.data);
  });

  Future<int> prepare(LocalOutboxData operation) => _serial(() async {
    final payload = Map<String, dynamic>.from(
      jsonDecode(operation.payload) as Map,
    );
    if (payload['expected_revision'] is int)
      return payload['expected_revision'] as int;
    final row = await (database.select(
      database.localTransactions,
    )..where((r) => r.id.equals(operation.expenseId))).getSingleOrNull();
    final revision = row?.serverRevision ?? 0;
    payload['expected_revision'] = revision;
    await (database.update(database.localOutbox)
          ..where((r) => r.id.equals(operation.id)))
        .write(LocalOutboxCompanion(payload: Value(jsonEncode(payload))));
    return revision;
  });

  Future<void> recordFailure(LocalOutboxData row, Object error, DateTime now) =>
      _serial(() async {
        final decision = classifySyncFailure(error, row.attemptCount);
        final attempts = row.attemptCount + (decision.consumeAttempt ? 1 : 0);
        await (database.update(
          database.localOutbox,
        )..where((r) => r.id.equals(row.id))).write(
          LocalOutboxCompanion(
            status: Value(decision.status),
            attemptCount: Value(attempts),
            nextAttemptAt: Value(now.add(syncBackoff(attempts))),
          ),
        );
      });

  Future<int> attentionCount() => _serial(
    () async =>
        (await database
                .customSelect(
                  "SELECT COUNT(*) AS n FROM local_outbox WHERE status IN ('attention','auth','conflict')",
                )
                .getSingle())
            .read<int>('n'),
  );

  Future<List<LocalOutboxData>> syncHealth() => _serial(
    () => (database.select(
      database.localOutbox,
    )..orderBy([(r) => OrderingTerm.asc(r.sequence)])).get(),
  );

  Future<void> retryPending() => _serial(() async {
    // Conflicts require reconciliation, never silently overwrite server state.
    await (database.update(
      database.localOutbox,
    )..where((r) => r.status.isNotValue('conflict'))).write(
      const LocalOutboxCompanion(
        status: Value('pending'),
        attemptCount: Value(0),
        nextAttemptAt: Value(null),
      ),
    );
  });

  /// Overlap recent commits. Periodically reconcile older, late commits and
  /// schema backfills which may not advance updated_at.
  Future<DateTime?> syncSince() => _serial(() async {
    final row = await database
        .customSelect('SELECT * FROM sync_cursor WHERE id=1')
        .getSingleOrNull();
    if (row == null) return null;
    final age =
        DateTime.now().millisecondsSinceEpoch - row.read<int>('reconciled');
    if (age < 0 || age >= const Duration(days: 7).inMilliseconds) return null;
    return DateTime.parse(
      row.read<String>('watermark'),
    ).toUtc().subtract(const Duration(minutes: 2));
  });

  Future<ExpenseLocalState> refresh(
    List<Expense> remote,
    int expectedGeneration,
  ) => _serial(
    () async =>
        await _merge(remote, expectedGeneration, replace: true) ??
        await _snapshot(),
  );

  Future<ExpenseLocalState?> mergeChanges(
    ExpenseChanges changes,
    int expectedGeneration, {
    required bool reconcile,
  }) => _serial(
    () => _merge(
      changes.expenses,
      expectedGeneration,
      changes: changes,
      reconcile: reconcile,
    ),
  );

  Future<ExpenseLocalState?> _merge(
    List<Expense> remote,
    int expectedGeneration, {
    ExpenseChanges? changes,
    bool reconcile = false,
    bool replace = false,
  }) async {
    if (expectedGeneration != generation) return null;
    final changed = await database.transaction(() async {
      final pending =
          (await database
                  .customSelect('SELECT DISTINCT expense_id FROM local_outbox')
                  .get())
              .map((r) => r.read<String>('expense_id'))
              .toSet();
      final deleted = changes?.deleted ?? const <String, int>{};
      final ids = {...remote.map((e) => e.id), ...deleted.keys}.toList();
      final table = database.localTransactions;
      final previous = <String, LocalTransaction>{};
      if (replace) {
        for (final r in await database.select(table).get()) {
          previous[r.id] = r;
        }
      } else {
        for (var start = 0; start < ids.length; start += 400) {
          final slice = ids.skip(start).take(400);
          final rows = await (database.select(
            table,
          )..where((r) => r.id.isIn(slice))).get();
          for (final r in rows) {
            previous[r.id] = r;
          }
        }
      }
      final writes = <LocalTransactionsCompanion>[];
      for (final expense in remote) {
        if (pending.contains(expense.id)) continue;
        final prior = previous[expense.id];
        if (prior != null && prior.serverRevision > expense.revision) continue;
        var next = expense;
        if (!expense.hasTime && prior != null && prior.deletedAt == null) {
          final known = Expense.fromJson(
            jsonDecode(prior.payload) as Map<String, dynamic>,
          );
          if (known.hasTime &&
              known.date.year == expense.date.year &&
              known.date.month == expense.date.month &&
              known.date.day == expense.date.day) {
            next = expense.copyWith(date: known.date);
          }
        }
        final row = _row(next, expense.revision);
        if (prior != null &&
            prior.deletedAt == null &&
            prior.serverRevision == expense.revision &&
            prior.payload == row.payload.value)
          continue;
        writes.add(row);
      }
      final remove = <String>{
        for (final e in deleted.entries)
          if (!pending.contains(e.key) &&
              previous.containsKey(e.key) &&
              previous[e.key]!.serverRevision <= e.value)
            e.key,
      };
      if (replace)
        remove.addAll(
          previous.keys.toSet().difference(ids.toSet()).difference(pending),
        );
      if (writes.isNotEmpty || remove.isNotEmpty) {
        await database.batch((batch) {
          batch.insertAllOnConflictUpdate(table, writes);
          for (final id in remove) {
            batch.deleteWhere(table, (r) => r.id.equals(id));
          }
        });
      }
      if (changes?.latest case final latest?) {
        await database.customStatement(
          """
          INSERT INTO sync_cursor(id,watermark,reconciled) VALUES(1,?,?)
          ON CONFLICT(id) DO UPDATE SET watermark=max(watermark,excluded.watermark),
          reconciled=CASE WHEN excluded.reconciled>0 THEN excluded.reconciled ELSE reconciled END
          WHERE excluded.watermark>watermark OR excluded.reconciled>0
        """,
          [
            latest.toUtc().toIso8601String(),
            reconcile ? DateTime.now().millisecondsSinceEpoch : 0,
          ],
        );
      }
      return writes.isNotEmpty || remove.isNotEmpty;
    });
    if (!changed) return null;
    generation++;
    return _snapshot();
  }

  Future<void> close() {
    _closing = true;
    return _closeFuture ??= _tail.then((_) async {
      _closed = true;
      await database.close();
    });
  }
}
