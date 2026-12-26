import 'dart:typed_data';
import 'package:gal/gal.dart';

enum PhotoSaveStatus { saved, permissionDenied, failed }

class PhotoSaveResult {
  const PhotoSaveResult({required this.status, this.message});

  final PhotoSaveStatus status;
  final String? message;
}

/// Abstracted Photos saver so production code uses least-privilege OS Photos
/// APIs while automated widget tests can verify permission/error paths cleanly.
abstract class PhotosSaverService {
  Future<PhotoSaveResult> savePngToPhotos({
    required Uint8List pngBytes,
    required String albumName,
    required String fileName,
  });
}

class GalPhotosSaverService implements PhotosSaverService {
  const GalPhotosSaverService();

  @override
  Future<PhotoSaveResult> savePngToPhotos({
    required Uint8List pngBytes,
    required String albumName,
    required String fileName,
  }) async {
    try {
      final hasAccess = await Gal.hasPermission(toAlbum: true);
      if (!hasAccess) {
        final granted = await Gal.requestPermission(toAlbum: true);
        if (!granted) {
          return const PhotoSaveResult(
            status: PhotoSaveStatus.permissionDenied,
            message:
                'Photos permission was denied. Enable Add Photos access in '
                'Settings to save emergency slips to your Photos library.',
          );
        }
      }

      await Gal.putImageBytes(
        pngBytes,
        album: albumName,
        name: fileName.replaceAll(RegExp(r'\.png$', caseSensitive: false), ''),
      );
      return PhotoSaveResult(
        status: PhotoSaveStatus.saved,
        message: 'Saved zero-EXIF emergency slip to Photos ($albumName album).',
      );
    } on GalException catch (e) {
      if (e.type == GalExceptionType.permissionDenied) {
        return const PhotoSaveResult(
          status: PhotoSaveStatus.permissionDenied,
          message:
              'Photos access is denied. Grant Photos permission in device '
              'Settings and try again.',
        );
      }
      return PhotoSaveResult(
        status: PhotoSaveStatus.failed,
        message: 'Could not save to Photos (${e.type.name}).',
      );
    } catch (_) {
      return const PhotoSaveResult(
        status: PhotoSaveStatus.failed,
        message: 'Could not save image to Photos on this device.',
      );
    }
  }
}
