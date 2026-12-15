import 'package:expense_tracker/services/money_plan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/services/secure_session_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  for (final mode in ['healthy', 'corrupt', 'locked']) {
    test('plans preserve legacy bills and isolate new writes: $mode', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      String? fresh;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        final isolated =
            args['options']['storageNamespace'] == 'expenseai_plan_v2';
        expect(args['key'], isolated ? 'money_plan_v2_u' : 'money_plan_v1_u');
        if (call.method == 'read') {
          if (isolated) return fresh;
          if (mode != 'healthy')
            throw PlatformException(
              code: 'Exception',
              message: mode == 'locked'
                  ? 'UserNotAuthenticatedException'
                  : 'BAD_DECRYPT',
            );
          return '{"payday":25,"bills":[{"name":"Rent","paise":50000,"day":2}]}';
        }
        expect(isolated, isTrue);
        expect(call.method, 'write');
        fresh = args['value'];
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      if (mode == 'locked') {
        await expectLater(
          MoneyPlan.read('u'),
          throwsA(isA<PlatformException>()),
        );
        return;
      }
      final plan = await MoneyPlan.read('u');
      expect(plan.legacyUnavailable, mode == 'corrupt');
      expect(fresh, isNull);
      if (mode == 'healthy') expect(plan.bills.single.name, 'Rent');
      plan.bills.add(const Bill('Water', 12000, 4));
      await plan.save('u');
      final saved = await MoneyPlan.read('u');
      expect(saved.bills.last.name, 'Water');
      expect(saved.bills.length, mode == 'healthy' ? 2 : 1);
    });
    test('session migration preserves financial storage: $mode', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({});
      String? fresh;
      var legacyReads = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final options = Map<String, dynamic>.from(args['options'] as Map);
        expect(options['resetOnError'], 'false');
        expect(args['key'], anyOf('secure_test-auth', 'auth_v2_test-auth'));
        final newStore = options['storageNamespace'] == 'expenseai_auth_v2';
        if (call.method == 'read') {
          if (newStore) return fresh;
          legacyReads++;
          if (mode == 'corrupt')
            throw PlatformException(
              code: 'Exception',
              message: 'javax.crypto.AEADBadTagException: BAD_DECRYPT',
            );
          if (mode == 'locked')
            throw PlatformException(
              code: 'Exception',
              message: 'UserNotAuthenticatedException',
            );
          return 'valid-session';
        }
        expect(
          newStore,
          isTrue,
          reason: 'Never mutate legacy or financial storage',
        );
        if (call.method == 'write') {
          fresh = args['value'] as String;
          return null;
        }
        if (call.method == 'delete') {
          fresh = null;
          return null;
        }
        fail('Unexpected operation ${call.method}');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final session = SecureSessionStorage('test-auth');
      if (mode == 'locked') {
        await expectLater(
          session.initialize(),
          throwsA(isA<PlatformException>()),
        );
        expect(
          (await SharedPreferences.getInstance()).getBool(session.migrationKey),
          isNull,
        );
        return;
      }
      await session.initialize();
      expect(
        await session.accessToken(),
        mode == 'healthy' ? 'valid-session' : null,
      );
      await session.persistSession('new-session');
      expect(await session.accessToken(), 'new-session');
      await session.removePersistedSession();
      await SecureSessionStorage('test-auth').initialize();
      expect(await session.accessToken(), isNull);
      expect(
        legacyReads,
        1,
        reason: 'Sign-out must not resurrect the legacy session',
      );
    });
  }
}
