import '../models/emergency_slip.dart';

/// Pure, deterministic non-custodial QR payload builders for standard bank
/// transfer request formats. Never holds, transmits, or clears funds.
class PayloadBuilder {
  /// Builds an open-standard fixed-amount payment QR payload string.
  static String buildBankTransferPayload({
    required BankQrStandard standard,
    required String payeeIdentifier,
    required String payeeName,
    required CurrencyCountryOption currency,
    required int dollars,
    required int cents,
    String reference = 'Emergency Reserve',
  }) {
    final id = payeeIdentifier.trim();
    if (id.isEmpty) return '';

    final name = payeeName.trim().isEmpty ? 'Emergency Reserve' : payeeName.trim();
    final safeDollars = dollars < 0 ? 0 : dollars;
    final safeCents = cents.clamp(0, 99);
    final amount = '$safeDollars.${safeCents.toString().padLeft(2, '0')}';
    final ref = reference.trim().isEmpty ? 'Emergency Reserve' : reference.trim();

    switch (standard) {
      case BankQrStandard.auPayId:
        // Structured Australian PayID / NPP payment-request reference string.
        return 'payid:$id?currency=${currency.currencyCode}&amount=$amount'
            '&name=${Uri.encodeComponent(name)}'
            '&ref=${Uri.encodeComponent(ref)}';

      case BankQrStandard.sepaEpc:
        // European Payments Council (EPC069-12) QR Code v002 payload.
        return [
          'BCD',
          '002',
          '1',
          'SCT',
          '',
          name,
          id.replaceAll(' ', '').toUpperCase(),
          '${currency.currencyCode}$amount',
          '',
          '',
          ref,
        ].join('\n');

      case BankQrStandard.upi:
        // NPCI UPI deep-link QR payload.
        return 'upi://pay?pa=${Uri.encodeComponent(id)}'
            '&pn=${Uri.encodeComponent(name)}'
            '&am=$amount'
            '&cu=${currency.currencyCode}'
            '&tn=${Uri.encodeComponent(ref)}';
    }
  }
}
