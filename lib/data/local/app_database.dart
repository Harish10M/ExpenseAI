import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import 'database_key_store.dart';

part 'app_database.g.dart';

class LocalTransactions extends Table {
  TextColumn get id => text()();
  IntColumn get amountPaise => integer()();
  TextColumn get payload => text()();
  IntColumn get localGeneration => integer().withDefault(const Constant(0))();
  IntColumn get serverRevision => integer().withDefault(const Constant(0))();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class LocalOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get payload => text()();
  IntColumn get sequence => integer()();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class MigrationRuns extends Table {
  TextColumn get version => text()();
  TextColumn get sourceDigest => text()();
  IntColumn get transactionCount => integer()();
  IntColumn get operationCount => integer()();
  DateTimeColumn get completedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {version};
}

class CaptureReceipts extends Table {
  TextColumn get eventId => text()();
  TextColumn get outcome => text()();
  @override
  Set<Column> get primaryKey => {eventId};
}

@DriftDatabase(
  tables: [LocalTransactions, LocalOutbox, MigrationRuns, CaptureReceipts],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _installSyncSupport();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await _installSyncSupport();
    },
  );

  Future<void> _installSyncSupport() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS outbox_order ON local_outbox(sequence)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS outbox_entity ON local_outbox(expense_id, sequence)',
    );
    await customStatement(
      'CREATE TABLE IF NOT EXISTS sync_cursor (id INTEGER PRIMARY KEY CHECK(id=1), watermark TEXT NOT NULL, reconciled INTEGER NOT NULL)',
    );
  }

  static Future<AppDatabase> openForAccount(
    String userId, {
    DatabaseKeyStore keys = const SecureDatabaseKeyStore(),
  }) async {
    final account = databaseAccountId(userId);
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/encrypted_ledger');
    await directory.create(recursive: true);
    final file = File('${directory.path}/$account.sqlite');
    final key = await obtainDatabaseKey(
      store: keys,
      account: account,
      databaseExists: await file.exists(),
    );
    return AppDatabase(encryptedExecutor(file, key));
  }

  /// Also used by integration tests against an actual encrypted file.
  static QueryExecutor encryptedExecutor(File file, String key) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
      throw const DatabaseKeyUnavailable();
    }
    return NativeDatabase.createInBackground(
      file,
      setup: (database) {
        if (database.select('PRAGMA cipher;').isEmpty) {
          throw StateError('Encrypted SQLite is not bundled');
        }
        database.execute("PRAGMA key = '$key';");
        // Forces wrong-key detection before the application can use the store.
        database.select('SELECT count(*) FROM sqlite_master');
      },
    );
  }
}
