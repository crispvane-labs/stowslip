import 'package:mobile_scanner/mobile_scanner.dart' as ms;
import '../models/emergency_slip.dart';

/// Result of decoding a physical gift card barcode or printed QR code via live
/// camera scan or imported photo/document.
class ScannedCodeResult {
  const ScannedCodeResult({
    required this.rawValue,
    required this.isQrCode,
    this.detectedBarcodeType,
    this.sourceLabel = 'Scanner',
  });

  final String rawValue;
  final bool isQrCode;
  final RetailBarcodeType? detectedBarcodeType;
  final String sourceLabel;

  /// Converts a scanned/typed code into paired QR + 1D barcode values so users
  /// always get both scannable formats when possible.
  DualCodePayload toDualPayload() {
    final cleaned = rawValue.trim();
    if (isQrCode) {
      // If a QR code also happens to be a valid retail barcode string (e.g.,
      // short alphanumeric gift card ID), keep it as QR payload; only mirror
      // into 1D barcode when short & valid for Code 128 without newlines.
      final canMirrorAs1d =
          cleaned.length <= 48 &&
          !cleaned.contains('\n') &&
          !cleaned.contains('\r') &&
          RetailBarcodeType.code128.toBarcode().isValid(cleaned);
      return DualCodePayload(
        qrPayload: cleaned,
        barcodeData: canMirrorAs1d ? cleaned : '',
        barcodeType: canMirrorAs1d
            ? CodeScannerService.detectRetailBarcodeType(cleaned)
            : RetailBarcodeType.code128,
      );
    }

    // Physical 1D gift-card barcode -> auto-populate BOTH QR code & 1D barcode.
    final resolvedType =
        detectedBarcodeType ?? CodeScannerService.detectRetailBarcodeType(cleaned);
    return DualCodePayload(
      qrPayload: cleaned,
      barcodeData: cleaned,
      barcodeType: resolvedType,
    );
  }
}

/// Paired QR payload + 1D barcode payload produced by scanning or typed
/// barcode auto-conversion.
class DualCodePayload {
  const DualCodePayload({
    required this.qrPayload,
    required this.barcodeData,
    required this.barcodeType,
  });

  final String qrPayload;
  final String barcodeData;
  final RetailBarcodeType barcodeType;
}

/// Pure-Dart helpers for retail 1D barcode symbology detection, typed barcode
/// auto-conversion to both QR code and 1D barcode, and on-device image decoding.
class CodeScannerService {
  /// Infers the best matching [RetailBarcodeType] from a barcode string (and
  /// optional [ms.BarcodeFormat] returned by `mobile_scanner`).
  static RetailBarcodeType detectRetailBarcodeType(
    String rawValue, {
    ms.BarcodeFormat? format,
  }) {
    if (format != null) {
      switch (format) {
        case ms.BarcodeFormat.ean13:
          return RetailBarcodeType.ean13;
        case ms.BarcodeFormat.upcA:
          return RetailBarcodeType.upcA;
        case ms.BarcodeFormat.itf2of5:
        case ms.BarcodeFormat.itf2of5WithChecksum:
        case ms.BarcodeFormat.itf14:
          return RetailBarcodeType.itf;
        case ms.BarcodeFormat.code39:
          return RetailBarcodeType.code39;
        case ms.BarcodeFormat.code128:
          return RetailBarcodeType.code128;
        default:
          break;
      }
    }

    final cleaned = rawValue.trim();
    if (cleaned.isEmpty) return RetailBarcodeType.code128;

    final digitsOnly = RegExp(r'^\d+$').hasMatch(cleaned);
    if (digitsOnly) {
      if (cleaned.length == 13 &&
          RetailBarcodeType.ean13.toBarcode().isValid(cleaned)) {
        return RetailBarcodeType.ean13;
      }
      if (cleaned.length == 12 &&
          RetailBarcodeType.upcA.toBarcode().isValid(cleaned)) {
        return RetailBarcodeType.upcA;
      }
    }
    return RetailBarcodeType.code128;
  }

  /// Auto-converts a user-typed barcode number into BOTH a QR code payload and
  /// a 1D retail barcode (preserving the user's chosen [preferredType] when
  /// valid, or falling back to an automatically detected symbology).
  static DualCodePayload autoConvertTypedBarcode({
    required String typedBarcode,
    required RetailBarcodeType preferredType,
  }) {
    final cleaned = typedBarcode.trim();
    if (cleaned.isEmpty) {
      return DualCodePayload(
        qrPayload: '',
        barcodeData: '',
        barcodeType: preferredType,
      );
    }

    final resolvedType = preferredType.toBarcode().isValid(cleaned)
        ? preferredType
        : detectRetailBarcodeType(cleaned);

    return DualCodePayload(
      qrPayload: cleaned,
      barcodeData: cleaned,
      barcodeType: resolvedType,
    );
  }

  /// Converts a `mobile_scanner` [ms.BarcodeCapture] into a [ScannedCodeResult].
  static ScannedCodeResult? fromCapture(
    ms.BarcodeCapture? capture, {
    required String sourceLabel,
  }) {
    if (capture == null || capture.barcodes.isEmpty) return null;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      final isQr =
          barcode.format == ms.BarcodeFormat.qrCode ||
          barcode.format == ms.BarcodeFormat.microQrCode;
      return ScannedCodeResult(
        rawValue: raw,
        isQrCode: isQr,
        detectedBarcodeType: isQr
            ? null
            : detectRetailBarcodeType(raw, format: barcode.format),
        sourceLabel: sourceLabel,
      );
    }
    return null;
  }

  /// Decodes a QR code or 1D barcode from a local image file completely
  /// on-device using `mobile_scanner`.
  static Future<ScannedCodeResult?> decodeImageFile(
    String filePath, {
    required String sourceLabel,
  }) async {
    final controller = ms.MobileScannerController(autoStart: false);
    try {
      final capture = await controller.analyzeImage(
        filePath,
        formats: const [
          ms.BarcodeFormat.qrCode,
          ms.BarcodeFormat.code128,
          ms.BarcodeFormat.ean13,
          ms.BarcodeFormat.upcA,
          ms.BarcodeFormat.itf2of5,
          ms.BarcodeFormat.itf14,
          ms.BarcodeFormat.code39,
        ],
      );
      return fromCapture(capture, sourceLabel: sourceLabel);
    } finally {
      await controller.dispose();
    }
  }
}
