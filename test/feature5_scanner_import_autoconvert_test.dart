import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/services/code_scanner_service.dart';
import 'package:stowslip/services/media_import_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';
import 'package:stowslip/widgets/emergency_slip_card.dart';

class _FakeMediaImporter implements MediaImportService {
  _FakeMediaImporter(this.handler);

  final MediaImportResult Function(CardImportSource source) handler;
  final List<CardImportSource> invokedSources = [];

  @override
  Future<MediaImportResult> importAndDecode(CardImportSource source) async {
    invokedSources.add(source);
    return handler(source);
  }
}

void main() {
  group('CodeScannerService (Symbology Detection & Dual Auto-Convert)', () {
    test('detects EAN-13, UPC-A, and Code 128 symbologies accurately', () {
      expect(
        CodeScannerService.detectRetailBarcodeType('4006381333931'),
        RetailBarcodeType.ean13,
      );
      expect(
        CodeScannerService.detectRetailBarcodeType('036000291452'),
        RetailBarcodeType.upcA,
      );
      expect(
        CodeScannerService.detectRetailBarcodeType('GIFT-CARD-990011'),
        RetailBarcodeType.code128,
      );
    });

    test('auto-converts typed barcode into both QR payload and 1D barcode', () {
      final dual = CodeScannerService.autoConvertTypedBarcode(
        typedBarcode: '9312345678901',
        preferredType: RetailBarcodeType.code128,
      );
      expect(dual.qrPayload, '9312345678901');
      expect(dual.barcodeData, '9312345678901');
      expect(dual.barcodeType, RetailBarcodeType.code128);
    });

    test('ScannedCodeResult mirrors 1D gift card barcode into both QR and 1D', () {
      const scanned = ScannedCodeResult(
        rawValue: '4006381333931',
        isQrCode: false,
        detectedBarcodeType: RetailBarcodeType.ean13,
        sourceLabel: 'Live Camera Scan',
      );
      final dual = scanned.toDualPayload();
      expect(dual.qrPayload, '4006381333931');
      expect(dual.barcodeData, '4006381333931');
      expect(dual.barcodeType, RetailBarcodeType.ean13);
    });
  });

  group('Feature 5 UI: Live Scan, Multi-Source Import & Typed Auto-Convert', () {
    testWidgets('Live Camera Scan populates both QR code and 1D barcode with numbers below',
        (tester) async {
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          liveScanner: (_) async => const ScannedCodeResult(
            rawValue: '4006381333931',
            isQrCode: false,
            detectedBarcodeType: RetailBarcodeType.ean13,
            sourceLabel: 'Live Camera Scan',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('scan_live_camera_button')),
      );
      await tester.tap(find.byKey(const Key('scan_live_camera_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Converted 1D barcode from Live Camera Scan into your digital emergency slip.'),
        findsOneWidget,
      );
      expect(find.byKey(EmergencySlipCard.qrCodeKey), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.barcodeKey), findsOneWidget);
      expect(find.text('4006 3813 3393 1'), findsOneWidget);
    });

    testWidgets('imports card images from Camera Photo, Photos Album, Documents, and Google Drive',
        (tester) async {
      final importer = _FakeMediaImporter((source) {
        if (source == CardImportSource.googleDrive) {
          return const MediaImportResult(
            status: MediaImportStatus.imported,
            message: 'Converted 1D barcode from Google Drive into your digital emergency slip.',
            scannedCode: ScannedCodeResult(
              rawValue: '880011223344',
              isQrCode: false,
              detectedBarcodeType: RetailBarcodeType.code128,
              sourceLabel: 'Google Drive',
            ),
          );
        }
        return MediaImportResult(
          status: MediaImportStatus.noCodeFound,
          message: 'No readable QR code or 1D retail barcode was detected in the image from ${source.label}.',
        );
      });

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          mediaImporter: importer,
          isDesktopOverride: false,
        ),
      );
      await tester.pumpAndSettle();

      // Test Photos Album no-code-found banner
      await tester.ensureVisible(
        find.byKey(const Key('import_photos_album_button')),
      );
      await tester.tap(find.byKey(const Key('import_photos_album_button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No readable QR code or 1D retail barcode'),
        findsOneWidget,
      );

      // Test Documents / Files invocation
      await tester.ensureVisible(
        find.byKey(const Key('import_documents_button')),
      );
      await tester.tap(find.byKey(const Key('import_documents_button')));
      await tester.pumpAndSettle();

      // Test Camera Photo invocation
      await tester.ensureVisible(
        find.byKey(const Key('import_camera_photo_button')),
      );
      await tester.tap(find.byKey(const Key('import_camera_photo_button')));
      await tester.pumpAndSettle();

      // Test Google Drive successful conversion
      await tester.ensureVisible(
        find.byKey(const Key('import_google_drive_button')),
      );
      await tester.tap(find.byKey(const Key('import_google_drive_button')));
      await tester.pumpAndSettle();

      expect(importer.invokedSources, [
        CardImportSource.photosAlbum,
        CardImportSource.deviceDocuments,
        CardImportSource.cameraPhoto,
        CardImportSource.googleDrive,
      ]);
      expect(find.text('8800 1122 3344'), findsOneWidget);
    });

    testWidgets('typing a barcode number auto-converts to both QR code and 1D barcode',
        (tester) async {
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('barcode_data_input')));
      await tester.enterText(
        find.byKey(const Key('barcode_data_input')),
        '775544332211',
      );
      await tester.pumpAndSettle();

      // Verify QR payload field was auto-synced to match the typed barcode
      final qrField = tester.widget<TextField>(
        find.byKey(const Key('qr_payload_input')),
      );
      expect(qrField.controller?.text, '775544332211');
      expect(find.text('7755 4433 2211'), findsOneWidget);
    });
  });
}
