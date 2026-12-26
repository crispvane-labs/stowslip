import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/models/vault_slip_record.dart';
import 'package:stowslip/screens/help_screen.dart';
import 'package:stowslip/services/biometric_auth_service.dart';
import 'package:stowslip/services/boolean_search_parser.dart';
import 'package:stowslip/services/vault_storage_service.dart';

class _FakeBiometricAuth implements BiometricAuthService {
  _FakeBiometricAuth({required this.result});

  BiometricAuthResult result;
  int calls = 0;

  @override
  Future<bool> isBiometricOrDeviceAuthSupported() async => true;

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    calls++;
    return result;
  }
}

void main() {
  group('BooleanSearchQuery (MIT Libraries Operators)', () {
    const sampleText =
        'Emergency Medicine and Bottled Water reserve AUD 50.00 barcode 9312345678901';
    const sampleFields = {
      'currency': 'AUD',
      'country': 'AU',
      'tag': 'Medicine',
      'expires': '2027-12-31 Expires (QR & Barcode): 31 Dec 2027',
      'barcode': '9312345678901 Code 128',
    };

    test('supports AND, OR, NOT, unary -, and parentheses grouping', () {
      expect(
        BooleanSearchQuery.parse('(food OR medicine) AND currency:AUD')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
      expect(
        BooleanSearchQuery.parse('medicine NOT water')
            .matches(fullText: sampleText, fields: sampleFields),
        isFalse,
      );
      expect(
        BooleanSearchQuery.parse('medicine -USD')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
    });

    test('supports exact phrases, truncation *, and wildcards ? and #', () {
      expect(
        BooleanSearchQuery.parse('"bottled water"')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
      expect(
        BooleanSearchQuery.parse('med*')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
      expect(
        BooleanSearchQuery.parse('w?ter')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
      expect(
        BooleanSearchQuery.parse('wat#er')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
    });

    test('supports NEAR/n proximity and structured field qualifiers', () {
      expect(
        BooleanSearchQuery.parse('medicine NEAR/3 water')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
      expect(
        BooleanSearchQuery.parse('medicine NEAR/1 barcode')
            .matches(fullText: sampleText, fields: sampleFields),
        isFalse,
      );
      expect(
        BooleanSearchQuery.parse('barcode:9312* AND expires:2027*')
            .matches(fullText: sampleText, fields: sampleFields),
        isTrue,
      );
    });
  });

  group('VaultCipher (AES-256-GCM Authenticated Encryption)', () {
    test('encrypts and decrypts vault JSON payload cleanly', () async {
      final key = VaultCipher.generateRandomKeyBytes();
      const secretPayload = '{"qrPayload":"EMERGENCY-SECRET-100"}';
      final encrypted = await VaultCipher.encryptString(secretPayload, key);
      expect(encrypted.contains('EMERGENCY-SECRET-100'), isFalse);

      final decrypted = await VaultCipher.decryptString(encrypted, key);
      expect(decrypted, secretPayload);
    });
  });

  group('Feature 4 UI: Biometric Vault, Settings & Alphabetical Help', () {
    final seedSlips = [
      VaultSlipRecord(
        id: 's1',
        title: 'Food — AU · AUD \$50 and 00 cents',
        createdAt: DateTime(2026, 12, 26),
        updatedAt: DateTime(2026, 12, 26),
        slip: EmergencySlip(
          inputMode: SlipInputMode.giftCard,
          currency: CurrencyCountryOption.defaults[0],
          dollars: 50,
          cents: 0,
          qrPayload: 'QR-FOOD-50',
          barcodeData: '9312345678901',
          category: EmergencyCategory.food,
          expiryDate: DateTime(2027, 12, 31),
        ),
      ),
      VaultSlipRecord(
        id: 's2',
        title: 'Medicine — US · USD \$25 and 50 cents',
        createdAt: DateTime(2026, 12, 26),
        updatedAt: DateTime(2026, 12, 26),
        slip: EmergencySlip(
          inputMode: SlipInputMode.giftCard,
          currency: CurrencyCountryOption.defaults[1],
          dollars: 25,
          cents: 50,
          qrPayload: 'QR-MED-2550',
          barcodeData: '012345678905',
          barcodeType: RetailBarcodeType.upcA,
          category: EmergencyCategory.medicine,
          expiryDate: DateTime(2028, 6, 30),
        ),
      ),
    ];

    testWidgets('locks vault behind biometrics, unlocks, and filters with Boolean query',
        (tester) async {
      final storage = InMemoryVaultStorageService(initialSlips: seedSlips);
      final auth = _FakeBiometricAuth(
        result: const BiometricAuthResult(
          status: BiometricAuthStatus.cancelledOrFailed,
          message: 'Face ID cancelled.',
        ),
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          biometricAuth: auth,
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to Vault tab
      await tester.tap(find.byKey(const Key('nav_vault')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);

      // Failed unlock keeps vault locked and shows error
      await tester.tap(find.byKey(const Key('unlock_vault_button')));
      await tester.pumpAndSettle();
      expect(find.text('Face ID cancelled.'), findsOneWidget);
      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);

      // Successful biometric auth unlocks vault
      auth.result = const BiometricAuthResult(
        status: BiometricAuthStatus.authenticated,
      );
      await tester.tap(find.byKey(const Key('unlock_vault_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vault_record_s1')), findsOneWidget);
      expect(find.byKey(const Key('vault_record_s2')), findsOneWidget);

      // Filter with Boolean field query
      await tester.enterText(
        find.byKey(const Key('vault_search_input')),
        'currency:USD AND med*',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vault_record_s1')), findsNothing);
      expect(find.byKey(const Key('vault_record_s2')), findsOneWidget);
    });

    testWidgets('Settings switches Light/Dark/Auto mode and leaves shortcuts unassigned by default',
        (tester) async {
      final storage = InMemoryVaultStorageService();
      await tester.pumpWidget(
        StowSlipApp(
          vaultStorage: storage,
          biometricAuth: _FakeBiometricAuth(
            result: const BiometricAuthResult(
              status: BiometricAuthStatus.authenticated,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();

      // Auto mode is active by default with tick prefix
      expect(find.text('✓ Auto mode'), findsOneWidget);
      expect(find.text('Unassigned'), findsNWidgets(5));

      // Switch to Dark mode and verify tick prefix updates
      await tester.tap(find.byKey(const Key('settings_theme_dark')));
      await tester.pumpAndSettle();
      expect(find.text('✓ Dark mode'), findsOneWidget);
    });

    testWidgets('Help hub is alphabetical, omits forbidden search-operator items, and searches with Boolean logic',
        (tester) async {
      final titles = HelpScreen.topics.map((t) => t.title).toList();
      final sorted = List<String>.from(titles)..sort();
      expect(titles, sorted);
      expect(titles, isNot(contains('Insert Search Operator')));
      expect(titles, isNot(contains('Search Operator & Command Reference')));

      final storage = InMemoryVaultStorageService();
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          biometricAuth: _FakeBiometricAuth(
            result: const BiometricAuthResult(
              status: BiometricAuthStatus.authenticated,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_help')));
      await tester.pumpAndSettle();

      // Search Help using Boolean query
      await tester.enterText(
        find.byKey(const Key('help_search_input')),
        'DENSO AND trademark',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('help_topic_legal')), findsOneWidget);
      expect(find.byKey(const Key('help_topic_third_party')), findsOneWidget);
      expect(find.byKey(const Key('help_topic_about')), findsNothing);

      // Expand Legal & Licenses inline
      await tester.tap(find.byKey(const Key('help_button_legal')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('help_body_legal')), findsOneWidget);
    });
  });
}
