import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/emergency_slip.dart';
import '../screens/camera_scanner_screen.dart';
import '../screens/fullscreen_slip_screen.dart';
import '../services/code_scanner_service.dart';
import '../services/desktop_webcam_service.dart';
import '../services/documents_export_service.dart';
import '../services/media_import_service.dart';
import '../services/payload_builder.dart';
import '../services/pdf_print_service.dart';
import '../services/photos_saver_service.dart';
import '../services/slip_image_exporter.dart';
import '../widgets/emergency_slip_card.dart';
import '../widgets/keyboard_dismiss_wrapper.dart';
import '../widgets/locked_album_guide_sheet.dart';
import '../widgets/monochrome_button.dart';

/// Feature 1: Single-screen scrollable dual QR + 1D Barcode emergency slip
/// generator with dynamic top price/expiry header, bottom currency caption,
/// pure monochrome Light/Dark/Auto mode, and outside-tap keyboard dismissal.
class SlipEditorScreen extends StatefulWidget {
  const SlipEditorScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.photosSaver,
    this.documentsExporter,
    this.imageExporter,
    this.mediaImporter,
    this.liveScanner,
    this.webcamPhotoCapturer,
    this.isDesktopOverride,
    this.onSaveToVault,
    this.onSlipChanged,
    this.loadedSlip,
    this.loadedSlipNotice = defaultLoadedSlipNotice,
    this.loadedSlipRevision = 0,
    this.showAppBar = true,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final PhotosSaverService? photosSaver;
  final DocumentsExportService? documentsExporter;
  final Future<Uint8List> Function(GlobalKey boundaryKey)? imageExporter;
  final MediaImportService? mediaImporter;
  final Future<ScannedCodeResult?> Function(BuildContext context)? liveScanner;
  final Future<ScannedCodeResult?> Function(BuildContext context)?
      webcamPhotoCapturer;
  final bool? isDesktopOverride;
  final Future<void> Function(EmergencySlip slip)? onSaveToVault;
  final ValueChanged<EmergencySlip>? onSlipChanged;
  static const String defaultLoadedSlipNotice =
      'Loaded saved slip from encrypted vault into Editor.';

  final EmergencySlip? loadedSlip;

  /// Status text shown when [loadedSlip] is applied; null shows nothing (used
  /// when the editor is only restoring the slip the user was already editing).
  final String? loadedSlipNotice;
  final int loadedSlipRevision;
  final bool showAppBar;

  @override
  State<SlipEditorScreen> createState() => _SlipEditorScreenState();
}

class _SlipEditorScreenState extends State<SlipEditorScreen> {
  SlipInputMode _inputMode = SlipInputMode.giftCard;
  BankQrStandard _bankStandard = BankQrStandard.auPayId;
  CurrencyCountryOption _currency = CurrencyCountryOption.defaults.first;
  RetailBarcodeType _barcodeType = RetailBarcodeType.code128;
  EmergencyCategory _category = EmergencyCategory.food;

  final _dollarsController = TextEditingController(text: '50');
  final _centsController = TextEditingController(text: '00');
  final _qrPayloadController = TextEditingController(
    text: 'STOWSLIP-DEMO-EMERGENCY-VOUCHER-5000',
  );
  final _payeeIdController = TextEditingController();
  final _payeeNameController = TextEditingController(text: 'Emergency Reserve');
  final _referenceController = TextEditingController(text: 'Food & Water');
  final _barcodeController = TextEditingController(text: '9312345678901');
  final _pinController = TextEditingController();

  DateTime? _expiryDate;
  SlipPaperSize _paperSize = SlipPaperSize.a4;
  bool _showPin = false;
  bool _isSavingPhotos = false;
  bool _savedToPhotos = false;
  bool _isExportingDocs = false;
  bool _exportedToDocs = false;
  bool _isPrinting = false;
  bool _printedSlip = false;
  bool _isSavingVault = false;
  bool _savedToVault = false;
  bool _isImportingMedia = false;
  bool _autoSyncBarcodeToQr = true;
  String? _statusMessage;

