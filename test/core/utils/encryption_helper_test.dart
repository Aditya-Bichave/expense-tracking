import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:expense_tracker/core/utils/encryption_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EncryptionHelper', () {
    const password = 'super_secret_password';
    const plainText = 'This is a secret message!';

    // The real iteration count is slow on purpose; one test below covers it.
    Map<String, dynamic> encryptFast(String text, String password) =>
        EncryptionHelper.encryptString(text, password, iterations: 10);

    test('encryptString returns valid map keys', () {
      final result = encryptFast(plainText, password);
      expect(result.keys, containsAll(['salt', 'iv', 'cipher', 'mac']));
      expect(result['salt'], isNotEmpty);
      expect(result['iv'], isNotEmpty);
      expect(result['cipher'], isNotEmpty);
      expect(result['mac'], isNotEmpty);
    });

    test(
      'encryptString produces different outputs for same input (random salt/iv)',
      () {
        final result1 = encryptFast(plainText, password);
        final result2 = encryptFast(plainText, password);

        expect(result1['cipher'], isNot(equals(result2['cipher'])));
        expect(result1['iv'], isNot(equals(result2['iv'])));
        expect(result1['salt'], isNot(equals(result2['salt'])));
      },
    );

    test('decryptString decrypts correctly', () {
      final encrypted = encryptFast(plainText, password);
      final decrypted = EncryptionHelper.decryptString(encrypted, password);
      expect(decrypted, plainText);
    });

    test('decryptString throws on wrong password', () {
      final encrypted = encryptFast(plainText, password);

      expect(
        () => EncryptionHelper.decryptString(encrypted, 'wrong_password'),
        throwsA(anyOf(isA<FormatException>(), isA<ArgumentError>())),
      );
    });

    test('decryptString throws on tampered cipher', () {
      final encrypted = encryptFast(plainText, password);
      // Tamper with cipher
      final tampered = Map<String, dynamic>.from(encrypted);
      tampered['cipher'] = 'AAAA${(tampered['cipher'] as String).substring(4)}';

      // Depending on implementation, this might throw Mac validation error or padding error
      expect(
        () => EncryptionHelper.decryptString(tampered, password),
        throwsA(isA<Exception>()),
      );
    });

    test('uses a strong iteration count by default', () {
      final encrypted = EncryptionHelper.encryptString(plainText, password);
      expect(encrypted['v'], 2);
      expect(encrypted['iterations'], greaterThanOrEqualTo(210000));
      expect(EncryptionHelper.decryptString(encrypted, password), plainText);
    });

    test('rejects a payload whose MAC was removed or changed', () {
      final encrypted = encryptFast(plainText, password);
      expect(
        () => EncryptionHelper.decryptString(
          {...encrypted}..remove('mac'),
          password,
        ),
        throwsA(anything),
      );
      expect(
        () => EncryptionHelper.decryptString({
          ...encrypted,
          'iv': encryptFast(plainText, password)['iv'],
        }, password),
        throwsFormatException,
      );
    });

    test('refuses an iteration count meant to hang the app', () {
      expect(
        () => EncryptionHelper.decryptString({
          ...encryptFast(plainText, password),
          'iterations': 1 << 40,
        }, password),
        throwsFormatException,
      );
    });

    test('still opens backups written before format 2', () {
      // Built exactly as the old version of the app did.
      final salt = List<int>.generate(16, (i) => i);
      final key = encrypt.Key(
        Uint8List.fromList(sha256.convert(utf8.encode(password) + salt).bytes),
      );
      final iv = encrypt.IV(Uint8List.fromList(List.filled(16, 7)));
      final legacy = {
        'salt': base64Encode(salt),
        'iv': iv.base64,
        'cipher': encrypt.Encrypter(
          encrypt.AES(key),
        ).encrypt(plainText, iv: iv).base64,
        'mac': base64Encode(
          Hmac(sha256, key.bytes).convert(utf8.encode(plainText)).bytes,
        ),
      };
      expect(EncryptionHelper.decryptString(legacy, password), plainText);
    });
  });
}
