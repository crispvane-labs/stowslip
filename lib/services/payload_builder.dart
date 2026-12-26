import '../models/emergency_slip.dart';

/// Pure, deterministic non-custodial QR payload builders for standard bank
/// transfer request formats. Never holds, transmits, or clears funds.
class PayloadBuilder {
  /// Returns why [standard] cannot be used with [currency], or null if it can.
  /// SEPA Credit Transfer QR codes are EUR-only and UPI is INR-only; a QR in
  /// any other currency is rejected (or misread) by banking apps.
  static String? currencyMismatch({
    required BankQrStandard standard,
    required CurrencyCountryOption currency,
  }) {
    switch (standard) {
      case BankQrStandard.sepaEpc:
        return currency.currencyCode == 'EUR'
            ? null
            : 'EU SEPA EPC QR codes only support EUR. Select Eurozone (EUR).';
      case BankQrStandard.upi:
        return currency.currencyCode == 'INR'
            ? null
            : 'IN UPI QR codes only support INR. Select India (INR).';
      case BankQrStandard.auPayId:
        return null;
    }
  }

  /// Line-based formats must not contain line breaks inside a field.
  static String _singleLine(String value) =>
      value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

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
    final id = _singleLine(payeeIdentifier);
    if (id.isEmpty) return '';
    if (currencyMismatch(standard: standard, currency: currency) != null) {
      return '';
    }

    final cleanName = _singleLine(payeeName);
    final name = cleanName.isEmpty ? 'Emergency Reserve' : cleanName;
    final safeDollars = dollars < 0 ? 0 : dollars;
    final safeCents = cents.clamp(0, 99);
    final amount = '$safeDollars.${safeCents.toString().padLeft(2, '0')}';
    final cleanRef = _singleLine(reference);
    final ref = cleanRef.isEmpty ? 'Emergency Reserve' : cleanRef;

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
