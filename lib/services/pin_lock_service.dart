import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// Immutable salted PBKDF2-HMAC-SHA256 digest of a user's optional 4-digit PIN.
///
/// The raw 4-digit PIN is never stored on disk; only the random 16-byte salt
/// and derived 32-byte digest are persisted inside OS Keychain / Keystore.
class PinHashRecord {
  const PinHashRecord({
    required this.saltBase64,
    required this.hashBase64,
    required this.iterations,
  });

  final String saltBase64;
  final String hashBase64;
  final int iterations;

  Map<String, dynamic> toJson() => {
        'salt': saltBase64,
        'hash': hashBase64,
        'iterations': iterations,
      };

  factory PinHashRecord.fromJson(Map<String, dynamic> json) {
    return PinHashRecord(
      saltBase64: (json['salt'] as String?) ?? '',
      hashBase64: (json['hash'] as String?) ?? '',
      iterations: (json['iterations'] as num?)?.toInt() ?? 100000,
    );
  }
}

/// Pure-Dart 4-digit optional PIN validation, PBKDF2 hashing, and constant-time
/// verification service.
class PinLockService {
  static const int defaultIterations = 100000;
  static final RegExp _fourDigitPattern = RegExp(r'^\d{4}$');

  /// Returns true only when [pin] consists of exactly 4 ASCII digits (`0-9`).
  static bool isValidFourDigitPin(String pin) => _fourDigitPattern.hasMatch(pin);

  /// Derives a salted PBKDF2-HMAC-SHA256 hash record for a valid 4-digit PIN.
  static Future<PinHashRecord> hashPin(
    String pin, {
    int iterations = defaultIterations,
  }) async {
    if (!isValidFourDigitPin(pin)) {
      throw const FormatException('PIN must be exactly 4 numeric digits.');
    }
    final rng = Random.secure();
    final salt = List<int>.generate(16, (_) => rng.nextInt(256));
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final secretKey = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    final derivedBytes = await secretKey.extractBytes();
    return PinHashRecord(
      saltBase64: base64Encode(salt),
      hashBase64: base64Encode(derivedBytes),
      iterations: iterations,
    );
  }

  /// Verifies [candidatePin] against [storedRecord] using constant-time byte
  /// comparison to prevent timing side channels.
  static Future<bool> verifyPin({
    required String candidatePin,
    required PinHashRecord storedRecord,
  }) async {
    if (!isValidFourDigitPin(candidatePin)) return false;
    if (storedRecord.saltBase64.isEmpty || storedRecord.hashBase64.isEmpty) {
      return false;
    }
    if (storedRecord.iterations < 1) return false;

    final List<int> salt;
    final List<int> expected;
    try {
      salt = base64Decode(storedRecord.saltBase64);
      expected = base64Decode(storedRecord.hashBase64);
    } on FormatException {
      // A corrupted record must fail closed, never crash the unlock flow.
      return false;
    }
    if (expected.isEmpty) return false;

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: storedRecord.iterations,
      bits: expected.length * 8,
    );
    final secretKey = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(candidatePin)),
      nonce: salt,
    );
    final actual = await secretKey.extractBytes();
    return _constantTimeEquals(actual, expected);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// Persisted count of consecutive wrong PIN entries plus the lockout deadline.
class PinAttemptState {
  const PinAttemptState({this.failedAttempts = 0, this.lockedUntil});

  static const PinAttemptState none = PinAttemptState();

  final int failedAttempts;
  final DateTime? lockedUntil;

  Map<String, dynamic> toJson() => {
    'failed': failedAttempts,
    'lockedUntil': lockedUntil?.toUtc().toIso8601String(),
  };

  factory PinAttemptState.fromJson(Map<String, dynamic> json) {
    final failed = (json['failed'] as num?)?.toInt() ?? 0;
    return PinAttemptState(
      failedAttempts: failed < 0 ? 0 : failed,
      lockedUntil: DateTime.tryParse((json['lockedUntil'] as String?) ?? ''),
    );
  }
}

/// Escalating lockout for the 4-digit PIN. A 4-digit PIN has only 10,000
/// values, so without throttling it can be guessed by hand in minutes.
///
/// The first [freeAttempts] wrong entries carry no delay. Each further wrong
/// entry locks PIN entry for 30 s, 60 s, 2 min ... capped at [maxLockout].
class PinAttemptLimiter {
  static const int freeAttempts = 4;
  static const Duration baseLockout = Duration(seconds: 30);
  static const Duration maxLockout = Duration(hours: 1);

  static Duration lockoutFor(int failedAttempts) {
    if (failedAttempts <= freeAttempts) return Duration.zero;
    final exponent = failedAttempts - freeAttempts - 1;
    if (exponent >= 7) return maxLockout;
    final seconds = baseLockout.inSeconds * (1 << exponent);
    return seconds >= maxLockout.inSeconds
        ? maxLockout
        : Duration(seconds: seconds);
  }

  /// Time left before another PIN attempt is allowed ([Duration.zero] if none).
  /// A deadline further away than [maxLockout] (device clock moved backwards)
  /// is treated as a full [maxLockout] rather than trusted or discarded.
  static Duration remainingLockout(PinAttemptState state, DateTime now) {
    final until = state.lockedUntil;
    if (until == null) return Duration.zero;
    final remaining = until.difference(now);
    if (remaining <= Duration.zero) return Duration.zero;
    return remaining > maxLockout ? maxLockout : remaining;
  }

  static PinAttemptState registerFailure(PinAttemptState state, DateTime now) {
    final failed = state.failedAttempts + 1;
    final lockout = lockoutFor(failed);
    return PinAttemptState(
      failedAttempts: failed,
      lockedUntil: lockout == Duration.zero ? null : now.add(lockout),
    );
  }

  static String describe(Duration remaining) {
    final seconds =
        remaining.inSeconds + (remaining.inMilliseconds % 1000 == 0 ? 0 : 1);
    if (seconds < 60) return '$seconds seconds';
    final minutes = (seconds / 60).ceil();
    return minutes == 1 ? '1 minute' : '$minutes minutes';
  }
}
