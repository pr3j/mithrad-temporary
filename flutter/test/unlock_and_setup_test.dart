// Regression tests for the two complaints that made the app feel broken:
//
//  1. "any password unlocks, then a black screen" — a wrong password used
//     to hide the whole UI behind PanicHideOverlay, so a typo looked like
//     a successful unlock into a blank app. It must now stay on the login
//     screen and say "Invalid password."
//  2. "can't create a new vault" — the create button must explain *why*
//     it's unavailable instead of silently doing nothing.
//
// These use the real widgets; VaultProvider fails closed here because no
// vault file exists (path_provider is unavailable in the test binding),
// which is exactly the "wrong password" result the screen has to render.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mithrad/panic/panic_controller.dart';
import 'package:mithrad/panic/panic_overlay.dart';
import 'package:mithrad/providers/auth/auth_provider.dart';
import 'package:mithrad/providers/config_provider.dart';
import 'package:mithrad/screens/setup/setup_screen.dart';
import 'package:mithrad/screens/unlock/unlock_screen.dart';
import 'package:mithrad/vault/providers/vault_provider.dart';

Widget _wrap(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider()..initialize()),
      ChangeNotifierProvider(create: (_) => VaultProvider()),
      ChangeNotifierProvider(create: (_) => AppConfig()),
      ChangeNotifierProvider(create: (_) => PanicHideController()),
    ],
    child: MaterialApp(
      builder: (context, child) => PanicHideOverlay(child: child ?? const SizedBox()),
      home: child,
    ),
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    // An empty documents directory: no vault file, so every unlock attempt
    // fails exactly the way a wrong password does.
    tempDir = await Directory.systemTemp.createTemp('mithrad_unlock_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('a wrong password shows an inline error, never a blank screen',
      (tester) async {
    await tester.pumpWidget(_wrap(const UnlockScreen()));
    await tester.pumpAndSettle();

    // The desktop app's exact failed-unlock wording.
    expect(find.text('Master password'), findsOneWidget);
    expect(find.text('Offline · Encrypted · Coercion-Resistant'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'definitely-wrong');
    // The unlock path does real file I/O, which only progresses outside
    // the fake-async clock that pumpAndSettle drives.
    await tester.runAsync(() async {
      await tester.tap(find.text('Unlock'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    expect(find.text('Invalid password.'), findsOneWidget,
        reason: 'a wrong password must be reported on the login screen');
    // Still on the login screen: the panic cover is NOT what a typo shows.
    expect(find.text('Unlock'), findsOneWidget);
  });

  testWidgets('setup will not report success without a valid password',
      (tester) async {
    await tester.pumpWidget(_wrap(const SetupScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 3'), findsOneWidget);

    // Next is disabled until both fields match and are long enough.
    final next = find.widgetWithText(ElevatedButton, 'Next');
    expect(tester.widget<ElevatedButton>(next).onPressed, isNull);

    await tester.enterText(find.byType(TextField).at(0), 'CorrectHorse123');
    await tester.enterText(find.byType(TextField).at(1), 'CorrectHorse123');
    await tester.pumpAndSettle();

    expect(tester.widget<ElevatedButton>(next).onPressed, isNotNull);

    await tester.tap(next);
    await tester.pumpAndSettle();

    // Step 2 explains the minimum up front, and Create stays disabled until
    // the sequence actually satisfies it.
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('Select at least 2 chaos actions to continue.'),
        findsOneWidget);
    final create = find.widgetWithText(ElevatedButton, 'Create Vault');
    expect(tester.widget<ElevatedButton>(create).onPressed, isNull);
  });
}
