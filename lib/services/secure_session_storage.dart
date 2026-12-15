import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage(this.legacyKey);
  final String legacyKey;
  static const storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
  );
  // Authentication can be renewed; financial storage must never be reset.
  // Isolate new sessions from the legacy store and preserve its ciphertext.
  static const sessionStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      resetOnError: false,
      migrateWithBackup: true,
      storageNamespace: 'expenseai_auth_v2',
    ),
  );
  String get key => 'secure_$legacyKey';
  String get sessionKey => 'auth_v2_$legacyKey';
  String get migrationKey => 'auth_v2_migrated_$legacyKey';
  @override
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(migrationKey) == true) return;
    var session = await sessionStorage.read(key: sessionKey);
    if (session == null) {
      try {
        session = await storage.read(key: key);
      } on PlatformException catch (error) {
        // Only confirmed ciphertext authentication failures permit re-login.
        // Locked devices, unavailable plugins and other failures still retry.
        final detail = '${error.message} ${error.details}';
        if (!detail.contains('AEADBadTagException') &&
            !detail.contains('BAD_DECRYPT'))
          rethrow;
      }
      session ??= prefs.getString(legacyKey);
      if (session != null) {
        await sessionStorage.write(key: sessionKey, value: session);
        if (await sessionStorage.read(key: sessionKey) != session) {
          throw StateError('Session storage unavailable');
        }
      }
    }
    if (!await prefs.setBool(migrationKey, true)) {
      throw StateError('Session migration could not be recorded');
    }
    if (prefs.containsKey(legacyKey) && !await prefs.remove(legacyKey))
      throw StateError('Session cleanup failed');
  }

  @override
  Future<String?> accessToken() => sessionStorage.read(key: sessionKey);
  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;
  @override
  Future<void> persistSession(String persistSessionString) =>
      sessionStorage.write(key: sessionKey, value: persistSessionString);
  @override
  Future<void> removePersistedSession() async {
    // Remove old session first so it can never be resurrected after a crash.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(legacyKey) && !await prefs.remove(legacyKey))
      throw StateError('Session cleanup failed');
    await sessionStorage.delete(key: sessionKey);
  }
}

class SecurePkceStorage extends GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) =>
      SecureSessionStorage.sessionStorage.read(key: 'pkce_v2_$key');
  @override
  Future<void> setItem({required String key, required String value}) =>
      SecureSessionStorage.sessionStorage.write(
        key: 'pkce_v2_$key',
        value: value,
      );
  @override
  Future<void> removeItem({required String key}) =>
      SecureSessionStorage.sessionStorage.delete(key: 'pkce_v2_$key');
}
