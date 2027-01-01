import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;

/// Password-based encryption for backup files.
///
/// Format 2 derives its keys with PBKDF2-HMAC-SHA256 and authenticates the
/// ciphertext before decrypting it. Backups made before format 2 have no `v`
/// field and used a single SHA-256 round; they can still be read but are never
/// written.
///
/// Both methods are deliberately slow. Run them off the UI thread.
class EncryptionHelper {
  static const _formatVersion = 2;
  static const _saltLength = 16;
  static const _iterations = 210000;

  // A backup file is untrusted input: without a ceiling, a crafted iteration
  // count would hang the app.
  static const _maxIterations = 5000000;

  static Map<String, dynamic> encryptString(
    String plainText,
    String password, {
    int iterations = _iterations,
  }) {
    final salt = _randomBytes(_saltLength);
    final keys = _deriveKeys(password, salt, iterations);
    final iv = encrypt.IV(_randomBytes(16));
    final cipher = encrypt.Encrypter(
      encrypt.AES(keys.encryption),
    ).encrypt(plainText, iv: iv);
    return {
      'v': _formatVersion,
      'iterations': iterations,
      'salt': base64Encode(salt),
      'iv': iv.base64,
      'cipher': cipher.base64,
      'mac': base64Encode(_mac(keys.mac, iv.bytes, cipher.bytes)),
    };
  }

  /// Throws if [password] is wrong or [payload] was modified.
  static String decryptString(Map<String, dynamic> payload, String password) {
    final version = payload['v'];
    if (version == null) return _decryptLegacy(payload, password);
    if (version != _formatVersion) {
      throw FormatException('Unsupported backup encryption version: $version');
    }

    final iterations = payload['iterations'] as int;
    if (iterations < 1 || iterations > _maxIterations) {
      throw const FormatException('Invalid key derivation parameters');
    }
    final keys = _deriveKeys(
      password,
      base64Decode(payload['salt'] as String),
      iterations,
    );
    final iv = encrypt.IV.fromBase64(payload['iv'] as String);
    final cipher = encrypt.Encrypted.fromBase64(payload['cipher'] as String);
    final expected = _mac(keys.mac, iv.bytes, cipher.bytes);
    if (!const ListEquality<int>().equals(
      expected,
      base64Decode(payload['mac'] as String),
    )) {
      throw const FormatException('Invalid password or corrupted data');
    }
    return encrypt.Encrypter(
      encrypt.AES(keys.encryption),
    ).decrypt(cipher, iv: iv);
  }

  static String _decryptLegacy(Map<String, dynamic> payload, String password) {
    final salt = base64Decode(payload['salt'] as String);
    final keyBytes = sha256.convert(utf8.encode(password) + salt).bytes;
    final key = encrypt.Key(Uint8List.fromList(keyBytes));
    final decrypted = encrypt.Encrypter(encrypt.AES(key)).decrypt64(
      payload['cipher'] as String,
      iv: encrypt.IV.fromBase64(payload['iv'] as String),
    );
    final mac = payload['mac'] as String?;
    if (mac != null) {
      final expected = Hmac(
        sha256,
        key.bytes,
      ).convert(utf8.encode(decrypted)).bytes;
      if (!const ListEquality<int>().equals(expected, base64Decode(mac))) {
        throw const FormatException('Invalid password or corrupted data');
      }
    }
    return decrypted;
  }

  static ({encrypt.Key encryption, List<int> mac}) _deriveKeys(
    String password,
    List<int> salt,
    int iterations,
  ) {
    final master = Hmac(
      sha256,
      _pbkdf2(utf8.encode(password), salt, iterations),
    );
    List<int> expand(String purpose) =>
        master.convert(utf8.encode(purpose)).bytes;
    return (
      encryption: encrypt.Key(Uint8List.fromList(expand('encryption'))),
      mac: expand('authentication'),
    );
  }

  /// PBKDF2 (RFC 8018) for a single 32-byte block.
  static Uint8List _pbkdf2(List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = Uint8List.fromList(block);
    for (var i = 1; i < iterations; i++) {
      block = hmac.convert(block).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= block[j];
      }
    }
    return result;
  }

  static List<int> _mac(List<int> key, List<int> iv, List<int> cipher) =>
      Hmac(sha256, key).convert([...iv, ...cipher]).bytes;

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List.generate(length, (_) => random.nextInt(256)),
    );
  }
}
