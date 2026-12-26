import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/services/documents_export_service.dart';
import 'package:stowslip/services/pdf_print_service.dart';

class _FakeDocumentsExporter implements DocumentsExportService {
  _FakeDocumentsExporter({
    this.exportResult = const ExportActionResult(
      status: ExportActionStatus.success,
      message: 'Exported zero-EXIF PNG & A4 PDF to Documents/StowSlip_Exports.',
      pdfPath: '/docs/stowslip.pdf',
      pngPath: '/docs/stowslip.png',
    ),
    this.printResult = const ExportActionResult(
      status: ExportActionStatus.success,
      message: 'Sent US Letter emergency slip to printer.',
    ),
  });

  final ExportActionResult exportResult;
  final ExportActionResult printResult;

  SlipPaperSize? lastExportPaperSize;
  SlipPaperSize? lastPrintPaperSize;
  int exportCalls = 0;
  int printCalls = 0;

  @override
  Future<ExportActionResult> exportToDocuments({
    required EmergencySlip slip,
    required Uint8List zeroExifPngBytes,
    required SlipPaperSize paperSize,
  }) async {
    exportCalls++;
    lastExportPaperSize = paperSize;
    return exportResult;
  }

  @override
  Future<ExportActionResult> printEmergencySlip({
    required EmergencySlip slip,
    required SlipPaperSize paperSize,
  }) async {
    printCalls++;
    lastPrintPaperSize = paperSize;
    return printResult;
  }
}

void main() {
  group('PdfPrintService (Vector A4 & US Letter Emergency PDF)', () {
    test('builds valid PDF bytes for dual QR + 1D Barcode on A4 and US Letter',
        () async {
      final slip = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption.defaults.first,
        dollars: 100,
        cents: 50,
        qrPayload: 'STOWSLIP-EMERGENCY-QR-10050',
        barcodeData: '9312345678901',
        barcodeType: RetailBarcodeType.code128,
        expiryDate: DateTime(2028, 6, 30),
        category: EmergencyCategory.medicine,
      );

      final a4Bytes = await PdfPrintService.buildEmergencySlipPdf(
        slip: slip,
        paperSize: SlipPaperSize.a4,
        referenceDate: DateTime(2026, 12, 26),
      );
      expect(a4Bytes.length, greaterThan(500));
      expect(String.fromCharCodes(a4Bytes.sublist(0, 5)), '%PDF-');

      final letterBytes = await PdfPrintService.buildEmergencySlipPdf(
        slip: slip,
        paperSize: SlipPaperSize.letter,
        referenceDate: DateTime(2026, 12, 26),
      );
      expect(letterBytes.length, greaterThan(500));
      expect(String.fromCharCodes(letterBytes.sublist(0, 5)), '%PDF-');
    });

    test('builds valid PDF for QR-only slip with expired date warning',
        () async {
      final expiredSlip = EmergencySlip(
        inputMode: SlipInputMode.customPayload,
        currency: CurrencyCountryOption.defaults[1],
        dollars: 25,
        cents: 0,
        qrPayload: 'EXPIRED-TEST-QR',
        expiryDate: DateTime(2025, 1, 1),
      );

      final pdfBytes = await PdfPrintService.buildEmergencySlipPdf(
        slip: expiredSlip,
        paperSize: SlipPaperSize.a4,
        referenceDate: DateTime(2026, 12, 26),
      );
      expect(String.fromCharCodes(pdfBytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('Feature 3 UI: Export to Documents & Print Emergency Paper', () {
    final dummyPng = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

    testWidgets('exports PDF+PNG to Documents and prints with selected paper size',
        (tester) async {
      final fakeDocs = _FakeDocumentsExporter();

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          documentsExporter: fakeDocs,
          imageExporter: (_) async => dummyPng,
        ),
      );
      await tester.pumpAndSettle();

      // Export with default A4
      await tester.ensureVisible(
        find.byKey(const Key('export_documents_button')),
      );
      await tester.tap(find.byKey(const Key('export_documents_button')));
      await tester.pumpAndSettle();

      expect(fakeDocs.exportCalls, 1);
      expect(fakeDocs.lastExportPaperSize, SlipPaperSize.a4);
      expect(find.text('✓ Export Documents'), findsOneWidget);

      // Switch to US Letter and Print
      await tester.ensureVisible(find.byKey(const Key('paper_size_letter')));
      await tester.tap(find.byKey(const Key('paper_size_letter')));
      await tester.pumpAndSettle();
      expect(find.text('✓ US Letter'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('print_slip_button')));
      await tester.tap(find.byKey(const Key('print_slip_button')));
      await tester.pumpAndSettle();
      expect(fakeDocs.printCalls, 1);
      expect(fakeDocs.lastPrintPaperSize, SlipPaperSize.letter);
      expect(find.text('✓ Print (US Letter)'), findsOneWidget);
    });

    testWidgets('blocks export and print when 1D barcode format is invalid',
        (tester) async {
      final fakeDocs = _FakeDocumentsExporter();

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.dark,
          documentsExporter: fakeDocs,
          imageExporter: (_) async => dummyPng,
        ),
      );
      await tester.pumpAndSettle();

      // Select EAN-13 and enter invalid short number
      await tester.ensureVisible(find.text('EAN-13'));
      await tester.tap(find.text('EAN-13'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('barcode_data_input')), '12');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('print_slip_button')));
      await tester.ensureVisible(find.byKey(const Key('print_slip_button')));
      await tester.tap(find.byKey(const Key('print_slip_button')));
      await tester.pumpAndSettle();

      expect(fakeDocs.printCalls, 0);
      expect(
        find.text('Fix the 1D barcode format error first.'),
        findsOneWidget,
      );
    });

    testWidgets('shows clear error banner if Documents export or Print fails',
        (tester) async {
      final failingDocs = _FakeDocumentsExporter(
        exportResult: const ExportActionResult(
          status: ExportActionStatus.failed,
          message: 'Disk full while exporting.',
        ),
        printResult: const ExportActionResult(
          status: ExportActionStatus.cancelled,
          message: 'Print dialog was closed before printing.',
        ),
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          documentsExporter: failingDocs,
          imageExporter: (_) async => dummyPng,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('export_documents_button')),
      );
      await tester.tap(find.byKey(const Key('export_documents_button')));
      await tester.pumpAndSettle();
      expect(find.text('Disk full while exporting.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('print_slip_button')));
      await tester.tap(find.byKey(const Key('print_slip_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Print dialog was closed before printing.'),
        findsOneWidget,
      );
    });
  });
}
