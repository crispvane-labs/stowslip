import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Mode for [CameraScannerScreen]:
/// - [liveScan]: continuous live camera/webcam detection (auto-converts on scan).
/// - [takePhoto]: laptop webcam preview where the user holds a physical QR paper
///   or gift card barcode in front of the webcam and clicks to snap & convert.
enum CameraCaptureMode {
  liveScan('Live Camera Scan'),
  takePhoto('Take Card Photo');

  const CameraCaptureMode(this.label);
  final String label;
}

/// Platform helper for routing desktop/laptop (macOS, Windows, Linux) webcam
/// workflows cleanly without affecting mobile iOS/Android camera flows.
class DesktopWebcamService {
  /// Returns true when running on a desktop/laptop OS (macOS, Windows, Linux).
  static bool isDesktopLaptop({bool? override}) {
    if (override != null) return override;
    if (kIsWeb) return false;
    return Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  }
}
