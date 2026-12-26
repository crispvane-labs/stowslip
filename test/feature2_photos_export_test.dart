import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/services/photos_saver_service.dart';
import 'package:stowslip/services/png_metadata_stripper.dart';

/// Builds a minimal synthetic PNG byte stream with custom chunks for testing.
Uint8List _buildSyntheticPng(List<(String, List<int>)> chunks) {
  final out = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  for (final (type, payload) in chunks) {
    final lenBytes = ByteData(4)..setUint32(0, payload.length, Endian.big);
    out
      ..add(lenBytes.buffer.asUint8List())
      ..add(type.codeUnits)
      ..add(payload)
      ..add([0, 0, 0, 0]); // synthetic CRC placeholder
  }
  return out.toBytes();
}

class _FakePhotosSaver implements PhotosSaverService {
  _FakePhotosSaver(this.result);

  final PhotoSaveResult result;
  Uint8List? lastBytes;
  String? lastAlbum;
  String? lastFileName;

  @override
  Future<PhotoSaveResult> savePngToPhotos({
    required Uint8List pngBytes,
    required String albumName,
    required String fileName,
  }) async {
    lastBytes = pngBytes;
    lastAlbum = albumName;
    lastFileName = fileName;
    return result;
  }
}

void main() {
  group('PngMetadataStripper (Zero-EXIF Guarantee)', () {
    test('strips tEXt, iTXt, zTXt, eXIf, and tIME while keeping IHDR/IDAT/IEND',
        () {
      final dirtyPng = _buildSyntheticPng([
        ('IHDR', List<int>.filled(13, 1)),
        ('tEXt', 'Author\x00PersonalName'.codeUnits),
        ('eXIf', [1, 2, 3, 4]),
        ('iTXt', 'Comment\x00Secret'.codeUnits),
        ('tIME', [7, 234, 12, 26, 0, 0, 0]),
        ('IDAT', [9, 8, 7, 6]),
        ('IEND', const []),
      ]);

      expect(
        PngMetadataStripper.listChunkTypes(dirtyPng),
        ['IHDR', 'tEXt', 'eXIf', 'iTXt', 'tIME', 'IDAT', 'IEND'],
      );

      final cleanPng = PngMetadataStripper.strip(dirtyPng);
      expect(PngMetadataStripper.isPng(cleanPng), isTrue);
      expect(
        PngMetadataStripper.listChunkTypes(cleanPng),
        ['IHDR', 'IDAT', 'IEND'],
      );
    });

    test('throws FormatException for non-PNG bytes', () {
      expect(
        () => PngMetadataStripper.strip(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
    });
  });

  group('Feature 2: Save to Photos & Guided Locked-Album Handoff', () {
    final sampleCleanPng = _buildSyntheticPng([
      ('IHDR', List<int>.filled(13, 1)),
      ('IDAT', [1, 2, 3]),
      ('IEND', const []),
    ]);

    testWidgets('saves zero-EXIF PNG to StowSlip album and opens Locked Album Guide',
        (tester) async {
      final fakeSaver = _FakePhotosSaver(
        const PhotoSaveResult(
          status: PhotoSaveStatus.saved,
          message: 'Saved zero-EXIF emergency slip to Photos (StowSlip album).',
        ),
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          photosSaver: fakeSaver,
          imageExporter: (_) async => sampleCleanPng,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_to_photos_button')));
      await tester.tap(find.byKey(const Key('save_to_photos_button')));
      await tester.pumpAndSettle();

      expect(fakeSaver.lastAlbum, 'StowSlip');
      expect(fakeSaver.lastFileName, startsWith('stowslip_aud_'));
      expect(fakeSaver.lastBytes, sampleCleanPng);

      // Guided Locked Album sheet appears with iOS Hidden Album instructions.
      expect(find.text('Saved to Photos (Zero-EXIF)'), findsOneWidget);
      expect(find.textContaining('Hidden Album'), findsOneWidget);

      // Switch to Android tab and verify Locked Folder instructions + tick prefix.
      await tester.tap(find.text('Android'));
      await tester.pumpAndSettle();
      expect(find.text('✓ Android'), findsOneWidget);
      expect(find.textContaining('Move to Locked Folder'), findsOneWidget);
    });

    testWidgets('shows accessible error banner when Photos permission is denied',
        (tester) async {
      final deniedSaver = _FakePhotosSaver(
        const PhotoSaveResult(
          status: PhotoSaveStatus.permissionDenied,
          message: 'Photos permission was denied.',
        ),
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.dark,
          photosSaver: deniedSaver,
          imageExporter: (_) async => sampleCleanPng,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_to_photos_button')));
      await tester.tap(find.byKey(const Key('save_to_photos_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('photos_status_banner')), findsOneWidget);
      expect(find.text('Photos permission was denied.'), findsOneWidget);
      // Should NOT open the "Saved to Photos" guide sheet when denied.
      expect(find.text('Saved to Photos (Zero-EXIF)'), findsNothing);
    });
  });
}
