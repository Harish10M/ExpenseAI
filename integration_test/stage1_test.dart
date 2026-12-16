import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:expense_tracker/data/expense_repository.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/data/local/database_key_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android encrypted ledger survives close/reopen and native storage works',
    (tester) async {
      // Only run with ORG_GRADLE_PROJECT_stage1Test=true, isolated from the user's app.
      final account = 'device-test-${DateTime.now().microsecondsSinceEpoch}';
      var repository = await ExpenseRepository.open(account);
      final expense = Expense(
        id: 'device-expense',
        title: 'Synthetic test',
        amount: 123.45,
        category: ExpenseCategory.food,
        date: DateTime(2026, 9, 5),
      );
      await repository.save(expense);
      await repository.close();
      repository = await ExpenseRepository.open(account);
      expect((await repository.read()).expenses.single.amount, 123.45);
      expect((await repository.read()).pendingOperations, hasLength(1));
      await repository.delete(expense.id);
      await repository.close();
      repository = await ExpenseRepository.open(account);
      expect((await repository.read()).expenses, isEmpty);
      expect((await repository.read()).pendingOperations, hasLength(2));
      await repository.close();
      final accountHash = databaseAccountId(account);
      final support = await getApplicationSupportDirectory();
      final databasePath =
          '${support.path}/encrypted_ledger/$accountHash.sqlite';
      // Real bundled native library: neither an unkeyed nor wrong-key reader
      // may access the schema, even in release mode.
      for (final wrongKey in [null, List.filled(64, '0').join()]) {
        final reader = sqlite.sqlite3.open(databasePath);
        try {
          if (wrongKey != null) reader.execute("PRAGMA key = '$wrongKey';");
          expect(
            () => reader.select('SELECT count(*) FROM sqlite_master'),
            throwsA(isA<sqlite.SqliteException>()),
          );
        } finally {
          reader.close();
        }
      }
      const keys = SecureDatabaseKeyStore();
      final preservedKey = await keys.read(accountHash);
      expect(preservedKey, isNotNull);
      // Simulate key loss in the database namespace for this new synthetic
      // account only. The auth store does not contain the database key.
      const store = FlutterSecureStorage(
        aOptions: AndroidOptions(
          resetOnError: false,
          migrateWithBackup: true,
          storageNamespace: 'expenseai_database_v1',
          preferencesKeyPrefix:
              'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg',
        ),
      );
      try {
        await store.delete(key: 'expense_database_v1_$accountHash');
        expect(await keys.read(accountHash), isNull);
        await expectLater(
          ExpenseRepository.open(account),
          throwsA(isA<DatabaseKeyUnavailable>()),
        );
      } finally {
        await keys.write(accountHash, preservedKey!);
      }
      repository = await ExpenseRepository.open(account);
      expect((await repository.read()).pendingOperations, hasLength(2));
      await repository.close();
      const channel = MethodChannel(
        'com.expenseai.expense_tracker/notifications',
      );
      await channel.invokeMethod('setAccount', {'account': 'synthetic_test'});
      await channel.invokeMethod('updateWidget', {
        'account': 'synthetic_test',
        'values': {'today_spend': 'test'},
      });
      await channel.invokeMethod('setAccount', {'account': null});
      expect(await channel.invokeMethod<bool>('captureHealth'), false);
      expect(Platform.isAndroid, true);
    },
  );
}
