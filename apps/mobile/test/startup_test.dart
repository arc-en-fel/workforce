import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workforce_app/app/environment.dart';
import 'package:workforce_app/app/startup.dart';
import 'package:workforce_app/app/workforce_app.dart';

const environment = AppEnvironment(
  supabaseUrl: 'https://startup.invalid',
  publishableKey: 'sb_publishable_test_only',
);
const ready = MaterialApp(home: Scaffold(body: Text('Workspace ready')));

void main() {
  testWidgets('missing defines show setup without starting plugins', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      StartupApp(
        environment: const AppEnvironment(supabaseUrl: '', publishableKey: ''),
        initialize: (_) async {
          calls++;
          return ready;
        },
      ),
    );
    expect(find.text('Workspace setup'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(calls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'startup renders loading while plugin initialization is pending',
    (tester) async {
      final pending = Completer<Widget>();
      await tester.pumpWidget(
        StartupApp(environment: environment, initialize: (_) => pending.future),
      );
      expect(find.text('Starting Workforce'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(ready);
      await tester.pumpAndSettle();
      expect(find.text('Workspace ready'), findsOneWidget);
    },
  );

  testWidgets('temporary failure is diagnosed and retry cannot overlap', (
    tester,
  ) async {
    final failure = PlatformException(
      code: 'storage_unavailable',
      message: 'private session and credentials must never reach the screen',
    );
    final pending = Completer<Widget>();
    final failures = <Object>[];
    var attempts = 0;
    await tester.pumpWidget(
      StartupApp(
        environment: environment,
        initialize: (_) async {
          if (++attempts == 1) throw failure;
          return pending.future;
        },
        reportFailure: (error, stack) {
          failures.add(error);
          expect(stack.toString(), isNotEmpty);
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to open Workforce'), findsOneWidget);
    expect(find.textContaining('private session'), findsNothing);
    expect(failures, [failure]);
    final retry = tester
        .widget<FilledButton>(find.byType(FilledButton))
        .onPressed!;
    retry();
    retry();
    await tester.pump();
    expect(attempts, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(ready);
    await tester.pumpAndSettle();
    expect(find.text('Workspace ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline initialization can be retried after network recovery', (
    tester,
  ) async {
    var online = false;
    await tester.pumpWidget(
      StartupApp(
        environment: environment,
        initialize: (_) async {
          if (!online) throw TimeoutException('offline');
          return ready;
        },
        reportFailure: (_, _) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Workspace ready'), findsOneWidget);
  });

  testWidgets('completion after unmount does not update disposed state', (
    tester,
  ) async {
    final pending = Completer<Widget>();
    await tester.pumpWidget(
      StartupApp(environment: environment, initialize: (_) => pending.future),
    );
    await tester.pumpWidget(const SizedBox());
    pending.complete(ready);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('startup diagnostics retain type and source but omit payloads', () {
    final messages = <String>[];
    final previousPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message ?? '');
    addTearDown(() => debugPrint = previousPrint);
    reportStartupFailure(
      PlatformException(
        code: 'private-code',
        message: 'private-token@example.com',
      ),
      StackTrace.fromString(
        '#0 initializeWorkforce (package:workforce_app/app/startup.dart:30:5)\n'
        'https://private.example/?access_token=private-token\n'
        '#1 caller (file:///C:/Users/private-user/caller.dart:3:4)',
      ),
    );
    final output = messages.join('\n');
    expect(output, contains('PlatformException'));
    expect(output, contains('package:workforce_app/app/startup.dart:30:5'));
    expect(output, isNot(contains('private')));
  });

  testWidgets(
    'real bootstrap resets partial Supabase initialization for retry without deleting storage',
    (tester) async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final methods = <String>[];
      var storageAvailable = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        methods.add(call.method);
        if (!storageAvailable) {
          throw PlatformException(code: 'storage_unavailable');
        }
        if (call.method == 'containsKey') return false;
        return null;
      });
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
      });
      // SDK disposal uses real timers; keep this plugin-level check outside the
      // widget test's fake clock while still intercepting platform channels.
      await tester.runAsync(() async {
        await expectLater(
          initializeWorkforce(environment),
          throwsA(isA<PlatformException>()),
        );
        storageAvailable = true;
        final application = await initializeWorkforce(environment);
        expect(application, isA<WorkforceApp>());
        expect(
          methods.where((method) => method == 'containsKey').length,
          greaterThanOrEqualTo(2),
        );
        expect(methods, isNot(contains('delete')));
        expect(methods, isNot(contains('deleteAll')));
        (application as WorkforceApp).session.dispose();
        await Supabase.instance.dispose();
      });
    },
  );
}
