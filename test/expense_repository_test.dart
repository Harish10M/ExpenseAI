import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/data/expense_repository.dart';
import 'package:expense_tracker/data/local/app_database.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/expense.dart';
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
