import 'package:expense_tracker/core/auth/pin_guard.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SecureStorageService storage;
  late DateTime now;

  // A new guard each time, as after an app restart.
  Future<PinResult> enter(String pin) =>
      PinGuard(storage, now: () => now).verify(pin);

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureStorageService(storage: const FlutterSecureStorage());
    await storage.savePin('1234');
    now = DateTime(2026, 1, 1, 12);
  });

  test('accepts the right PIN and rejects a wrong one', () async {
    expect(await enter('0000'), isA<PinRejected>());
    expect(await enter('1234'), isA<PinAccepted>());
  });

  test('reports a missing PIN', () async {
    await storage.deletePin();
    expect(await enter('1234'), isA<PinMissing>());
  });

  test('locks out after five wrong PINs, even for the right one', () async {
    for (var i = 0; i < 4; i++) {
      expect(await enter('0000'), isA<PinRejected>());
    }
    final result = await enter('0000');
    expect(
      result,
      isA<PinLockedOut>().having(
        (r) => r.until,
        'until',
        now.add(const Duration(seconds: 30)),
      ),
    );
    expect(await enter('1234'), isA<PinLockedOut>());

    now = now.add(const Duration(seconds: 31));
    expect(await enter('1234'), isA<PinAccepted>());
  });

  test('each further wrong PIN costs a longer wait, up to an hour', () async {
    final waits = <Duration>[];
    for (var i = 0; i < 12; i++) {
      final result = await enter('0000');
      if (result is PinLockedOut) {
        waits.add(result.until.difference(now));
        now = result.until;
      }
    }
    expect(waits.take(5), const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(hours: 1),
    ]);
    expect(waits.last, const Duration(hours: 1));
  });

  test('a correct PIN resets the count', () async {
    for (var i = 0; i < 4; i++) {
      await enter('0000');
    }
    await enter('1234');
    expect(await enter('0000'), isA<PinRejected>());
  });

  test('logging out keeps the database key and clears the lock', () async {
    final key = await storage.getHiveKey();
    await storage.setBiometricEnabled(true);

    await storage.clearUserCredentials();

    expect(await storage.getHiveKey(), key);
    expect(await storage.getPin(), isNull);
    expect(await storage.isBiometricEnabled(), isFalse);
  });
}
