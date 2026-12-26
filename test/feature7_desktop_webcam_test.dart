import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/services/code_scanner_service.dart';
import 'package:stowslip/services/desktop_webcam_service.dart';
import 'package:stowslip/services/media_import_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';
import 'package:stowslip/widgets/emergency_slip_card.dart';

class _TrackingMediaImporter implements MediaImportService {
  int calls = 0;

  @override
  Future<MediaImportResult> importAndDecode(CardImportSource source) async {
    calls++;
    return const MediaImportResult(
      status: MediaImportStatus.cancelled,
      message: 'Cancelled',
    );
  }
}

void main() {
  group('DesktopWebcamService (macOS / Windows Laptop Detection)', () {
    test('respects explicit desktop and mobile overrides', () {
      expect(DesktopWebcamService.isDesktopLaptop(override: true), isTrue);
      expect(DesktopWebcamService.isDesktopLaptop(override: false), isFalse);
    });
  });

  group('Feature 7 UI: macOS / Windows Laptop Webcam Scan & Photo Capture', () {
    testWidgets('shows laptop webcam guidance and routes Take Card Photo to webcam capture on desktop',
        (tester) async {
      final mobileImporter = _TrackingMediaImporter();
      var webcamPhotoCalls = 0;
      var webcamLiveScanCalls = 0;

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          mediaImporter: mobileImporter,
          isDesktopOverride: true,
          liveScanner: (_) async {
            webcamLiveScanCalls++;
            return const ScannedCodeResult(
              rawValue: '4006381333931',
              isQrCode: false,
              detectedBarcodeType: RetailBarcodeType.ean13,
              sourceLabel: 'Laptop Webcam Scan',
            );
          },
          webcamPhotoCapturer: (_) async {
            webcamPhotoCalls++;
            return const ScannedCodeResult(
              rawValue: '998877665544',
              isQrCode: false,
              detectedBarcodeType: RetailBarcodeType.code128,
              sourceLabel: 'Laptop Webcam Photo',
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Laptop webcam guidance banner is visible on desktop
      expect(find.byKey(const Key('desktop_webcam_hint')), findsOneWidget);

      // 1. Live Camera Scan via laptop webcam
      await tester.ensureVisible(
        find.byKey(const Key('scan_live_camera_button')),
      );
      await tester.tap(find.byKey(const Key('scan_live_camera_button')));
      await tester.pumpAndSettle();

      expect(webcamLiveScanCalls, 1);
      expect(find.text('4006 3813 3393 1'), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.qrCodeKey), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.barcodeKey), findsOneWidget);

      // 2. Take Card Photo via laptop webcam (does NOT fall back to mobile ImagePicker)
      await tester.ensureVisible(
        find.byKey(const Key('import_camera_photo_button')),
      );
      await tester.tap(find.byKey(const Key('import_camera_photo_button')));
      await tester.pumpAndSettle();

      expect(webcamPhotoCalls, 1);
      expect(mobileImporter.calls, 0);
      expect(find.text('9988 7766 5544'), findsOneWidget);
      expect(
        find.textContaining('Laptop Webcam Photo'),
        findsOneWidget,
      );
    });
  });
}
