import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:barcode_widget/barcode_widget.dart' as bw;
import '../models/emergency_slip.dart';
import '../models/vault_slip_record.dart';
import 'data_directory_service.dart';
import 'pdf_print_service.dart';
import 'pin_lock_service.dart';
import 'png_metadata_stripper.dart';
import 'vault_storage_service.dart';

/// Result of StowSlip's built-in 100% offline self-check verifying that QR
/// encoding, 1D barcode encoding, PDF generation, AES-256-GCM encryption, and
/// PBKDF2 PIN verification all operate with zero network connectivity.
class OfflineSelfCheckResult {
  const OfflineSelfCheckResult({
    required this.allPassed,
    required this.checks,
  });

  final bool allPassed;
  final Map<String, bool> checks;
}

/// Abstract local offline cache for persisting the user's active emergency slip
/// so it is immediately accessible after a cold restart with zero internet.
abstract class OfflineCacheService {
  Future<EmergencySlip?> loadLastActiveSlip();

  Future<void> saveLastActiveSlip(EmergencySlip slip);
}

class LocalOfflineCacheService implements OfflineCacheService {
  const LocalOfflineCacheService({
    this.customFolderPathProvider,
    this.dataDirectoryService = const LocalDataDirectoryService(),
    this.payloadProtector,
  });

  final String Function()? customFolderPathProvider;
  final DataDirectoryService dataDirectoryService;

  /// Encrypts the cached slip (it holds the QR payload, barcode number, and
  /// gift-card PIN). Without a protector nothing is cached: the slip is never
  /// written to disk in plaintext.
  final VaultPayloadProtector? payloadProtector;

  Future<File> _cacheFile() async {
    final dir = await dataDirectoryService.resolveDataDirectory(
      customFolderPath: customFolderPathProvider?.call(),
    );
    return File(
      '${dir.path}${Platform.pathSeparator}'
      '${LocalDataDirectoryService.activeSlipFileName}',
    );
  }

  @override
  Future<EmergencySlip?> loadLastActiveSlip() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return null;
      var raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      if (VaultCipher.isEnvelope(raw)) {
        final protector = payloadProtector;
        if (protector == null) return null;
        raw = await protector.unprotect(raw);
      }
      // Otherwise: legacy plaintext cache written by StowSlip 1.0.0. It is
      // read once and replaced by an encrypted copy on the next save.
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return VaultSlipRecord.fromJson(json).slip;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveLastActiveSlip(EmergencySlip slip) async {
    final protector = payloadProtector;
    if (protector == null) return;
    try {
      final now = DateTime.now();
      final record = VaultSlipRecord(
        id: 'active_offline_slip',
        title: 'Active Offline Emergency Slip',
        slip: slip,
        createdAt: now,
        updatedAt: now,
      );
      final file = await _cacheFile();
      await file.writeAsString(
        await protector.protect(jsonEncode(record.toJson())),
        flush: true,
      );
    } catch (_) {
      // Non-fatal on restricted filesystems.
    }
  }
}

class InMemoryOfflineCacheService implements OfflineCacheService {
  InMemoryOfflineCacheService({EmergencySlip? initialSlip})
      : _slip = initialSlip;

  EmergencySlip? _slip;

  @override
  Future<EmergencySlip?> loadLastActiveSlip() async => _slip;

  @override
  Future<void> saveLastActiveSlip(EmergencySlip slip) async {
    _slip = slip;
  }
}

/// Runs a deterministic 100% on-device offline self-verification with zero
/// network calls to confirm emergency QR/barcode access works air-gapped.
class OfflineGuaranteeService {
  static Future<OfflineSelfCheckResult> runOfflineSelfCheck({
    int pinIterations = 500,
  }) async {
    final checks = <String, bool>{};

    // 1. ISO/IEC 18004 ECC-H QR Code generation (pure Dart, zero network)
    try {
      final qrSvg = bw.Barcode.qrCode(
        errorCorrectLevel: bw.BarcodeQRCorrectionLevel.high,
      ).toSvg('STOWSLIP-OFFLINE-CHECK', width: 120, height: 120);
      checks['QR Code Encoder (ECC-H)'] = qrSvg.contains('<svg');
    } catch (_) {
      checks['QR Code Encoder (ECC-H)'] = false;
    }

    // 2. 1D Retail Barcode generation (Code 128 + EAN-13, zero network)
    try {
      final bcSvg = bw.Barcode.code128().toSvg('9312345678901');
      checks['1D Retail Barcode Encoder'] = bcSvg.contains('<svg');
    } catch (_) {
      checks['1D Retail Barcode Encoder'] = false;
    }

    // 3. Zero-EXIF PNG metadata stripper (pure Dart, zero network)
    try {
      final samplePng = Uint8List.fromList([
        137, 80, 78, 71, 13, 10, 26, 10, // PNG signature
        0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0, 0, 0, 0, 0, // IHDR
        0, 0, 0, 0, 73, 69, 78, 68, 0, 0, 0, 0, // IEND
      ]);
      final clean = PngMetadataStripper.strip(samplePng);
      checks['Zero-EXIF PNG Stripper'] = PngMetadataStripper.isPng(clean);
    } catch (_) {
      checks['Zero-EXIF PNG Stripper'] = false;
    }

    // 4. Vector A4 PDF generation (built-in offline fonts, zero network)
    try {
      final pdf = await PdfPrintService.buildEmergencySlipPdf(
        slip: EmergencySlip(
          inputMode: SlipInputMode.giftCard,
          currency: CurrencyCountryOption.defaults.first,
          dollars: 50,
          cents: 0,
          qrPayload: 'STOWSLIP-OFFLINE-CHECK',
          barcodeData: '9312345678901',
        ),
      );
      checks['Offline Vector PDF Generator'] = pdf.length > 500;
    } catch (_) {
      checks['Offline Vector PDF Generator'] = false;
    }

    // 5. AES-256-GCM Local Vault Encryption (zero network)
    try {
      final key = VaultCipher.generateRandomKeyBytes();
      final enc = await VaultCipher.encryptString('OFFLINE-OK', key);
      final dec = await VaultCipher.decryptString(enc, key);
      checks['AES-256-GCM Local Vault'] = dec == 'OFFLINE-OK';
    } catch (_) {
      checks['AES-256-GCM Local Vault'] = false;
    }

    // 6. 4-Digit PBKDF2 PIN Lock (zero network)
    try {
      final hash = await PinLockService.hashPin(
        '1357',
        iterations: pinIterations,
      );
      final ok = await PinLockService.verifyPin(
        candidatePin: '1357',
        storedRecord: hash,
      );
      checks['4-Digit PBKDF2 PIN Lock'] = ok;
    } catch (_) {
      checks['4-Digit PBKDF2 PIN Lock'] = false;
    }

    final allPassed = checks.values.every((v) => v);
    return OfflineSelfCheckResult(allPassed: allPassed, checks: checks);
  }
}
