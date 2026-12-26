import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';
import '../models/emergency_slip.dart';
import '../theme/stowslip_theme.dart';

/// High-contrast scannable emergency slip card rendered on a single scrollable
/// phone screen and reused for zero-EXIF image/PDF printing.
///
/// Always uses pure black (#000000) ink on pure white (#FFFFFF) card surface
/// even in Dark Mode so retail POS and banking scanners never fail on inverted
/// codes.
///
/// Strict vertical layout order:
///   1. Top Header: Price & currency country code
///   2. Directly below price: Expiry date of QR code and barcode
///   3. Center: ISO/IEC 18004 ECC-H QR code (with 4-module quiet zone)
///   4. Below QR code: 1D retail barcode
///   5. Directly below barcode: Human-readable barcode numbers (+ optional PIN)
///   6. Bottom Footer: Currency/amount info text + emergency tag + cash notice
class EmergencySlipCard extends StatelessWidget {
  const EmergencySlipCard({
    super.key,
    required this.slip,
    this.showPin = false,
    this.onTogglePin,
    this.referenceDate,
  });

  final EmergencySlip slip;
  final bool showPin;
  final VoidCallback? onTogglePin;
  final DateTime? referenceDate;

  static const Key topPriceKey = Key('slip_top_price');
  static const Key topExpiryKey = Key('slip_top_expiry');
  static const Key qrCodeKey = Key('slip_qr_code');
  static const Key barcodeKey = Key('slip_retail_barcode');
  static const Key barcodeNumberKey = Key('slip_barcode_number');
  static const Key bottomCaptionKey = Key('slip_bottom_caption');

  @override
  Widget build(BuildContext context) {
    final now = referenceDate ?? DateTime.now();
    final isExpired = slip.isExpiredAt(now);
    final barcodeError = slip.validateBarcodeData();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: StowSlipTheme.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? StowSlipTheme.pureWhite
              : StowSlipTheme.pureBlack,
          width: 2.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. TOP: Price & currency country code (above top of QR code)
          Semantics(
            header: true,
            child: Text(
              slip.formattedPriceCaption,
              key: topPriceKey,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: StowSlipTheme.pureBlack,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // 2. DIRECTLY BELOW PRICE: Expiry date of QR code and barcode
          Container(
            key: topExpiryKey,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isExpired
                  ? StowSlipTheme.pureBlack
                  : StowSlipTheme.pureWhite,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: StowSlipTheme.pureBlack, width: 1.5),
            ),
            child: Text(
              isExpired
                  ? 'EXPIRED — ${slip.formattedExpiryLabel}'
                  : slip.formattedExpiryLabel,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isExpired
                    ? StowSlipTheme.pureWhite
                    : StowSlipTheme.pureBlack,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 3. CENTER: ISO/IEC 18004 ECC-H QR Code (4-module quiet zone)
          if (slip.hasQrPayload)
            Container(
              key: qrCodeKey,
              color: StowSlipTheme.pureWhite,
              padding: const EdgeInsets.all(14),
              child: Semantics(
                label: 'Emergency QR code for ${slip.formattedPriceCaption}',
                image: true,
                child: BarcodeWidget(
                  barcode: Barcode.qrCode(
                    errorCorrectLevel: BarcodeQRCorrectionLevel.high,
                  ),
                  data: slip.qrPayload.trim(),
                  width: 220,
                  height: 220,
                  color: StowSlipTheme.pureBlack,
                  backgroundColor: StowSlipTheme.pureWhite,
                  drawText: false,
                ),
              ),
            )
          else
            Container(
              key: qrCodeKey,
              width: 220,
              height: 220,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: StowSlipTheme.pureWhite,
                border: Border.all(color: StowSlipTheme.pureBlack, width: 1.5),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(16),
              child: const Text(
                'Enter or paste a QR payload to render your emergency QR code.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: StowSlipTheme.pureBlack,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

          // 4. BELOW QR CODE: 1D Retail Barcode + Human-Readable Barcode Numbers
          if (slip.hasBarcodeData) ...[
            const SizedBox(height: 18),
            const Divider(
              color: StowSlipTheme.pureBlack,
              thickness: 1.5,
              height: 1,
            ),
            const SizedBox(height: 16),
            Text(
              '1D BARCODE (${slip.barcodeType.label.toUpperCase()})',
              style: const TextStyle(
                color: StowSlipTheme.pureBlack,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            if (barcodeError != null)
              Container(
                key: barcodeKey,
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StowSlipTheme.pureWhite,
                  border: Border.all(
                    color: StowSlipTheme.pureBlack,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  barcodeError,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: StowSlipTheme.pureBlack,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else ...[
              Container(
                key: barcodeKey,
                color: StowSlipTheme.pureWhite,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Semantics(
                  label:
                      '${slip.barcodeType.label} barcode ${slip.barcodeData.trim()}',
                  image: true,
                  child: BarcodeWidget(
                    barcode: slip.barcodeType.toBarcode(),
                    data: slip.barcodeData.trim(),
                    width: double.infinity,
                    height: 84,
                    color: StowSlipTheme.pureBlack,
                    backgroundColor: StowSlipTheme.pureWhite,
                    drawText: false,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // 5. DIRECTLY BELOW BARCODE: Human-readable barcode numbers
              SelectableText(
                slip.formattedBarcodeNumber,
                key: barcodeNumberKey,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: StowSlipTheme.pureBlack,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Courier',
                  letterSpacing: 1.4,
                ),
              ),
            ],
            if (slip.barcodePin.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Semantics(
                container: true,
                button: true,
                label: showPin ? 'Hide card PIN' : 'Reveal card PIN',
                onTap: onTogglePin,
                child: FocusableActionDetector(
                  enabled: onTogglePin != null,
                  mouseCursor: SystemMouseCursors.click,
                  actions: <Type, Action<Intent>>{
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        onTogglePin?.call();
                        return null;
                      },
                    ),
                  },
                  child: GestureDetector(
                    onTap: onTogglePin,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: StowSlipTheme.pureWhite,
                        border: Border.all(
                          color: StowSlipTheme.pureBlack,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        showPin
                            ? 'PIN: ${slip.barcodePin.trim()} (Tap to hide)'
                            : 'PIN: •••• (Tap to reveal)',
                        style: const TextStyle(
                          color: StowSlipTheme.pureBlack,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],

          const SizedBox(height: 18),
          const Divider(
            color: StowSlipTheme.pureBlack,
            thickness: 1.5,
            height: 1,
          ),
          const SizedBox(height: 14),

          // 6. BOTTOM FOOTER: Info text (currency country code $X and Y cents)
          Text(
            slip.formattedPriceCaption,
            key: bottomCaptionKey,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: StowSlipTheme.pureBlack,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: StowSlipTheme.pureBlack,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'EMERGENCY USE: ${slip.category.label.toUpperCase()}',
              style: const TextStyle(
                color: StowSlipTheme.pureWhite,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Treat as physical cash — anyone who scans this slip may redeem it.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: StowSlipTheme.pureBlack,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
