import 'dart:typed_data';
import 'package:barcode_widget/barcode_widget.dart' as bw;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/emergency_slip.dart';

enum SlipPaperSize {
  a4('A4'),
  letter('US Letter');

  const SlipPaperSize(this.label);
  final String label;

  PdfPageFormat toPageFormat() {
    switch (this) {
      case SlipPaperSize.a4:
        return PdfPageFormat.a4;
      case SlipPaperSize.letter:
        return PdfPageFormat.letter;
    }
  }
}

/// Generates a crisp, monochrome, zero-PII vector PDF of an EmergencySlip
/// suitable for home printing on A4 or US Letter paper with wallet cut lines.
class PdfPrintService {
  /// The built-in PDF fonts only cover Latin-1. A currency symbol outside it
  /// (the euro or rupee sign) would otherwise be dropped from the printed
  /// amount without warning, so it is spelled out instead.
  static String printSafe(String text) {
    final buf = StringBuffer();
    for (final rune in text.runes) {
      if (rune == 0x20AC) {
        buf.write('EUR ');
      } else if (rune == 0x20B9) {
        buf.write('INR ');
      } else if (rune <= 0xFF) {
        buf.writeCharCode(rune);
      } else {
        buf.write('?');
      }
    }
    return buf.toString();
  }

  static Future<Uint8List> buildEmergencySlipPdf({
    required EmergencySlip slip,
    SlipPaperSize paperSize = SlipPaperSize.a4,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final isExpired = slip.isExpiredAt(now);
    final barcodeError = slip.validateBarcodeData();

    final doc = pw.Document(
      title: 'StowSlip Emergency Slip',
      author: 'StowSlip',
      creator: 'StowSlip',
      producer: 'StowSlip',
    );

    doc.addPage(
      pw.Page(
        pageFormat: paperSize.toPageFormat(),
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                'STOWSLIP - PRINTABLE EMERGENCY FUNDS SLIP',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.black,
                  letterSpacing: 1.0,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Cut along the outer border and fold into your wallet or emergency kit.',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.black,
                ),
              ),
              pw.SizedBox(height: 18),

              // Wallet-friendly cut-out card frame (pure #000000 on #FFFFFF)
              pw.Container(
                width: 340,
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 20,
                ),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(
                    color: PdfColors.black,
                    width: 1.5,
                    style: pw.BorderStyle.dashed,
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    // 1. TOP: Price & currency country code
                    pw.Text(
                      printSafe(slip.formattedPriceCaption),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 6),

                    // 2. DIRECTLY BELOW PRICE: Expiry date
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        color: isExpired ? PdfColors.black : PdfColors.white,
                        border: pw.Border.all(
                          color: PdfColors.black,
                          width: 1.2,
                        ),
                      ),
                      child: pw.Text(
                        isExpired
                            ? 'EXPIRED - ${slip.formattedExpiryLabel}'
                            : slip.formattedExpiryLabel,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: isExpired ? PdfColors.white : PdfColors.black,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 16),

                    // 3. CENTER: Vector ISO/IEC 18004 ECC-H QR Code
                    if (slip.hasQrPayload)
                      pw.Container(
                        color: PdfColors.white,
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.BarcodeWidget(
                          barcode: bw.Barcode.qrCode(
                            errorCorrectLevel:
                                bw.BarcodeQRCorrectionLevel.high,
                          ),
                          data: slip.qrPayload.trim(),
                          width: 170,
                          height: 170,
                          color: PdfColors.black,
                          backgroundColor: PdfColors.white,
                          drawText: false,
                        ),
                      ),

                    // 4. BELOW QR CODE: Vector 1D Retail Barcode + Numbers Below
                    if (slip.hasBarcodeData && barcodeError == null) ...[
                      pw.SizedBox(height: 14),
                      pw.Divider(color: PdfColors.black, thickness: 1),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        '1D BARCODE (${slip.barcodeType.label.toUpperCase()})',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Container(
                        color: PdfColors.white,
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: pw.BarcodeWidget(
                          barcode: slip.barcodeType.toBarcode(),
                          data: slip.barcodeData.trim(),
                          width: 260,
                          height: 64,
                          color: PdfColors.black,
                          backgroundColor: PdfColors.white,
                          drawText: false,
                        ),
                      ),
                      pw.SizedBox(height: 5),
                      // 5. DIRECTLY BELOW BARCODE: Human-readable barcode numbers
                      pw.Text(
                        printSafe(slip.formattedBarcodeNumber),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: pw.Font.courierBold(),
                          fontSize: 12,
                          color: PdfColors.black,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],

                    pw.SizedBox(height: 14),
                    pw.Divider(color: PdfColors.black, thickness: 1),
                    pw.SizedBox(height: 10),

                    // 6. BOTTOM FOOTER: Info text ($X and Y cents) + emergency tag
                    pw.Text(
                      printSafe(slip.formattedPriceCaption),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 5),
                    pw.Container(
                      color: PdfColors.black,
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: pw.Text(
                        'EMERGENCY USE: ${slip.category.label.toUpperCase()}',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      'Treat as physical cash - anyone who scans this slip may redeem it.',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.black,
                      ),
                    ),
                  ],
                ),
              ),

              pw.Spacer(),
              pw.Text(
                'QR Code is a registered trademark of DENSO WAVE INCORPORATED.',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.black,
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }
}
