import 'package:barcode_widget/barcode_widget.dart';

/// DIY input modes supported by Model A (Non-Custodial Local-First).
enum SlipInputMode {
  giftCard('Gift Card / Voucher'),
  bankTransfer('Bank Transfer QR'),
  customPayload('Custom Payload');

  const SlipInputMode(this.label);
  final String label;
}

/// Supported open-standard bank transfer QR formats (non-custodial).
enum BankQrStandard {
  auPayId('AU PayID / NPP'),
  sepaEpc('EU SEPA EPC'),
  upi('IN UPI');

  const BankQrStandard(this.label);
  final String label;
}

/// Supported 1D retail barcode symbologies used by banks, supermarkets,
/// and pharmacies for gift cards and prepaid vouchers.
enum RetailBarcodeType {
  code128('Code 128', 'Alphanumeric / numeric (most gift cards)'),
  ean13('EAN-13', '12 or 13 digits (supermarket / pharmacy)'),
  upcA('UPC-A', '11 or 12 digits (North American retail)'),
  itf('ITF (2 of 5)', 'Even number of digits (vouchers / slips)'),
  code39('Code 39', 'Uppercase letters, digits & - . \$ / + %');

  const RetailBarcodeType(this.label, this.hint);
  final String label;
  final String hint;

  Barcode toBarcode() {
    switch (this) {
      case RetailBarcodeType.code128:
        return Barcode.code128();
      case RetailBarcodeType.ean13:
        return Barcode.ean13();
      case RetailBarcodeType.upcA:
        return Barcode.upcA();
      case RetailBarcodeType.itf:
        return Barcode.itf();
      case RetailBarcodeType.code39:
        return Barcode.code39();
    }
  }
}

/// Emergency purpose tags for quick identification during power/network outages.
enum EmergencyCategory {
  food('Food'),
  bottledWater('Bottled Water'),
  medicine('Medicine'),
  general('Emergency Reserve');

  const EmergencyCategory(this.label);
  final String label;
}

/// ISO-3166 country + ISO-4217 currency descriptor.
class CurrencyCountryOption {
  const CurrencyCountryOption({
    required this.countryCode,
    required this.currencyCode,
    required this.symbol,
    required this.displayName,
  });

  final String countryCode;
  final String currencyCode;
  final String symbol;
  final String displayName;

  String get shortLabel => '$countryCode · $currencyCode';

  static const List<CurrencyCountryOption> defaults = [
    CurrencyCountryOption(
      countryCode: 'AU',
      currencyCode: 'AUD',
      symbol: '\$',
      displayName: 'Australia (AUD)',
    ),
    CurrencyCountryOption(
      countryCode: 'US',
      currencyCode: 'USD',
      symbol: '\$',
      displayName: 'United States (USD)',
    ),
    CurrencyCountryOption(
      countryCode: 'NZ',
      currencyCode: 'NZD',
      symbol: '\$',
      displayName: 'New Zealand (NZD)',
    ),
    CurrencyCountryOption(
      countryCode: 'GB',
      currencyCode: 'GBP',
      symbol: '£',
      displayName: 'United Kingdom (GBP)',
    ),
    CurrencyCountryOption(
      countryCode: 'EU',
      currencyCode: 'EUR',
      symbol: '€',
      displayName: 'Eurozone (EUR)',
    ),
    CurrencyCountryOption(
      countryCode: 'CA',
      currencyCode: 'CAD',
      symbol: '\$',
      displayName: 'Canada (CAD)',
    ),
    CurrencyCountryOption(
      countryCode: 'SG',
      currencyCode: 'SGD',
      symbol: '\$',
      displayName: 'Singapore (SGD)',
    ),
    CurrencyCountryOption(
      countryCode: 'IN',
      currencyCode: 'INR',
      symbol: '₹',
      displayName: 'India (INR)',
    ),
  ];
}

/// Immutable model representing a single StowSlip emergency QR + 1D barcode card.
class EmergencySlip {
  const EmergencySlip({
    required this.inputMode,
    required this.currency,
    required this.dollars,
    required this.cents,
    required this.qrPayload,
    this.barcodeData = '',
    this.barcodeType = RetailBarcodeType.code128,
    this.barcodePin = '',
    this.expiryDate,
    this.category = EmergencyCategory.food,
  });

  final SlipInputMode inputMode;
  final CurrencyCountryOption currency;
  final int dollars;
  final int cents;
  final String qrPayload;
  final String barcodeData;
  final RetailBarcodeType barcodeType;
  final String barcodePin;
  final DateTime? expiryDate;
  final EmergencyCategory category;

  /// Formats exact amount as `<COUNTRY> · <CURRENCY> <SYMBOL>X and YY cents`.
  String get formattedPriceCaption {
    final safeDollars = dollars < 0 ? 0 : dollars;
    final safeCents = cents.clamp(0, 99);
    final paddedCents = safeCents.toString().padLeft(2, '0');
    final centWord = safeCents == 1 ? 'cent' : 'cents';
    return '${currency.countryCode} · ${currency.currencyCode} '
        '${currency.symbol}$safeDollars and $paddedCents $centWord';
  }

  /// Formats decimal numeric amount (e.g., `50.00`) for payment QR standards.
  String get decimalAmount {
    final safeDollars = dollars < 0 ? 0 : dollars;
    final safeCents = cents.clamp(0, 99);
    return '$safeDollars.${safeCents.toString().padLeft(2, '0')}';
  }

  /// Formats expiry date shown directly below the top price header.
  String get formattedExpiryLabel {
    if (expiryDate == null) {
      return 'Expiry (QR & Barcode): No expiry';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final d = expiryDate!;
    final day = d.day.toString().padLeft(2, '0');
    final month = months[d.month - 1];
    return 'Expires (QR & Barcode): $day $month ${d.year}';
  }

  /// Returns true when an expiry date is set and is strictly before today.
  bool isExpiredAt(DateTime referenceDate) {
    if (expiryDate == null) return false;
    final today = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );
    final exp = DateTime(expiryDate!.year, expiryDate!.month, expiryDate!.day);
    return exp.isBefore(today);
  }

  bool get hasQrPayload => qrPayload.trim().isNotEmpty;

  bool get hasBarcodeData => barcodeData.trim().isNotEmpty;

  /// Validates the 1D barcode data against the selected retail symbology.
  String? validateBarcodeData() {
    final raw = barcodeData.trim();
    if (raw.isEmpty) return null;
    final bc = barcodeType.toBarcode();
    if (!bc.isValid(raw)) {
      return 'Invalid ${barcodeType.label} format (${barcodeType.hint}).';
    }
    return null;
  }

  /// Formats human-readable barcode digits in clean 4-character groups for easy
  /// manual cashier entry when a printed/screen barcode cannot be scanned.
  String get formattedBarcodeNumber {
    final cleaned = barcodeData.trim();
    if (cleaned.length <= 4) return cleaned;
    final buffer = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(cleaned[i]);
    }
    return buffer.toString();
  }
}
