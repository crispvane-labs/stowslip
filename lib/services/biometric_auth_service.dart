import 'package:local_auth/local_auth.dart';

enum BiometricAuthStatus { authenticated, cancelledOrFailed, unavailable }

class BiometricAuthResult {
  const BiometricAuthResult({required this.status, this.message});

  final BiometricAuthStatus status;
  final String? message;
}

/// Abstract biometric gate so production uses iOS Face ID / Touch ID and
/// Android BiometricPrompt while unit/widget tests verify lock/unlock states
/// deterministically.
abstract class BiometricAuthService {
  Future<bool> isBiometricOrDeviceAuthSupported();

  Future<BiometricAuthResult> authenticate({required String reason});
}

class LocalBiometricAuthService implements BiometricAuthService {
  LocalBiometricAuthService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isBiometricOrDeviceAuthSupported() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    try {
      final supported = await isBiometricOrDeviceAuthSupported();
      if (!supported) {
        return const BiometricAuthResult(
          status: BiometricAuthStatus.unavailable,
          message:
              'Biometric or device screen-lock authentication is not set up on '
              'this device. Enable Face ID, Touch ID, or a device passcode in '
              'system Settings.',
        );
      }

      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      if (ok) {
        return const BiometricAuthResult(
          status: BiometricAuthStatus.authenticated,
          message: 'Vault unlocked.',
        );
      }
      return const BiometricAuthResult(
        status: BiometricAuthStatus.cancelledOrFailed,
        message: 'Authentication was cancelled or did not match.',
      );
    } on LocalAuthException catch (e) {
      return BiometricAuthResult(
        status: BiometricAuthStatus.cancelledOrFailed,
        message: 'Biometric authentication failed (${e.code.name}).',
      );
    } catch (_) {
      return const BiometricAuthResult(
        status: BiometricAuthStatus.unavailable,
        message: 'Unable to invoke device biometric authentication.',
      );
    }
  }
}
