// Regression tests for the vault create/reopen cycle — the exact thing
// that made the app feel like it "can't log in" and like "any password
// unlocks": a vault written by createVault() must reopen with the same
// password through unlock(), and must NOT reopen with any other one.
//
// Runs the real VaultProvider, real PBKDF2/AES-GCM and real file I/O;
// only path_provider is mocked, so this executes on the host instead of
// needing a device.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mithrad/vault/providers/vault_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('mithrad_vault_cycle_');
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

  test('a created vault reopens with the same password and rejects a wrong one',
      () async {
    const password = 'CorrectHorse123';

    final writer = VaultProvider();
    await writer.createVault(password);

    final file = File('${tempDir.path}/vaults/default.vault.json');
    expect(file.existsSync(), isTrue, reason: 'createVault must write the file');
    expect(await writer.vaultFileExists(), isTrue);

    // A brand-new provider == what happens after an app restart.
    final reader = VaultProvider();
    expect(await reader.unlock(password), isTrue,
        reason: 'the password used at setup must always reopen the vault');
    expect(reader.isUnlocked, isTrue);

    final intruder = VaultProvider();
    expect(await intruder.unlock('definitely-not-the-password'), isFalse,
        reason: 'a wrong password must never open a real vault');
    expect(intruder.isUnlocked, isFalse);
  });

  test('an unreadable vault file is reported as unreadable, not a wrong password',
      () async {
    final dir = Directory('${tempDir.path}/vaults');
    await dir.create(recursive: true);
    await File('${dir.path}/default.vault.json')
        .writeAsBytes([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);

    final vault = VaultProvider();
    expect(await vault.unlock('anything-at-all'), isFalse);
    expect(vault.error, contains('damaged'),
        reason: 'the login screen must be able to tell the user to reset');
  });

  test('factoryReset deletes the vault so a new one can be created', () async {
    final vault = VaultProvider();
    await vault.createVault('FirstVaultPass1');
    expect(await vault.vaultFileExists(), isTrue);

    await vault.factoryReset();

    expect(await vault.vaultFileExists(), isFalse,
        reason: 'factory reset must remove the vault file itself');
    expect(vault.hasVault, isFalse);
    expect(File('${tempDir.path}/vaults').existsSync(), isFalse);

    // And the app can start over with a completely different password.
    await vault.createVault('SecondVaultPass2');
    final reopened = VaultProvider();
    expect(await reopened.unlock('SecondVaultPass2'), isTrue);
    final oldPassword = VaultProvider();
    expect(await oldPassword.unlock('FirstVaultPass1'), isFalse);
  });
}
