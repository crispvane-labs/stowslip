import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;
import '../services/code_scanner_service.dart';
import '../theme/stowslip_theme.dart';
import '../widgets/monochrome_button.dart';

/// Feature 5: Pure monochrome live camera scanner screen for scanning a
/// physical gift card's 1D barcode or a printed QR code directly into StowSlip.
class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({super.key});

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen> {
  final ms.MobileScannerController _controller = ms.MobileScannerController(
    detectionSpeed: ms.DetectionSpeed.noDuplicates,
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

  bool _hasPopped = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDetection(ms.BarcodeCapture capture) {
    if (_hasPopped) return;
    final result = CodeScannerService.fromCapture(
      capture,
      sourceLabel: 'Live Camera Scan',
    );
    if (result == null) return;
    _hasPopped = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Scan Card / QR'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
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
                            'Camera unavailable or permission denied '
                            '(${error.errorCode.name}). Enable Camera access in '
                            'device Settings, or import a photo from Photos, '
                            'Documents, or Google Drive.',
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
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Point your camera at a physical gift card barcode '
                    '(Code 128, EAN-13, UPC-A, ITF, Code 39) or printed QR code.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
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
