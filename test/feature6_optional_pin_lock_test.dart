import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/models/vault_slip_record.dart';
import 'package:stowslip/services/pin_lock_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';

void main() {
  group('PinLockService (4-Digit Optional PIN & PBKDF2-SHA256)', () {
    test('validates strict 4-digit numeric PIN format', () {
      expect(PinLockService.isValidFourDigitPin('0000'), isTrue);
      expect(PinLockService.isValidFourDigitPin('4829'), isTrue);
      expect(PinLockService.isValidFourDigitPin('123'), isFalse);
      expect(PinLockService.isValidFourDigitPin('12345'), isFalse);
      expect(PinLockService.isValidFourDigitPin('12a4'), isFalse);
      expect(PinLockService.isValidFourDigitPin(''), isFalse);
    });

    test('hashes PIN with random salt and verifies exact match only', () async {
      final recordA = await PinLockService.hashPin('2580', iterations: 1000);
      final recordB = await PinLockService.hashPin('2580', iterations: 1000);

      expect(recordA.saltBase64, isNot(recordB.saltBase64));
      expect(recordA.hashBase64, isNot(recordB.hashBase64));
      expect(recordA.hashBase64.contains('2580'), isFalse);

      expect(
        await PinLockService.verifyPin(
          candidatePin: '2580',
          storedRecord: recordA,
        ),
        isTrue,
      );
      expect(
        await PinLockService.verifyPin(
          candidatePin: '2581',
          storedRecord: recordA,
        ),
        isFalse,
      );
    });
  });

  group('Feature 6 UI: Settings 4-Digit PIN Setup & Vault PIN Unlock', () {
    final seedSlip = VaultSlipRecord(
      id: 'pin_slip_1',
      title: 'Water — AU · AUD \$20 and 00 cents',
      createdAt: DateTime(2026, 12, 26),
      updatedAt: DateTime(2026, 12, 26),
      slip: EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption.defaults.first,
        dollars: 20,
        cents: 0,
        qrPayload: 'QR-WATER-20',
        barcodeData: '9312345678901',
        category: EmergencyCategory.bottledWater,
      ),
    );

    testWidgets('sets 4-digit PIN in Settings, validates mismatch, and unlocks Vault with PIN',
        (tester) async {
      final storage = InMemoryVaultStorageService(
        initialSlips: [seedSlip],
        initialSettings: const StowSlipSettings(
          themeMode: ThemeMode.light,
          biometricVaultLock: false,
          pinLockEnabled: false,
        ),
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          pinHashIterations: 1000,
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings and tap PIN Lock On (prompts to set 4-digit PIN first)
      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings_pin_on')));
      await tester.tap(find.byKey(const Key('settings_pin_on')));
      await tester.pumpAndSettle();

      // Enter mismatched PINs -> shows validation error
      await tester.enterText(
        find.byKey(const Key('settings_pin_entry_input')),
        '1357',
      );
      await tester.enterText(
        find.byKey(const Key('settings_pin_confirm_input')),
        '2468',
      );
      await tester.tap(find.byKey(const Key('settings_pin_dialog_save')));
      await tester.pumpAndSettle();
      expect(find.text('PIN entries do not match.'), findsOneWidget);

      // Enter matching 4-digit PIN -> saves and enables PIN lock
      await tester.enterText(
        find.byKey(const Key('settings_pin_confirm_input')),
        '1357',
      );
      await tester.tap(find.byKey(const Key('settings_pin_dialog_save')));
      await tester.pumpAndSettle();

      expect(find.text('✓ PIN Lock On'), findsOneWidget);
      expect(find.byKey(const Key('settings_remove_pin_button')), findsOneWidget);

      // Switch to Vault, lock it, and verify wrong PIN is rejected
      await tester.tap(find.byKey(const Key('nav_vault')));
      await tester.pumpAndSettle();

      if (find.byKey(const Key('lock_vault_now_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('lock_vault_now_button')));
        await tester.pumpAndSettle();
      }

      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);
      expect(find.byKey(const Key('vault_pin_input')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('vault_pin_input')), '9999');
      await tester.tap(find.byKey(const Key('unlock_with_pin_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Incorrect 4-digit PIN. Please try again.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);

      // Enter correct 4-digit PIN -> unlocks Vault and shows saved slip
      await tester.enterText(find.byKey(const Key('vault_pin_input')), '1357');
      await tester.tap(find.byKey(const Key('unlock_with_pin_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vault_locked_card')), findsNothing);
      expect(find.byKey(const Key('vault_record_pin_slip_1')), findsOneWidget);
    });
  });
}
