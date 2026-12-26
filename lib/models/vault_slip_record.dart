import 'emergency_slip.dart';

/// Persistent local record stored inside StowSlip's encrypted on-device vault.
class VaultSlipRecord {
  const VaultSlipRecord({
    required this.id,
    required this.title,
    required this.slip,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final EmergencySlip slip;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Builds structured field map for `BooleanSearchQuery` field qualifiers
  /// (`currency:`, `country:`, `tag:`, `expires:`, `barcode:`, `mode:`, `amount:`).
  Map<String, String> toSearchFields() {
    final expStr = slip.expiryDate == null
        ? 'none no expiry'
        : '${slip.expiryDate!.year}-'
            '${slip.expiryDate!.month.toString().padLeft(2, '0')}-'
            '${slip.expiryDate!.day.toString().padLeft(2, '0')} '
            '${slip.formattedExpiryLabel}';
    return {
      'currency': slip.currency.currencyCode,
      'country': slip.currency.countryCode,
      'tag': slip.category.label,
      'expires': expStr,
      'barcode': '${slip.barcodeData} ${slip.barcodeType.label}',
      'mode': slip.inputMode.label,
      'amount': '${slip.decimalAmount} ${slip.formattedPriceCaption}',
    };
  }

  /// Concatenated searchable text for full-text Boolean & NEAR/n queries.
  String toSearchableText() {
    return [
      title,
      slip.formattedPriceCaption,
      slip.decimalAmount,
      slip.currency.displayName,
      slip.formattedExpiryLabel,
      slip.category.label,
      slip.inputMode.label,
      slip.barcodeType.label,
      slip.barcodeData,
      slip.qrPayload,
    ].join(' ');
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'inputMode': slip.inputMode.name,
      'countryCode': slip.currency.countryCode,
      'currencyCode': slip.currency.currencyCode,
      'currencySymbol': slip.currency.symbol,
      'currencyDisplayName': slip.currency.displayName,
      'dollars': slip.dollars,
      'cents': slip.cents,
      'qrPayload': slip.qrPayload,
      'barcodeData': slip.barcodeData,
      'barcodeType': slip.barcodeType.name,
      'barcodePin': slip.barcodePin,
      'expiryDate': slip.expiryDate?.toIso8601String(),
      'category': slip.category.name,
    };
  }

  factory VaultSlipRecord.fromJson(Map<String, dynamic> json) {
    final inputMode = SlipInputMode.values.firstWhere(
      (e) => e.name == json['inputMode'],
      orElse: () => SlipInputMode.giftCard,
    );
    final barcodeType = RetailBarcodeType.values.firstWhere(
      (e) => e.name == json['barcodeType'],
      orElse: () => RetailBarcodeType.code128,
    );
    final category = EmergencyCategory.values.firstWhere(
      (e) => e.name == json['category'],
      orElse: () => EmergencyCategory.food,
    );
    final currency = CurrencyCountryOption(
      countryCode: (json['countryCode'] as String?) ?? 'AU',
      currencyCode: (json['currencyCode'] as String?) ?? 'AUD',
      symbol: (json['currencySymbol'] as String?) ?? '\$',
      displayName: (json['currencyDisplayName'] as String?) ?? 'Australia (AUD)',
    );
    final rawExp = json['expiryDate'] as String?;

    return VaultSlipRecord(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Emergency Slip',
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ??
          DateTime.now(),
      slip: EmergencySlip(
        inputMode: inputMode,
        currency: currency,
        dollars: (json['dollars'] as num?)?.toInt() ?? 0,
        cents: (json['cents'] as num?)?.toInt() ?? 0,
        qrPayload: (json['qrPayload'] as String?) ?? '',
        barcodeData: (json['barcodeData'] as String?) ?? '',
        barcodeType: barcodeType,
        barcodePin: (json['barcodePin'] as String?) ?? '',
        expiryDate: rawExp == null ? null : DateTime.tryParse(rawExp),
        category: category,
      ),
    );
  }
}
