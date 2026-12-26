import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'code_scanner_service.dart';

/// Supported physical-card & image import sources in Feature 5.
enum CardImportSource {
  cameraPhoto('Take Card Photo'),
  photosAlbum('Photos Album'),
  deviceDocuments('Documents / Files'),
  googleDrive('Google Drive');

  const CardImportSource(this.label);
  final String label;
}

enum MediaImportStatus { imported, cancelled, noCodeFound, failed }

class MediaImportResult {
  const MediaImportResult({
    required this.status,
    required this.message,
    this.scannedCode,
  });

  final MediaImportStatus status;
  final String message;
  final ScannedCodeResult? scannedCode;
}

/// Abstract media importer so production uses OS Camera, Photo Picker, iOS Files
/// and Android SAF (covering Device Documents & Google Drive with zero OAuth
/// secrets), while automated tests remain deterministic.
abstract class MediaImportService {
  Future<MediaImportResult> importAndDecode(CardImportSource source);
}

class DeviceMediaImportService implements MediaImportService {
  DeviceMediaImportService({ImagePicker? imagePicker})
      : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  @override
  Future<MediaImportResult> importAndDecode(CardImportSource source) async {
    try {
      String? filePath;

      switch (source) {
        case CardImportSource.cameraPhoto:
          final photo = await _imagePicker.pickImage(
            source: ImageSource.camera,
            imageQuality: 100,
          );
          filePath = photo?.path;
          break;

        case CardImportSource.photosAlbum:
          final photo = await _imagePicker.pickImage(
            source: ImageSource.gallery,
            imageQuality: 100,
          );
          filePath = photo?.path;
          break;

        case CardImportSource.deviceDocuments:
          final picked = await FilePicker.pickFile(
            dialogTitle: 'Select Gift Card or QR Image from Documents',
            type: FileType.image,
          );
          filePath = picked?.path;
          break;

        case CardImportSource.googleDrive:
          // Opens the native OS Files / SAF document picker where the user can
          // browse their mounted Google Drive folder directly with zero OAuth
          // tokens or server-side PII.
          final picked = await FilePicker.pickFile(
            dialogTitle: 'Select Gift Card or QR Image from Google Drive',
            type: FileType.image,
          );
          filePath = picked?.path;
          break;
      }

      if (filePath == null || filePath.trim().isEmpty) {
        return MediaImportResult(
          status: MediaImportStatus.cancelled,
          message: '${source.label} import was cancelled.',
        );
      }

      final decoded = await CodeScannerService.decodeImageFile(
        filePath,
        sourceLabel: source.label,
      );

      if (decoded == null) {
        return MediaImportResult(
          status: MediaImportStatus.noCodeFound,
          message:
              'No readable QR code or 1D retail barcode was detected in the '
              'image from ${source.label}. Ensure good lighting and sharp focus.',
        );
      }

      final kind = decoded.isQrCode ? 'QR code' : '1D barcode';
      return MediaImportResult(
        status: MediaImportStatus.imported,
        message:
            'Converted $kind from ${source.label} into your digital emergency slip.',
        scannedCode: decoded,
      );
    } catch (_) {
      return MediaImportResult(
        status: MediaImportStatus.failed,
        message:
            'Could not access ${source.label}. Check Camera, Photos, or Files '
            'permissions in device Settings and try again.',
      );
    }
  }
}
