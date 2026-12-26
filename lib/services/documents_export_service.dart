import 'dart:io';
import 'dart:typed_data';
import 'package:printing/printing.dart';
import '../models/emergency_slip.dart';
import 'data_directory_service.dart';
import 'pdf_print_service.dart';

enum ExportActionStatus { success, cancelled, failed }

class ExportActionResult {
  const ExportActionResult({
    required this.status,
    required this.message,
    this.pdfPath,
    this.pngPath,
  });

  final ExportActionStatus status;
  final String message;
  final String? pdfPath;
  final String? pngPath;
}

/// Abstracted service for exporting zero-EXIF PNG + vector PDF to the device
/// Documents folder and invoking native AirPrint / Android Print dialogs.
abstract class DocumentsExportService {
  Future<ExportActionResult> exportToDocuments({
    required EmergencySlip slip,
    required Uint8List zeroExifPngBytes,
    required SlipPaperSize paperSize,
  });

  Future<ExportActionResult> printEmergencySlip({
    required EmergencySlip slip,
    required SlipPaperSize paperSize,
  });
}

class LocalDocumentsExportService implements DocumentsExportService {
  const LocalDocumentsExportService({
    this.customFolderPathProvider,
    this.dataDirectoryService = const LocalDataDirectoryService(),
  });

  final String Function()? customFolderPathProvider;
  final DataDirectoryService dataDirectoryService;

  @override
  Future<ExportActionResult> exportToDocuments({
    required EmergencySlip slip,
    required Uint8List zeroExifPngBytes,
    required SlipPaperSize paperSize,
  }) async {
    try {
      final customPath = customFolderPathProvider?.call();
      final appDataDir = await dataDirectoryService.resolveDataDirectory(
        customFolderPath: customPath,
      );
      final sep = Platform.pathSeparator;
      final exportDir = Directory('${appDataDir.path}${sep}exports');
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final code = slip.currency.currencyCode.toLowerCase();
      final baseName = 'stowslip_${code}_$stamp';

      final pngFile = File('${exportDir.path}$sep$baseName.png');
      await pngFile.writeAsBytes(zeroExifPngBytes, flush: true);

      final pdfBytes = await PdfPrintService.buildEmergencySlipPdf(
        slip: slip,
        paperSize: paperSize,
      );
      final pdfFile = File('${exportDir.path}$sep$baseName.pdf');
      await pdfFile.writeAsBytes(pdfBytes, flush: true);

      final folderLabel = (customPath?.trim().isNotEmpty ?? false)
          ? '${appDataDir.path}${sep}exports'
          : 'Documents/${DataDirectoryService.defaultFolderName}/exports';
      return ExportActionResult(
        status: ExportActionStatus.success,
        message:
            'Exported zero-EXIF PNG & ${paperSize.label} PDF to $folderLabel.',
        pdfPath: pdfFile.path,
        pngPath: pngFile.path,
      );
    } catch (_) {
      return const ExportActionResult(
        status: ExportActionStatus.failed,
        message: 'Could not write slip files to the device Documents folder.',
      );
    }
  }

  @override
  Future<ExportActionResult> printEmergencySlip({
    required EmergencySlip slip,
    required SlipPaperSize paperSize,
  }) async {
    try {
      final printed = await Printing.layoutPdf(
        name: 'StowSlip_${slip.currency.currencyCode}_${slip.decimalAmount}.pdf',
        format: paperSize.toPageFormat(),
        onLayout: (_) => PdfPrintService.buildEmergencySlipPdf(
          slip: slip,
          paperSize: paperSize,
        ),
      );
      if (!printed) {
        return const ExportActionResult(
          status: ExportActionStatus.cancelled,
          message: 'Print dialog was closed before printing.',
        );
      }
      return ExportActionResult(
        status: ExportActionStatus.success,
        message: 'Sent ${paperSize.label} emergency slip to printer.',
      );
    } catch (_) {
      return const ExportActionResult(
        status: ExportActionStatus.failed,
        message: 'Could not open the system print dialog on this device.',
      );
    }
  }
}
