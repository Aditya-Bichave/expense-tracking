import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_logger/simple_logger.dart';
import 'package:expense_tracker/core/utils/logger.dart';

class SecureStorageService {
  final FlutterSecureStorage _storage;
  final SimpleLogger _logger;

  static const _hiveKeyKey = 'hive_encryption_key';
  static const _appPinKey = 'app_pin';
  static const _biometricEnabledKey = 'biometric_enabled';
  static const _failedPinAttemptsKey = 'failed_pin_attempts';
  static const _pinLockedUntilKey = 'pin_locked_until';

  // Enforce secure options by default
  SecureStorageService({FlutterSecureStorage? storage, SimpleLogger? logger})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          ),
      _logger = logger ?? log;

  Future<List<int>> getHiveKey() async {
    String? keyString;
    try {
      keyString = await _storage.read(key: _hiveKeyKey);
    } on PlatformException catch (e, s) {
      _logger.severe("Failed to read Hive key from secure storage: $e\n$s");
      // If we can't read the key due to platform error (e.g. keystore corrupted),
      // we treat it as corruption so the app can prompt for reset.
      throw HiveKeyCorruptionException(
        "Secure Storage Error: ${e.message ?? 'Unknown'} (Code: ${e.code})",
      );
    } catch (e, s) {
      _logger.severe("Unexpected error reading Hive key: $e\n$s");
      throw HiveKeyCorruptionException("Unexpected Storage Error: $e");
    }

    if (keyString == null) {
      return _generateAndSaveKey();
    } else {
      try {
        return base64Url.decode(keyString);
      } on FormatException catch (_, s) {
        try {
          // Neither the key nor the exception goes in the log: a
          // FormatException prints the text it failed to parse.
          _logger.severe('Hive encryption key corrupted.\n$s');
        } catch (_) {
          // Ignore logging errors to ensure we throw the correct exception
        }
        // CRITICAL: Do NOT regenerate the key automatically.
        // Doing so would render all existing encrypted data unreadable.
        // We throw an error so the app can handle it (e.g. prompt for restore/reset).
        throw HiveKeyCorruptionException(
          'Hive encryption key is corrupted and cannot be decoded.',
        );
      } catch (e, s) {
        _logger.severe('Unexpected error decoding Hive key: $e\n$s');
        throw HiveKeyCorruptionException(
          'Unexpected error decoding Hive key: $e',
        );
      }
    }
  }

  Future<List<int>> _generateAndSaveKey() async {
    final key = Hive.generateSecureKey();
    await _storage.write(key: _hiveKeyKey, value: base64UrlEncode(key));
    return key;
  }

  Future<void> savePin(String pin) async {
    await _storage.write(key: _appPinKey, value: pin);
  }

  Future<String?> getPin() async {
    return await _storage.read(key: _appPinKey);
  }

  Future<void> deletePin() async {
    await _storage.delete(key: _appPinKey);
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _storage.write(key: _biometricEnabledKey, value: enabled.toString());
  }

  Future<bool> isBiometricEnabled() async {
    final val = await _storage.read(key: _biometricEnabledKey);
    return val == 'true';
  }

  /// Number of wrong PINs entered since the last successful unlock. Persisted,
  /// so restarting the app does not reset the lockout.
  Future<int> getFailedPinAttempts() async =>
      int.tryParse(await _storage.read(key: _failedPinAttemptsKey) ?? '') ?? 0;

  Future<DateTime?> getPinLockedUntil() async {
    final millis = int.tryParse(
      await _storage.read(key: _pinLockedUntilKey) ?? '',
    );
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> savePinFailure(int attempts, DateTime? lockedUntil) async {
    await _storage.write(key: _failedPinAttemptsKey, value: '$attempts');
    if (lockedUntil != null) {
      await _storage.write(
        key: _pinLockedUntilKey,
        value: '${lockedUntil.millisecondsSinceEpoch}',
      );
    }
  }

  Future<void> clearPinFailures() async {
    await _storage.delete(key: _failedPinAttemptsKey);
    await _storage.delete(key: _pinLockedUntilKey);
  }

  /// Removes everything tied to the signed-in user.
  ///
  /// Keeps the Hive encryption key: the boxes stay open and encrypted with it
  /// after logout, so deleting it would make anything written afterwards
  /// unreadable on the next launch.
  Future<void> clearUserCredentials() async {
    await deletePin();
    await _storage.delete(key: _biometricEnabledKey);
    await clearPinFailures();
  }

  /// Also deletes the Hive encryption key. Only for a full app reset, which
  /// deletes the database files too.
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}

class HiveKeyCorruptionException implements Exception {
  final String message;
  HiveKeyCorruptionException(this.message);
  @override
  String toString() => 'HiveKeyCorruptionException: $message';
}
