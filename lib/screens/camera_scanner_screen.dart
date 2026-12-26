import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;
import 'package:path_provider/path_provider.dart';
import '../services/code_scanner_service.dart';
import '../services/desktop_webcam_service.dart';
import '../services/slip_image_exporter.dart';
import '../theme/stowslip_theme.dart';
import '../widgets/monochrome_button.dart';

/// Feature 5 & 7: Pure monochrome camera & laptop webcam scanner screen.
///
/// Supports:
/// - [CameraCaptureMode.liveScan]: Auto-detects a physical gift card 1D barcode
///   or printed QR code hovered in front of a phone camera or laptop webcam.
/// - [CameraCaptureMode.takePhoto]: Desktop/laptop webcam photo-capture mode
///   where the user hovers physical QR/barcode paper in front of the webcam and
///   clicks `Capture Webcam Photo` to snap and convert it into a digital slip.
class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({
    super.key,
    this.captureMode = CameraCaptureMode.liveScan,
    this.isDesktopOverride,
  });

  final CameraCaptureMode captureMode;
  final bool? isDesktopOverride;

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen> {
  late final ms.MobileScannerController _controller;
  final GlobalKey _previewBoundaryKey = GlobalKey();

  bool _hasPopped = false;
  bool _torchOn = false;
  bool _isCapturingPhoto = false;
  ScannedCodeResult? _latestDetected;
  String? _statusMessage;

  bool get _isDesktop =>
      DesktopWebcamService.isDesktopLaptop(override: widget.isDesktopOverride);

  bool get _isTakePhotoMode =>
      widget.captureMode == CameraCaptureMode.takePhoto;

  @override
  void initState() {
    super.initState();
    _controller = ms.MobileScannerController(
      detectionSpeed: _isTakePhotoMode
          ? ms.DetectionSpeed.normal
          : ms.DetectionSpeed.noDuplicates,
      returnImage: _isTakePhotoMode,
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
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDetection(ms.BarcodeCapture capture) {
    if (_hasPopped) return;
    final sourceLabel = _isDesktop
        ? (_isTakePhotoMode ? 'Laptop Webcam Photo' : 'Laptop Webcam Scan')
        : 'Live Camera Scan';

    final result = CodeScannerService.fromCapture(
      capture,
      sourceLabel: sourceLabel,
    );
    if (result == null) return;

    if (_isTakePhotoMode) {
      // In Take Photo mode, keep the latest detected code ready for when the
      // user clicks `Capture Webcam Photo` so they control the exact snapshot.
      if (mounted) {
        setState(() {
          _latestDetected = result;
          _statusMessage =
              'Card detected (${result.isQrCode ? 'QR code' : '1D barcode'}). '
              'Click "Capture Webcam Photo" to convert into your slip.';
        });
      }
      return;
    }

    _hasPopped = true;
    Navigator.of(context).pop(result);
  }

  Future<void> _captureWebcamPhoto() async {
    if (_hasPopped || _isCapturingPhoto) return;

    setState(() {
      _isCapturingPhoto = true;
      _statusMessage = null;
    });

    try {
      // If the live webcam frame already decoded the QR/barcode clearly, return
      // that verified result immediately on shutter click.
      if (_latestDetected != null) {
        _hasPopped = true;
        if (mounted) {
          Navigator.of(context).pop(_latestDetected);
        }
        return;
      }

      // Otherwise capture a zero-EXIF PNG snapshot of the webcam preview and
      // decode it on-device via CodeScannerService.
      final pngBytes = await SlipImageExporter.captureZeroExifPng(
        _previewBoundaryKey,
        pixelRatio: 2.0,
      );
      final tempDir = await getTemporaryDirectory();
      final tempFile = File(
        '${tempDir.path}/stowslip_webcam_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await tempFile.writeAsBytes(pngBytes, flush: true);

      try {
        final decoded = await CodeScannerService.decodeImageFile(
          tempFile.path,
          sourceLabel: 'Laptop Webcam Photo',
        );
        if (!mounted) return;
        if (decoded != null) {
          _hasPopped = true;
          Navigator.of(context).pop(decoded);
          return;
        }
        setState(() {
          _isCapturingPhoto = false;
          _statusMessage =
              'No QR code or 1D barcode detected in that webcam snapshot. '
              'Hold the physical paper closer and flatter to your laptop '
              'webcam and click "Capture Webcam Photo" again.';
        });
      } finally {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCapturingPhoto = false;
        _statusMessage =
            'Could not capture webcam photo. Ensure webcam access is granted '
            'in system Settings, or import an image via Photos, Documents, or '
            'Google Drive.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    final screenTitle = _isTakePhotoMode
        ? 'Laptop Webcam — Take Card Photo'
        : (_isDesktop ? 'Laptop Webcam — Live Scan' : 'Live Scan Card / QR');
    final guidanceText = _isDesktop
        ? (_isTakePhotoMode
            ? 'Hold your physical QR paper or gift card barcode steady in '
                'front of your laptop webcam, then click "Capture Webcam Photo" '
                'to convert it into StowSlip.'
            : 'Hold your physical QR paper or gift card barcode steady in '
                'front of your laptop webcam to scan and convert it automatically.')
        : 'Point your camera at a physical gift card barcode '
            '(Code 128, EAN-13, UPC-A, ITF, Code 39) or printed QR code.';

    return Scaffold(
      appBar: AppBar(
        title: Text(screenTitle),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: RepaintBoundary(
                  key: _previewBoundaryKey,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: fg, width: 2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ms.MobileScanner(
                            controller: _controller,
                            onDetect: _handleDetection,
                            errorBuilder: (context, error) {
                              return Container(
                                color: StowSlipTheme.pureBlack,
                                padding: const EdgeInsets.all(24),
                                alignment: Alignment.center,
                                child: Text(
                                  'Camera / webcam unavailable or permission '
                                  'denied (${error.errorCode.name}). Enable '
                                  'Camera access in system Settings, or import '
                                  'a card image from Photos, Documents, or '
                                  'Google Drive.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: StowSlipTheme.pureWhite,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        // Monochrome alignment guide frame for holding physical
                        // QR paper / gift card barcode in front of the webcam.
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 260,
                              height: 180,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: StowSlipTheme.pureWhite,
                                  width: 2.5,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    guidanceText,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        border: Border.all(color: fg, width: 1.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _statusMessage!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (_isTakePhotoMode) ...[
                    MonochromeButton(
                      key: const Key('capture_webcam_photo_button'),
                      label: _isCapturingPhoto
                          ? 'Capturing & Converting...'
                          : 'Capture Webcam Photo',
                      isSelected: _latestDetected != null,
                      onPressed:
                          _isCapturingPhoto ? null : _captureWebcamPhoto,
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      if (!_isDesktop) ...[
                        Expanded(
                          child: MonochromeButton(
                            label: 'Torch',
                            compact: true,
                            isSelected: _torchOn,
                            onPressed: () async {
                              await _controller.toggleTorch();
                              if (!mounted) return;
                              setState(() => _torchOn = !_torchOn);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: MonochromeButton(
                          label: 'Switch Camera',
                          compact: true,
                          onPressed: () => _controller.switchCamera(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: MonochromeButton(
                          label: 'Cancel',
                          compact: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
