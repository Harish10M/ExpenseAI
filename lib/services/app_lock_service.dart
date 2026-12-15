import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';

enum AppLockResult { success, failed, cancelled, notAvailable }

class AppLockService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static final _auth = LocalAuthentication();

  static const _pinKey = 'app_lock_pin';
  static const _lockEnabledKey = 'app_lock_enabled';
  static const _lockTimeoutKey = 'app_lock_timeout_minutes';
  static const _lastForegroundKey = 'app_lock_last_foreground';
  static const _biometricKey = 'app_lock_biometric';
  static const _dailyReminderKey = 'daily_reminder_enabled';

  // ── Biometric availability ────────────────────────────────────────────────

  static Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isDeviceSupported = await _auth.isDeviceSupported();
      return canCheck && isDeviceSupported;
    } catch (_) {
      return false;
    }
  }

  static Future<List<BiometricType>> availableBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return [];
    }
  }

  // ── Authentication ────────────────────────────────────────────────────────

  static Future<AppLockResult> authenticateWithBiometric() async {
    try {
      final available = await isBiometricAvailable();
      if (!available) return AppLockResult.notAvailable;

      final authenticated = await _auth.authenticate(
        localizedReason: 'Authenticate to open ${AppStrings.appName}',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
      return authenticated ? AppLockResult.success : AppLockResult.failed;
    } catch (_) {
      return AppLockResult.failed;
    }
  }

  // ── PIN management ────────────────────────────────────────────────────────

  static Future<void> setupPin(String pin) async {
    await _storage.write(key: _pinKey, value: pin);
  }

  static Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: _pinKey);
    return stored != null && stored == pin;
  }

  static Future<bool> hasPin() async {
    final pin = await _storage.read(key: _pinKey);
    return pin != null && pin.isNotEmpty;
  }

  static Future<void> clearPin() async {
    await _storage.delete(key: _pinKey);
  }

  // ── Lock settings ─────────────────────────────────────────────────────────

  static Future<bool> isLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_lockEnabledKey) ?? false;
  }

  static Future<void> setLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lockEnabledKey, enabled);
  }

  static Future<bool> isBiometricPreferred() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricKey) ?? true;
  }

  static Future<void> setBiometricPreferred(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricKey, value);
  }

  /// Lock timeout in minutes. 0 = always lock on resume.
  static Future<int> getLockTimeout() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_lockTimeoutKey) ?? 5;
  }

  static Future<void> setLockTimeout(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lockTimeoutKey, minutes);
  }

  static Future<bool> isDailyReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dailyReminderKey) ?? false;
  }

  static Future<void> setDailyReminder(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dailyReminderKey, enabled);
  }

  // ── Lock state tracking ───────────────────────────────────────────────────

  static Future<void> recordForeground() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        _lastForegroundKey, DateTime.now().millisecondsSinceEpoch);
  }

  static Future<bool> isLockRequired() async {
    final enabled = await isLockEnabled();
    if (!enabled) return false;

    final prefs = await SharedPreferences.getInstance();
    final lastFg = prefs.getInt(_lastForegroundKey);
    if (lastFg == null) return true;

    final timeout = await getLockTimeout();
    if (timeout == 0) return true;

    final elapsed = DateTime.now().millisecondsSinceEpoch - lastFg;
    return elapsed > (timeout * 60 * 1000);
  }
}
