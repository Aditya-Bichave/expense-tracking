import 'package:expense_tracker/core/services/secure_storage_service.dart';

sealed class PinResult {
  const PinResult();
}

class PinAccepted extends PinResult {
  const PinAccepted();
}

class PinRejected extends PinResult {
  const PinRejected();
}

/// Too many wrong PINs; no PIN is checked before [until].
class PinLockedOut extends PinResult {
  final DateTime until;
  const PinLockedOut(this.until);
}

/// No PIN is stored, so the user cannot unlock with one.
class PinMissing extends PinResult {
  const PinMissing();
}

/// Checks the app-lock PIN and slows down guessing.
///
/// A four-digit PIN has only 10,000 values. After [freeAttempts] wrong tries
/// each further one costs a growing wait, kept in secure storage so that
/// restarting the app does not clear it.
class PinGuard {
  static const freeAttempts = 5;
  static const _delays = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
  ];

  final SecureStorageService _storage;
  final DateTime Function() _now;

  PinGuard(this._storage, {DateTime Function() now = DateTime.now})
    : _now = now;

  Future<PinResult> verify(String pin) async {
    final savedPin = await _storage.getPin();
    if (savedPin == null) return const PinMissing();

    final lockedUntil = await _storage.getPinLockedUntil();
    if (lockedUntil != null && _now().isBefore(lockedUntil)) {
      return PinLockedOut(lockedUntil);
    }

    if (pin == savedPin) {
      await _storage.clearPinFailures();
      return const PinAccepted();
    }

    final attempts = await _storage.getFailedPinAttempts() + 1;
    if (attempts < freeAttempts) {
      await _storage.savePinFailure(attempts, null);
      return const PinRejected();
    }
    final step = (attempts - freeAttempts).clamp(0, _delays.length - 1);
    final until = _now().add(_delays[step]);
    await _storage.savePinFailure(attempts, until);
    return PinLockedOut(until);
  }
}
