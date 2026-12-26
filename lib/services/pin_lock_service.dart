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

    final salt = base64Decode(storedRecord.saltBase64);
    final expected = base64Decode(storedRecord.hashBase64);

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
