import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/data/expense_repository.dart';
import 'package:expense_tracker/data/local/app_database.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/expense_local_store.dart';
import 'package:expense_tracker/widgets/expense_storage_gate.dart';

Expense expense(String id, double amount) => Expense(
  id: id,
  title: 'Lunch',
  amount: amount,
  category: ExpenseCategory.food,
  date: DateTime(2026, 9, 5),
);

void main() {
  late ExpenseRepository repository;
  setUp(() {
    repository = ExpenseRepository('a', AppDatabase(NativeDatabase.memory()));
  });
  tearDown(() => repository.close());
  test(
    'v1 ledger upgrade retains offline work and installs queue indexes',
    () async {
      final dir = await Directory.systemTemp.createTemp('ledger-upgrade');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/ledger.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      final old = ExpenseRepository('a', db);
      await old.save(expense('draft', 23));
      await db.customStatement('DROP TABLE sync_cursor');
      await db.customStatement('DROP INDEX outbox_order');
      await db.customStatement('DROP INDEX outbox_entity');
      await db.customStatement('PRAGMA user_version=1');
      await old.close();
      final upgraded = ExpenseRepository(
        'a',
        AppDatabase(NativeDatabase(file)),
      );
      addTearDown(upgraded.close);
      expect(await upgraded.syncSince(), isNull);
      expect((await upgraded.read()).expenses.single.amount, 23);
      expect((await upgraded.nextReady(DateTime.now()))!.expenseId, 'draft');
      expect(
        await upgraded.database
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='index' AND name LIKE 'outbox_%'",
            )
            .get(),
        hasLength(2),
      );
    },
  );

  test(
    'incremental sync skips unchanged rows, applies explicit deletes and preserves pending edits',
    () async {
      final time = DateTime.utc(2026, 12, 17);
      final initial = ExpenseChanges();
      for (final id in ['a', 'b', 'c']) {
        initial.add({
          ...expense(id, 30).toJson(),
          'updated_at': time.toIso8601String(),
          'revision': 1,
        });
      }
      Future<ExpenseLocalState?> merge(
        ExpenseChanges changes, {
        bool full = false,
      }) => repository.mergeChanges(
        changes,
        repository.generation,
        reconcile: full,
      );
      expect((await merge(initial, full: true))!.expenses, hasLength(3));
      expect(
        await repository.syncSince(),
        time.subtract(const Duration(minutes: 2)),
      );
      expect(await merge(initial), isNull);
      await repository.save(expense('a', 40));
      final delta = ExpenseChanges();
      for (final id in ['a', 'b']) {
        delta.add({
          'id': id,
          'revision': 2,
          'deleted_at': 'deleted',
          'updated_at': time.add(const Duration(hours: 1)).toIso8601String(),
        });
      }
      final changed = await merge(delta);
      expect(changed!.expenses.map((e) => e.id), unorderedEquals(['a', 'c']));
      expect(changed.expenses.firstWhere((e) => e.id == 'a').amount, 40);
      expect(await merge(delta), isNull);
    },
  );

  test(
    'stale response cannot move the cursor or delete a newer edit',
    () async {
      final old = repository.generation;
      await repository.save(expense('new', 45));
      final stale = ExpenseChanges()..latest = DateTime.now().toUtc();
      stale.deleted['new'] = 5;
      expect(
        await repository.mergeChanges(stale, old, reconcile: true),
        isNull,
      );
      expect(await repository.syncSince(), isNull);
      expect((await repository.read()).expenses.single.amount, 45);
    },
  );

  test('queue respects blocked edits and sends other expenses first', () async {
    await repository.save(expense('a', 20));
    await repository.save(expense('a', 21));
    await repository.save(expense('b', 22));
    final now = DateTime.now().toUtc();
    final first = (await repository.nextReady(now))!;
    await repository.recordFailure(
      first,
      const SocketException('offline'),
      now,
    );
    expect((await repository.nextReady(now))!.expenseId, 'b');
    expect(
      (await repository.nextReady(now.add(const Duration(minutes: 1))))!.id,
      first.id,
    );
    final op = (await repository.read()).pendingOperations.first;
    await repository.acknowledgeQueued(op, 1);
    expect(await repository.prepare((await repository.nextReady(now))!), 1);
    expect(await repository.attentionCount(), 0);
  });
  test(
    'corrections hold future matches only for that source and can be undone',
    () async {
      PaymentCapture row(String id, int hour) => (
        expense: expense(id, 310).copyWith(
          merchant: 'Fuel',
          source: ExpenseSource.notification,
          date: DateTime(2026, 12, 17, hour * 2),
        ),
        eventId: id,
        referenceKey: null,
        allowPossibleDuplicate: false,
      );
      Future<ExpenseLocalState> save(String id, int hour, String app) async =>
          (await repository.capturePayments(
            [row(id, hour)],
            automatic: true,
            origins: {id: app},
          )).state;
      await save('first', 1, 'app');
      final rule = ExpenseRepository.ruleKey('app', row('first', 1).expense)!;
      await repository.setReviewRule(rule, true);
      expect((await save('next', 2, 'app')).expenses, hasLength(1));
      expect((await repository.reviewPayments()).single.eventId, 'next');
      expect((await repository.captureInfo())['origin:next'], 'app');
      expect((await save('other', 3, 'bank')).expenses, hasLength(2));
      await repository.setReviewRule(rule, false);
      expect((await save('again', 4, 'app')).expenses, hasLength(3));
      expect((await repository.captureInfo())['origin:first'], 'app');
    },
  );

  PaymentCapture alert(
    String id,
    ExpenseSource source, {
    String? ref,
    int minutes = 0,
  }) => (
    expense: expense(id, 250).copyWith(
      source: source,
      title: id,
      date: DateTime(2026, 9, 5, 10, minutes),
    ),
    eventId: id,
    referenceKey: ref,
    allowPossibleDuplicate: false,
  );

  test(
    'Different payee names and delayed SMS stay out of totals until confirmed',
    () async {
      final sms = alert('Bank', ExpenseSource.sms, ref: 'ref', minutes: 22);
      await Future.wait([
        repository.capturePayments([
          alert('Cafe', ExpenseSource.notification),
        ], automatic: true),
        repository.capturePayments([sms, sms], automatic: true),
      ]);
      expect((await repository.read()).expenses, hasLength(1));
      final held = (await repository.reviewPayments()).single;
      expect(held.expense.title, 'Bank');
      await repository.dismissPayment(held);
      await repository.capturePayments([sms], automatic: true);
      expect(await repository.reviewPayments(), isEmpty);
      expect((await repository.read()).expenses, hasLength(1));
    },
  );

  test('Explicit review is atomic and replay safe across sources', () async {
    final sms = alert('SMS', ExpenseSource.sms, ref: 'r');
    await repository.capturePayments(
      [sms],
      automatic: true,
      uncertain: {'SMS'},
    );
    expect((await repository.read()).expenses, isEmpty);
    final row = (await repository.reviewPayments()).single;
    await Future.wait([
      repository.capturePayments([row], resolving: true),
      repository.capturePayments([row], resolving: true),
      repository.capturePayments([
        alert('App', ExpenseSource.notification, ref: 'r'),
      ], automatic: true),
    ]);
    expect(await repository.reviewPayments(), isEmpty);
    expect((await repository.read()).expenses, hasLength(1));
  });

  test('Same amount on date-only legacy row requires review', () async {
    await repository.save(expense('legacy', 250).copyWith(hasTime: false));
    await repository.capturePayments([
      alert('inbox', ExpenseSource.sms),
    ], automatic: true);
    expect((await repository.reviewPayments()).single.eventId, 'inbox');
    expect((await repository.read()).expenses, hasLength(1));
  });

  test(
    'refresh preserves payment time on legacy and upgraded servers',
    () async {
      final paid = expense(
        'fuel',
        100,
      ).copyWith(source: ExpenseSource.sms, date: DateTime(2026, 9, 5, 14, 37));
      final pending = (await repository.save(paid)).pendingOperations.single;
      await repository.acknowledge(pending, revision: 1);
      final row = {...paid.toJson(), 'revision': 1, 'date': '2026-09-05'};
      Future<Expense> refresh() async => (await repository.refresh([
        Expense.fromJson(row),
      ], repository.generation)).expenses.single;
      expect((await refresh()).date, paid.date);
      row['expense_time'] = '16:21:13.125';
      expect((await refresh()).date, DateTime(2026, 9, 5, 16, 21, 13, 125));
      row['expense_time'] = '00:00:00';
      expect((await refresh()).date, DateTime(2026, 9, 5));
      row.remove('expense_time');
      row['date'] = '2026-09-06';
      expect((await refresh()).date, DateTime(2026, 9, 6));
    },
  );

  test('a reopened outbox preserves the original expense request', () {
    final saved = {
      ...expense('legacy', 100).toJson(),
      // DateTime parses this with an offset and normalizes its date on output.
      'date': '2026-12-16T23:55:00-05:00',
    };
    final queued = <String, dynamic>{
      'id': 'old-operation',
      'type': 'upsert',
      'expense_id': 'legacy',
      'queued_at': '2026-12-17T05:00:00.000Z',
      'expense': saved,
    };
    final operation = ExpenseSyncOperation.fromJson(queued);
    expect(operation.expense!.toJson()['date'], isNot(saved['date']));
    expect(operation.expensePayload, saved);
    expect(
      ExpenseSyncOperation.fromJson(operation.toJson()).expensePayload,
      saved,
    );
  });

  test('editing details can preserve a date-only expense', () {
    final prior = Expense.fromJson({
      ...expense('legacy', 100).toJson(),
      'date': '2026-09-05',
    });
    final edited = prior.copyWith(
      date: DateTime(2026, 9, 6),
      hasTime: prior.hasTime,
      notes: 'Note only',
    );
    expect(edited.hasTime, isFalse);
    expect(edited.toJson()['date'], '2026-09-06');
  });

  test(
    'Uncategorized survives local ledger and outbox serialization',
    () async {
      await repository.save(
        expense(
          'unclassified',
          12.5,
        ).copyWith(category: ExpenseCategory.uncategorized),
      );
      final state = await repository.read();
      expect(state.expenses.single.category, ExpenseCategory.uncategorized);
      expect(
        state.pendingOperations.single.expense!.category,
        ExpenseCategory.uncategorized,
      );
    },
  );

  test('failed outbox write rolls back ledger edit and delete', () async {
    await repository.save(expense('a', 250));
    await repository.database.customStatement(
      '''CREATE TRIGGER reject_write
      BEFORE INSERT ON local_outbox BEGIN SELECT RAISE(ABORT, 'disk full'); END''',
    );
    await expectLater(repository.save(expense('a', 200)), throwsA(anything));
    await expectLater(repository.delete('a'), throwsA(anything));
    final state = await repository.read();
    expect(state.expenses.single.amount, 250);
    expect(state.pendingOperations, hasLength(1));
  });

  test(
    'old acknowledgement preserves a later edit and its pending operation',
    () async {
      final original = await repository.save(expense('a', 250));
      await repository.save(expense('a', 200));
      final state = await repository.acknowledge(
        original.pendingOperations.single,
      );
      expect(state.expenses.single.amount, 200);
      expect(state.pendingOperations.single.expense!.amount, 200);
    },
  );

  test('duplicate acknowledgement cannot regress server revision', () async {
    final first = (await repository.save(
      expense('a', 100),
    )).pendingOperations.single;
    await repository.acknowledge(first, revision: 1);
    final second = (await repository.save(
      expense('a', 200),
    )).pendingOperations.single;
    await repository.acknowledge(second, revision: 2);
    final state = await repository.acknowledge(first, revision: 1);
    expect(state.expenses.single.revision, 2);
    expect(state.expenses.single.amount, 200);
    expect(state.pendingOperations, isEmpty);
  });

  test('stale refresh cannot erase a new save or revive a deletion', () async {
    final oldGeneration = repository.generation;
    await repository.save(expense('a', 100));
    expect(
      (await repository.refresh([], oldGeneration)).expenses,
      hasLength(1),
    );
    await repository.delete('a');
    final current = repository.generation;
    final state = await repository.refresh([expense('a', 100)], current);
    expect(state.expenses, isEmpty);
    expect(state.pendingOperations.last.type.name, 'delete');
  });

  test('concurrent local saves retain every operation in order', () async {
    await Future.wait(
      List.generate(10, (i) => repository.save(expense('$i', i + 1.0))),
    );
    final state = await repository.read();
    expect(state.expenses, hasLength(10));
    expect(
      state.pendingOperations.map((e) => e.expenseId),
      List.generate(10, (i) => '$i'),
    );
  });

  test(
    'account handles remain isolated and closed handle rejects writes',
    () async {
      final other = ExpenseRepository(
        'b',
        AppDatabase(NativeDatabase.memory()),
      );
      addTearDown(other.close);
      await repository.save(expense('a', 100));
      expect((await other.read()).expenses, isEmpty);
      await repository.close();
      await expectLater(repository.save(expense('later', 5)), throwsStateError);
    },
  );

  test('Live capture and inbox import share payment receipts', () async {
    final first = expense('live', 250);
    final repeated = expense(
      'import',
      250,
    ).copyWith(title: 'Alternate merchant');
    final distinct = expense('distinct', 250);
    final result = await Future.wait([
      repository.capturePayments([
        (
          expense: first,
          eventId: 'live',
          referenceKey: 'ref1',
          allowPossibleDuplicate: false,
        ),
      ]),
      repository.capturePayments([
        (
          expense: repeated,
          eventId: 'sms:first',
          referenceKey: 'ref1',
          allowPossibleDuplicate: false,
        ),
        (
          expense: distinct,
          eventId: 'sms:second',
          referenceKey: 'ref2',
          allowPossibleDuplicate: false,
        ),
      ]),
    ]);
    expect(result[1].addedIds, {'distinct'});
    expect(
      result[1].state.expenses.map((expense) => expense.id),
      unorderedEquals(['live', 'distinct']),
    );

    await repository.delete('distinct');
    final retry = await repository.capturePayments([
      (
        expense: expense('retried', 250),
        eventId: 'sms:second',
        referenceKey: 'ref2',
        allowPossibleDuplicate: true,
      ),
    ]);
    expect(retry.addedIds, isEmpty);
    expect(retry.state.expenses.single.id, 'live');
  });

  test(
    'Nearby legacy payments need explicit review while later ones import',
    () async {
      final first = expense('existing', 250);
      await repository.save(first);
      final nearby = expense(
        'nearby',
        250,
      ).copyWith(date: first.date.add(const Duration(minutes: 1)));
      final later = expense(
        'later',
        250,
      ).copyWith(date: first.date.add(const Duration(days: 1)));
      final result = await repository.capturePayments([
        (
          expense: nearby,
          eventId: 'sms:nearby',
          referenceKey: null,
          allowPossibleDuplicate: false,
        ),
        (
          expense: later,
          eventId: 'sms:later',
          referenceKey: null,
          allowPossibleDuplicate: false,
        ),
      ]);
      expect(result.addedIds, {'later'});
      final confirmed = await repository.capturePayments([
        (
          expense: nearby,
          eventId: 'sms:nearby',
          referenceKey: null,
          allowPossibleDuplicate: true,
        ),
      ]);
      expect(confirmed.addedIds, {'nearby'});
    },
  );

  testWidgets('storage failure is actionable at large text on a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: ExpenseStorageGate(
            error: 'Your files have been kept.',
            onRetry: () {
              retried = true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Your records need attention'), findsOneWidget);
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
    expect(tester.takeException(), isNull);
  });
}
