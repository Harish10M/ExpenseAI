import 'dart:async';

import 'package:expense_tracker/screens/auth/signup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> fillSignup(WidgetTester tester) async {
  final fields = find.byType(TextFormField);
  for (final (index, value) in [
    (0, 'Test User'),
    (1, 'test@example.com'),
    (2, 'password123'),
    (3, 'password123'),
  ]) {
    await tester.ensureVisible(fields.at(index));
    await tester.enterText(fields.at(index), value);
  }
  await tester.ensureVisible(find.text('Create Account').last);
}

void main() {
  testWidgets('Confirmation carries email back and blocks repeated submit', (
    tester,
  ) async {
    final pending = Completer<SignupOutcome>();
    var calls = 0;
    String? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returned = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => SignupScreen(
                      request: (email, password, name) {
                        calls++;
                        return pending.future;
                      },
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await fillSignup(tester);
    await tester.tap(find.text('Create Account').last);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(calls, 1);
    pending.complete(SignupOutcome.confirmationRequired);
    await tester.pumpAndSettle();
    expect(
      find.text('Check your email to finish creating your account'),
      findsOneWidget,
    );
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(returned, 'test@example.com');
  });

  testWidgets('Profile failure does not repeat signup or block closing', (
    tester,
  ) async {
    var profiles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => SignupScreen(
                    request: (_, __, ___) async => SignupOutcome.signedIn,
                    provisionProfile: () async {
                      profiles++;
                      throw StateError('offline');
                    },
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await fillSignup(tester);
    await tester.tap(find.text('Create Account').last);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(profiles, 1);
  });

  testWidgets('Disposal during signup is safe', (tester) async {
    final pending = Completer<SignupOutcome>();
    await tester.pumpWidget(
      MaterialApp(home: SignupScreen(request: (_, __, ___) => pending.future)),
    );
    await tester.pumpAndSettle();
    await fillSignup(tester);
    await tester.tap(find.text('Create Account').last);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete(SignupOutcome.confirmationRequired);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