  final GlobalKey _slipBoundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _expiryDate = DateTime(DateTime.now().year + 1, 12, 31);
    if (widget.loadedSlip != null) {
      _applyLoadedSlip(widget.loadedSlip!);
    }
  }

  @override
  void didUpdateWidget(covariant SlipEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loadedSlip != null &&
        widget.loadedSlipRevision != oldWidget.loadedSlipRevision) {
      _applyLoadedSlip(widget.loadedSlip!);
    }
  }

  void _applyLoadedSlip(EmergencySlip slip) {
    // A saved slip stores the finished QR payload, not the payee fields it was
    // built from. Re-opening it in Bank Transfer mode would rebuild the QR from
    // empty fields and silently blank it, so keep the exact payload instead.
    _inputMode = slip.inputMode == SlipInputMode.bankTransfer
        ? SlipInputMode.customPayload
        : slip.inputMode;
    _currency = slip.currency;
    _dollarsController.text = slip.dollars.toString();
    _centsController.text = slip.cents.toString().padLeft(2, '0');
    _qrPayloadController.text = slip.qrPayload;
    _barcodeController.text = slip.barcodeData;
    _barcodeType = slip.barcodeType;
    _pinController.text = slip.barcodePin;
    _expiryDate = slip.expiryDate;
    _category = slip.category;
    _savedToVault = false;
    _statusMessage = widget.loadedSlipNotice;
  }

  @override
  void dispose() {
    _dollarsController.dispose();
    _centsController.dispose();
    _qrPayloadController.dispose();
    _payeeIdController.dispose();
    _payeeNameController.dispose();
    _referenceController.dispose();
    _barcodeController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  int get _parsedDollars => int.tryParse(_dollarsController.text.trim()) ?? 0;

  int get _parsedCents {
    final parsed = int.tryParse(_centsController.text.trim()) ?? 0;
    return parsed.clamp(0, 99);
  }

  String get _resolvedQrPayload {
    if (_inputMode == SlipInputMode.bankTransfer) {
      return PayloadBuilder.buildBankTransferPayload(
        standard: _bankStandard,
        payeeIdentifier: _payeeIdController.text,
        payeeName: _payeeNameController.text,
        currency: _currency,
        dollars: _parsedDollars,
        cents: _parsedCents,
        reference: _referenceController.text,
      );
    }
    return _qrPayloadController.text.trim();
  }

  EmergencySlip get _currentSlip => EmergencySlip(
        inputMode: _inputMode,
        currency: _currency,
        dollars: _parsedDollars,
        cents: _parsedCents,
        qrPayload: _resolvedQrPayload,
        barcodeData: _barcodeController.text.trim(),
        barcodeType: _barcodeType,
        barcodePin: _pinController.text.trim(),
        expiryDate: _expiryDate,
        category: _category,
      );

  Future<void> _saveToPhotos() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final slip = _currentSlip;
    final bankError = _bankCurrencyError;
    if (bankError != null) {
      setState(() {
        _savedToPhotos = false;
        _statusMessage = bankError;
      });
      return;
    }
    if (!slip.hasQrPayload && !slip.hasBarcodeData) {
      setState(() {
        _savedToPhotos = false;
        _statusMessage =
            'Enter a QR code payload or 1D barcode number before saving to Photos.';
      });
      return;
    }
    if (slip.validateBarcodeData() != null) {
      setState(() {
        _savedToPhotos = false;
        _statusMessage =
            'Fix the 1D barcode format error before saving to Photos.';
      });
      return;
    }

    setState(() {
      _isSavingPhotos = true;
      _statusMessage = null;
    });

    try {
      final exporter =
          widget.imageExporter ?? SlipImageExporter.captureZeroExifPng;
      await _maskPinForCapture();
      final pngBytes = await exporter(_slipBoundaryKey);
      final saver = widget.photosSaver ?? const GalPhotosSaverService();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName =
          'stowslip_${slip.currency.currencyCode.toLowerCase()}_$timestamp.png';

      final result = await saver.savePngToPhotos(
        pngBytes: pngBytes,
        albumName: 'StowSlip',
        fileName: fileName,
      );

      if (!mounted) return;
      setState(() {
        _isSavingPhotos = false;
        _savedToPhotos = result.status == PhotoSaveStatus.saved;
        _statusMessage = result.message;
      });

      if (result.status == PhotoSaveStatus.saved) {
        _openLockedAlbumGuide();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSavingPhotos = false;
        _savedToPhotos = false;
        _statusMessage = 'Could not export emergency slip image.';
      });
    }
  }

  String? get _bankCurrencyError => _inputMode == SlipInputMode.bankTransfer
      ? PayloadBuilder.currencyMismatch(
          standard: _bankStandard,
          currency: _currency,
        )
      : null;

  /// The PIN must never be captured in clear text just because the user had
  /// tapped "show" on screen; re-mask it and wait for the repaint.
  Future<void> _maskPinForCapture() async {
    if (!_showPin) return;
    setState(() => _showPin = false);
    await WidgetsBinding.instance.endOfFrame;
  }

  String? _validateBeforeOutput(EmergencySlip slip) {
    final bankError = _bankCurrencyError;
    if (bankError != null) return bankError;
    if (!slip.hasQrPayload && !slip.hasBarcodeData) {
      return 'Enter a QR code payload or 1D barcode number first.';
    }
    if (slip.validateBarcodeData() != null) {
      return 'Fix the 1D barcode format error first.';
    }
    return null;
  }

  Future<void> _exportToDocuments() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final slip = _currentSlip;
    final validationError = _validateBeforeOutput(slip);
    if (validationError != null) {
      setState(() {
        _exportedToDocs = false;
        _statusMessage = validationError;
      });
      return;
    }

    setState(() {
      _isExportingDocs = true;
      _statusMessage = null;
    });

    try {
      final exporter =
          widget.imageExporter ?? SlipImageExporter.captureZeroExifPng;
      await _maskPinForCapture();
      final pngBytes = await exporter(_slipBoundaryKey);
      final docsService =
          widget.documentsExporter ?? const LocalDocumentsExportService();
      final result = await docsService.exportToDocuments(
        slip: slip,
        zeroExifPngBytes: pngBytes,
        paperSize: _paperSize,
      );
      if (!mounted) return;
      setState(() {
        _isExportingDocs = false;
        _exportedToDocs = result.status == ExportActionStatus.success;
        _statusMessage = result.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExportingDocs = false;
        _exportedToDocs = false;
        _statusMessage = 'Could not export slip to Device Documents.';
      });
    }
  }

  Future<void> _printEmergencySlip() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final slip = _currentSlip;
    final validationError = _validateBeforeOutput(slip);
    if (validationError != null) {
      setState(() {
        _printedSlip = false;
        _statusMessage = validationError;
      });
      return;
    }

    setState(() {
      _isPrinting = true;
      _statusMessage = null;
    });

    try {
      final docsService =
          widget.documentsExporter ?? const LocalDocumentsExportService();
      final result = await docsService.printEmergencySlip(
        slip: slip,
        paperSize: _paperSize,
      );
      if (!mounted) return;
      setState(() {
        _isPrinting = false;
        _printedSlip = result.status == ExportActionStatus.success;
        _statusMessage = result.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPrinting = false;
        _printedSlip = false;
        _statusMessage = 'Could not print emergency slip.';
      });
    }
  }

  Future<void> _saveToVault() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final slip = _currentSlip;
    final validationError = _validateBeforeOutput(slip);
    if (validationError != null) {
      setState(() {
        _savedToVault = false;
        _statusMessage = validationError;
      });
      return;
    }

    final callback = widget.onSaveToVault;
    if (callback == null) return;

    setState(() {
      _isSavingVault = true;
      _statusMessage = null;
    });

    try {
      await callback(slip);
      if (!mounted) return;
      setState(() {
        _isSavingVault = false;
        _savedToVault = true;
        _statusMessage =
            'Saved slip to encrypted local vault (${slip.formattedPriceCaption}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSavingVault = false;
        _savedToVault = false;
        _statusMessage = 'Could not save slip to encrypted local vault.';
      });
    }
  }

  void _notifyOfflineCache() {
    widget.onSlipChanged?.call(_currentSlip);
  }

  void _openFullScreenOfflineView() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FullScreenSlipScreen(slip: _currentSlip),
      ),
    );
  }

  void _applyScannedCode(ScannedCodeResult result, {String? customMessage}) {
    final dual = result.toDualPayload();
    setState(() {
      _inputMode = SlipInputMode.giftCard;
      _qrPayloadController.text = dual.qrPayload;
      if (dual.barcodeData.isNotEmpty) {
        _barcodeController.text = dual.barcodeData;
        _barcodeType = dual.barcodeType;
      }
      _savedToVault = false;
      _statusMessage =
          customMessage ??
          'Converted ${result.isQrCode ? 'QR code' : '1D barcode'} from '
              '${result.sourceLabel} into your digital emergency slip.';
    });
    _notifyOfflineCache();
  }

  bool get _isDesktopLaptop =>
      DesktopWebcamService.isDesktopLaptop(override: widget.isDesktopOverride);

  Future<void> _openLiveCameraScanner() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final scanner = widget.liveScanner;
    final ScannedCodeResult? scanned;
    if (scanner != null) {
      scanned = await scanner(context);
    } else {
      scanned = await Navigator.of(context).push<ScannedCodeResult>(
        MaterialPageRoute(
          builder: (_) => CameraScannerScreen(
            captureMode: CameraCaptureMode.liveScan,
            isDesktopOverride: widget.isDesktopOverride,
          ),
        ),
      );
    }
    if (!mounted || scanned == null) return;
    _applyScannedCode(scanned);
  }

  Future<void> _takeCardPhoto() async {
    if (_isDesktopLaptop) {
      FocusManager.instance.primaryFocus?.unfocus();
      final capturer = widget.webcamPhotoCapturer;
      final ScannedCodeResult? captured;
      if (capturer != null) {
        captured = await capturer(context);
      } else {
        captured = await Navigator.of(context).push<ScannedCodeResult>(
          MaterialPageRoute(
            builder: (_) => CameraScannerScreen(
              captureMode: CameraCaptureMode.takePhoto,
              isDesktopOverride: widget.isDesktopOverride,
            ),
          ),
        );
      }
      if (!mounted || captured == null) return;
      _applyScannedCode(captured);
      return;
    }

    await _importFromSource(CardImportSource.cameraPhoto);
  }

  Future<void> _importFromSource(CardImportSource source) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isImportingMedia = true;
      _statusMessage = null;
    });

    final importer = widget.mediaImporter ?? DeviceMediaImportService();
    final result = await importer.importAndDecode(source);

    if (!mounted) return;
    setState(() => _isImportingMedia = false);

    if (result.status == MediaImportStatus.imported &&
        result.scannedCode != null) {
      _applyScannedCode(
        result.scannedCode!,
        customMessage: result.message,
      );
    } else {
      setState(() => _statusMessage = result.message);
    }
  }

  void _onBarcodeNumberChanged(String value) {
    setState(() {
      if (_autoSyncBarcodeToQr && _inputMode != SlipInputMode.bankTransfer) {
        final cleaned = value.trim();
        if (cleaned.isNotEmpty) {
          _qrPayloadController.text = cleaned;
        }
      }
    });
    _notifyOfflineCache();
  }

  void _openLockedAlbumGuide() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const LockedAlbumGuideSheet(albumName: 'StowSlip'),
    );
  }

  Future<void> _pickExpiryDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final initial = _expiryDate ?? DateTime(now.year + 1, 12, 31);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2099),
    );
    if (picked != null && mounted) {
      setState(() => _expiryDate = picked);
      _notifyOfflineCache();
    }
  }

  void _openAppearanceSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        final fg = Theme.of(sheetContext).colorScheme.onSurface;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Settings — Switch Light/Dark modes',
                  style: TextStyle(
                    color: fg,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                MonochromeButton(
                  label: 'Auto mode',
                  isSelected: widget.themeMode == ThemeMode.system,
                  onPressed: () {
                    widget.onThemeModeChanged(ThemeMode.system);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const SizedBox(height: 10),
                MonochromeButton(
                  label: 'Light mode',
                  isSelected: widget.themeMode == ThemeMode.light,
                  onPressed: () {
                    widget.onThemeModeChanged(ThemeMode.light);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const SizedBox(height: 10),
                MonochromeButton(
                  label: 'Dark mode',
                  isSelected: widget.themeMode == ThemeMode.dark,
                  onPressed: () {
                    widget.onThemeModeChanged(ThemeMode.dark);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final slip = _currentSlip;
    final fg = Theme.of(context).colorScheme.onSurface;

    final bodyContent = SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // LIVE SINGLE-SCREEN SCROLLABLE SLIP PREVIEW
            RepaintBoundary(
              key: _slipBoundaryKey,
              child: EmergencySlipCard(
                slip: slip,
                showPin: _showPin,
                onTogglePin: () => setState(() => _showPin = !_showPin),
              ),
            ),
            const SizedBox(height: 14),

            // FEATURE 8: 100% OFFLINE FULL-SCREEN SCAN VIEW
            MonochromeButton(
              key: const Key('fullscreen_offline_slip_button'),
              label: 'Full-Screen Offline Scan View',
              onPressed: _openFullScreenOfflineView,
            ),
            const SizedBox(height: 10),

            // FEATURE 4 ACTION: SAVE TO ENCRYPTED LOCAL VAULT
            if (widget.onSaveToVault != null) ...[
              MonochromeButton(
                key: const Key('save_to_vault_button'),
                label: _isSavingVault
                    ? 'Encrypting & Saving...'
                    : 'Save to Vault (Encrypted)',
                isSelected: _savedToVault,
                onPressed: _isSavingVault ? null : _saveToVault,
              ),
              const SizedBox(height: 10),
            ],

            // FEATURE 2 ACTIONS: ZERO-EXIF SAVE TO PHOTOS + LOCKED ALBUM GUIDE
                Row(
                  children: [
                    Expanded(
                      child: MonochromeButton(
                        key: const Key('save_to_photos_button'),
                        label: _isSavingPhotos
                            ? 'Saving Zero-EXIF PNG...'
                            : 'Save to Photos (Zero-EXIF)',
                        isSelected: _savedToPhotos,
                        onPressed: _isSavingPhotos ? null : _saveToPhotos,
                      ),
                    ),
                    const SizedBox(width: 10),
                    MonochromeButton(
                      key: const Key('locked_album_guide_button'),
                      label: 'Locked Album Guide',
                      compact: true,
                      onPressed: _openLockedAlbumGuide,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // FEATURE 3 ACTIONS: DOCUMENTS EXPORT (PDF + PNG) & NATIVE PRINT
                Row(
                  children: [
                    Expanded(
                      child: MonochromeButton(
                        key: const Key('export_documents_button'),
                        label: _isExportingDocs
                            ? 'Exporting...'
                            : 'Export Documents',
                        isSelected: _exportedToDocs,
                        onPressed:
                            _isExportingDocs ? null : _exportToDocuments,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: MonochromeButton(
                        key: const Key('print_slip_button'),
                        label: _isPrinting
                            ? 'Opening Print...'
                            : 'Print (${_paperSize.label})',
                        isSelected: _printedSlip,
                        onPressed: _isPrinting ? null : _printEmergencySlip,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Paper size:',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    ...SlipPaperSize.values.map((size) {
                      return MonochromeButton(
                        key: Key('paper_size_${size.name}'),
                        label: size.label,
                        compact: true,
                        isSelected: _paperSize == size,
                        onPressed: () => setState(() => _paperSize = size),
                      );
                    }),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('photos_status_banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: fg, width: 1.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          color: fg,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),

                // FEATURE 5 & 7: SCAN OR IMPORT PHYSICAL GIFT CARD / PRINTED QR
                Text(
                  'Scan or Import Physical Card / QR',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (_isDesktopLaptop) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Laptop webcam ready: hold physical QR paper or a gift '
                    'card barcode in front of your webcam using Live Camera '
                    'Scan or Take Card Photo.',
                    key: const Key('desktop_webcam_hint'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MonochromeButton(
                      key: const Key('scan_live_camera_button'),
                      label: 'Live Camera Scan',
                      compact: true,
                      onPressed:
                          _isImportingMedia ? null : _openLiveCameraScanner,
                    ),
                    MonochromeButton(
                      key: const Key('import_camera_photo_button'),
                      label: CardImportSource.cameraPhoto.label,
                      compact: true,
                      onPressed: _isImportingMedia ? null : _takeCardPhoto,
                    ),
                    MonochromeButton(
                      key: const Key('import_photos_album_button'),
                      label: CardImportSource.photosAlbum.label,
                      compact: true,
                      onPressed: _isImportingMedia
                          ? null
                          : () =>
                              _importFromSource(CardImportSource.photosAlbum),
                    ),
                    MonochromeButton(
                      key: const Key('import_documents_button'),
                      label: CardImportSource.deviceDocuments.label,
                      compact: true,
                      onPressed: _isImportingMedia
                          ? null
                          : () => _importFromSource(
                                CardImportSource.deviceDocuments,
                              ),
                    ),
                    MonochromeButton(
                      key: const Key('import_google_drive_button'),
                      label: CardImportSource.googleDrive.label,
                      compact: true,
                      onPressed: _isImportingMedia
                          ? null
                          : () =>
                              _importFromSource(CardImportSource.googleDrive),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // SECTION 1: DIY INPUT MODE
                Text(
                  '1. Slip Input Mode (Non-Custodial)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SlipInputMode.values.map((mode) {
                    return MonochromeButton(
                      label: mode.label,
                      compact: true,
                      isSelected: _inputMode == mode,
                      onPressed: () {
                        setState(() => _inputMode = mode);
                        _notifyOfflineCache();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                // SECTION 2: CURRENCY COUNTRY CODE + FIXED AMOUNT ($X and Y cents)
                Text(
                  '2. Currency Country Code & Fixed Amount',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CurrencyCountryOption.defaults.map((option) {
                    return MonochromeButton(
                      label: option.shortLabel,
                      compact: true,
                      isSelected:
                          _currency.currencyCode == option.currencyCode &&
                              _currency.countryCode == option.countryCode,
                      onPressed: () {
                        setState(() => _currency = option);
                        _notifyOfflineCache();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: const Key('dollars_input'),
                        controller: _dollarsController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(7),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Whole (${_currency.symbol}X)',
                          hintText: '50',
                        ),
                        onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('cents_input'),
                        controller: _centsController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Cents (00-99)',
                          hintText: '00',
                        ),
                        onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // SECTION 3: EXPIRY DATE (SHOWN BELOW PRICE ABOVE QR CODE)
                Text(
                  '3. Expiry Date (QR Code & Barcode)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MonochromeButton(
                      label: 'Set Expiry Date',
                      compact: true,
                      isSelected: _expiryDate != null,
                      onPressed: _pickExpiryDate,
                    ),
                    MonochromeButton(
                      label: 'No expiry',
                      compact: true,
                      isSelected: _expiryDate == null,
                      onPressed: () {
                        setState(() => _expiryDate = null);
                        _notifyOfflineCache();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // SECTION 4: QR CODE PAYLOAD INPUT
                Text(
                  '4. QR Code Payload',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                if (_inputMode == SlipInputMode.bankTransfer) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: BankQrStandard.values.map((std) {
                      return MonochromeButton(
                        label: std.label,
                        compact: true,
                        isSelected: _bankStandard == std,
                        onPressed: () {
                          setState(() => _bankStandard = std);
                          _notifyOfflineCache();
                        },
                      );
                    }).toList(),
                  ),
                  if (_bankCurrencyError != null) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _bankCurrencyError!,
                        key: const Key('bank_currency_error'),
                        style: TextStyle(
                          color: fg,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('payee_id_input'),
                    controller: _payeeIdController,
                    decoration: InputDecoration(
                      labelText: _bankStandard == BankQrStandard.auPayId
                          ? 'PayID (Email / Phone / ABN)'
                          : _bankStandard == BankQrStandard.sepaEpc
                              ? 'IBAN'
                              : 'UPI ID (e.g. name@bank)',
                    ),
                    onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _payeeNameController,
                    decoration: const InputDecoration(labelText: 'Payee Name'),
                    onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _referenceController,
                    decoration: const InputDecoration(
                      labelText: 'Payment Reference',
                    ),
                    onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                  ),
                ] else
                  TextField(
                    key: const Key('qr_payload_input'),
                    controller: _qrPayloadController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Voucher / Payment QR Payload',
                      hintText: 'Paste gift card QR text or payment link',
                    ),
                    onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                  ),
                const SizedBox(height: 20),

                // SECTION 5: 1D RETAIL BARCODE (BELOW QR CODE)
                Text(
                  '5. 1D Retail Barcode (Banks, Supermarkets & Pharmacies)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: RetailBarcodeType.values.map((type) {
                    return MonochromeButton(
                      label: type.label,
                      compact: true,
                      isSelected: _barcodeType == type,
                      onPressed: () {
                        setState(() => _barcodeType = type);
                        _notifyOfflineCache();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                MonochromeButton(
                  key: const Key('auto_sync_barcode_toggle'),
                  label: 'Auto-Convert Typed Barcode to QR + Barcode',
                  compact: true,
                  isSelected: _autoSyncBarcodeToQr,
                  onPressed: () {
                    setState(() {
                      _autoSyncBarcodeToQr = !_autoSyncBarcodeToQr;
                      if (_autoSyncBarcodeToQr &&
                          _inputMode != SlipInputMode.bankTransfer &&
                          _barcodeController.text.trim().isNotEmpty) {
                        _qrPayloadController.text =
                            _barcodeController.text.trim();
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('barcode_data_input'),
                  controller: _barcodeController,
                  decoration: InputDecoration(
                    labelText: 'Barcode Number (${_barcodeType.label})',
                    helperText: _autoSyncBarcodeToQr
                        ? '${_barcodeType.hint} · Auto-syncing to both QR & Barcode'
                        : _barcodeType.hint,
                    errorText: slip.validateBarcodeData(),
                  ),
                  onChanged: _onBarcodeNumberChanged,
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('barcode_pin_input'),
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Optional Gift Card PIN (Masked by Default)',
                  ),
                  onChanged: (_) {
                          setState(() {});
                          _notifyOfflineCache();
                        },
                ),
                const SizedBox(height: 20),

                // SECTION 6: EMERGENCY CATEGORY TAG
                Text(
                  '6. Emergency Purpose Tag',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: EmergencyCategory.values.map((cat) {
                    return MonochromeButton(
                      label: cat.label,
                      compact: true,
                      isSelected: _category == cat,
                      onPressed: () {
                        setState(() => _category = cat);
                        _notifyOfflineCache();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 28),

                // LEGAL & TRADEMARK ATTRIBUTION FOOTER
                Divider(color: fg, thickness: 1),
                const SizedBox(height: 12),
                Text(
                  'Non-Custodial Utility: StowSlip formats and displays your '
                  'existing payment or prepaid voucher codes locally on-device. '
                  'StowSlip does not hold, transmit, or clear funds.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'QR Code is a registered trademark of DENSO WAVE INCORPORATED.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        );

    if (!widget.showAppBar) {
      return KeyboardDismissWrapper(child: bodyContent);
    }

    return KeyboardDismissWrapper(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('StowSlip'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: MonochromeButton(
                label: 'Appearance',
                compact: true,
                onPressed: _openAppearanceSheet,
              ),
            ),
          ],
        ),
        body: bodyContent,
      ),
    );
  }
}
