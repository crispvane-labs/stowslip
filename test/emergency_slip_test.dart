import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/services/payload_builder.dart';
import 'package:stowslip/widgets/emergency_slip_card.dart';
import 'package:stowslip/widgets/monochrome_button.dart';

void main() {
  group('EmergencySlip formatting & validation', () {
    test('formats currency country code with dollars and padded cents', () {
      const slip = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption(
          countryCode: 'AU',
          currencyCode: 'AUD',
          symbol: '\$',
          displayName: 'Australia (AUD)',
        ),
        dollars: 50,
        cents: 5,
        qrPayload: 'TEST-QR',
      );
      expect(slip.formattedPriceCaption, 'AU · AUD \$50 and 05 cents');
      expect(slip.decimalAmount, '50.05');
    });

    test('uses singular cent for 1 cent and clamps out-of-range values', () {
      const slip = EmergencySlip(
        inputMode: SlipInputMode.customPayload,
        currency: CurrencyCountryOption(
          countryCode: 'US',
          currencyCode: 'USD',
          symbol: '\$',
          displayName: 'United States (USD)',
        ),
        dollars: -5,
        cents: 1,
        qrPayload: 'TEST-QR',
      );
      expect(slip.formattedPriceCaption, 'US · USD \$0 and 01 cent');
    });

    test('formats expiry date and detects expired slips accurately', () {
      final slip = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption.defaults.first,
        dollars: 25,
        cents: 0,
        qrPayload: 'TEST-QR',
        expiryDate: DateTime(2026, 12, 31),
      );
      expect(slip.formattedExpiryLabel, 'Expires (QR & Barcode): 31 Dec 2026');
      expect(slip.isExpiredAt(DateTime(2026, 12, 26)), isFalse);
      expect(slip.isExpiredAt(DateTime(2027, 1, 1)), isTrue);
    });

    test('validates retail 1D barcode symbologies and groups digits', () {
      const validEan = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption(
          countryCode: 'AU',
          currencyCode: 'AUD',
          symbol: '\$',
          displayName: 'Australia (AUD)',
        ),
        dollars: 40,
        cents: 0,
        qrPayload: 'TEST-QR',
        barcodeData: '9312345678901',
        barcodeType: RetailBarcodeType.code128,
      );
      expect(validEan.validateBarcodeData(), isNull);
      expect(validEan.formattedBarcodeNumber, '9312 3456 7890 1');

      const invalidEan13 = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption(
          countryCode: 'AU',
          currencyCode: 'AUD',
          symbol: '\$',
          displayName: 'Australia (AUD)',
        ),
        dollars: 40,
        cents: 0,
        qrPayload: 'TEST-QR',
        barcodeData: '123',
        barcodeType: RetailBarcodeType.ean13,
      );
      expect(invalidEan13.validateBarcodeData(), isNotNull);
    });
  });

  group('PayloadBuilder open-standard bank QRs', () {
    test('builds AU PayID, SEPA EPC, and UPI fixed-amount payloads', () {
      final au = CurrencyCountryOption.defaults.first;
      final payId = PayloadBuilder.buildBankTransferPayload(
        standard: BankQrStandard.auPayId,
        payeeIdentifier: 'reserve@example.org',
        payeeName: 'Emergency',
        currency: au,
        dollars: 75,
        cents: 50,
      );
      expect(payId, contains('payid:reserve@example.org'));
      expect(payId, contains('currency=AUD'));
      expect(payId, contains('amount=75.50'));

      final sepa = PayloadBuilder.buildBankTransferPayload(
        standard: BankQrStandard.sepaEpc,
        payeeIdentifier: 'DE89370400440532013000',
        payeeName: 'Emergency',
        currency: CurrencyCountryOption.defaults[4],
        dollars: 100,
        cents: 0,
      );
      expect(sepa, startsWith('BCD\n002\n1\nSCT'));
      expect(sepa, contains('EUR100.00'));

      final upi = PayloadBuilder.buildBankTransferPayload(
        standard: BankQrStandard.upi,
        payeeIdentifier: 'user@upi',
        payeeName: 'Emergency',
        currency: CurrencyCountryOption.defaults
            .firstWhere((c) => c.currencyCode == 'INR'),
        dollars: 20,
        cents: 25,
      );
      expect(upi, startsWith('upi://pay?pa=user%40upi'));
      expect(upi, contains('cu=INR'));
      expect(upi, contains('am=20.25'));
    });
  });

  group('MonochromeButton & EmergencySlipCard UI tests', () {
    test('MonochromeButton prepends tick when selected without duplicating', () {
      expect(
        MonochromeButton.formatLabel('Auto mode', isSelected: false),
        'Auto mode',
      );
      expect(
        MonochromeButton.formatLabel('Auto mode', isSelected: true),
        '✓ Auto mode',
      );
      expect(
        MonochromeButton.formatLabel('✓ Auto mode', isSelected: true),
        '✓ Auto mode',
      );
    });

    testWidgets(
      'verifies exact vertical order: Top Price -> Expiry -> QR -> 1D Barcode -> Barcode Numbers -> Bottom Caption',
      (tester) async {
        await tester.pumpWidget(
          const StowSlipApp(initialThemeMode: ThemeMode.light),
        );
        await tester.pumpAndSettle();

        final topPriceY =
            tester.getTopLeft(find.byKey(EmergencySlipCard.topPriceKey)).dy;
        final topExpiryY =
            tester.getTopLeft(find.byKey(EmergencySlipCard.topExpiryKey)).dy;
        final qrY =
            tester.getTopLeft(find.byKey(EmergencySlipCard.qrCodeKey)).dy;
        final barcodeY =
            tester.getTopLeft(find.byKey(EmergencySlipCard.barcodeKey)).dy;
        final barcodeNumberY = tester
            .getTopLeft(find.byKey(EmergencySlipCard.barcodeNumberKey))
            .dy;
        final bottomCaptionY = tester
            .getTopLeft(find.byKey(EmergencySlipCard.bottomCaptionKey))
            .dy;

        expect(topPriceY, lessThan(topExpiryY));
        expect(topExpiryY, lessThan(qrY));
        expect(qrY, lessThan(barcodeY));
        expect(barcodeY, lessThan(barcodeNumberY));
        expect(barcodeNumberY, lessThan(bottomCaptionY));

        // Verify barcode numbers are visible directly below the barcode.
        expect(find.text('9312 3456 7890 1'), findsOneWidget);
        // Verify DENSO WAVE trademark attribution is present.
        expect(
          find.text(
            'QR Code is a registered trademark of DENSO WAVE INCORPORATED.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('updates top & bottom captions dynamically when amount changes',
        (tester) async {
      await tester.pumpWidget(
        const StowSlipApp(initialThemeMode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('dollars_input')), '125');
      await tester.enterText(find.byKey(const Key('cents_input')), '75');
      await tester.pumpAndSettle();

      expect(find.text('AU · AUD \$125 and 75 cents'), findsNWidgets(2));
    });
  });
}
