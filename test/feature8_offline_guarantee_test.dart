import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/services/offline_cache_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';
import 'package:stowslip/widgets/emergency_slip_card.dart';

void main() {
  group('100% Air-Gapped Zero-Network Enforcement', () {
    test('lib/ contains zero HTTP, Socket, or WebSocket networking code', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final forbiddenPatterns = [
        RegExp(r"package:http/"),
        RegExp(r"package:dio/"),
        RegExp(r"\bHttpClient\b"),
        RegExp(r"\bWebSocket\b"),
        RegExp(r"\bSocket\.connect\b"),
      ];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        for (final pattern in forbiddenPatterns) {
          expect(
            pattern.hasMatch(content),
            isFalse,
            reason: 'Found forbidden networking pattern $pattern in ${entity.path}',
          );
        }
      }
    });

    test('Android main manifest and macOS Release entitlements request zero network permissions', () {
      final androidManifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(androidManifest.contains('android.permission.INTERNET'), isFalse);

      final macReleaseEntitlements =
          File('macos/Runner/Release.entitlements').readAsStringSync();
      expect(
        macReleaseEntitlements.contains('com.apple.security.network.client'),
        isFalse,
      );
      expect(
        macReleaseEntitlements.contains('com.apple.security.network.server'),
        isFalse,
      );
    });

    test('OfflineGuaranteeService verifies all 6 offline engines with zero network', () async {
      final result = await OfflineGuaranteeService.runOfflineSelfCheck(
        pinIterations: 500,
      );
      expect(result.allPassed, isTrue);
      expect(result.checks.length, 6);
    });
  });

  group('Feature 8 UI: Offline Auto-Restore, Full-Screen Scan View & Self-Check', () {
    testWidgets('auto-restores cached active slip offline and opens Full-Screen Offline Scan View',
        (tester) async {
      final cachedSlip = EmergencySlip(
        inputMode: SlipInputMode.giftCard,
        currency: CurrencyCountryOption.defaults.first,
        dollars: 75,
        cents: 25,
        qrPayload: 'OFFLINE-EMERGENCY-QR-7525',
        barcodeData: '9311223344556',
        category: EmergencyCategory.medicine,
      );
      final offlineCache = InMemoryOfflineCacheService(initialSlip: cachedSlip);

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          offlineCache: offlineCache,
        ),
      );
      await tester.pumpAndSettle();

      // Restored slip displays QR code, 1D barcode, and grouped barcode numbers offline
      expect(find.text('AU · AUD \$75 and 25 cents'), findsNWidgets(2));
      expect(find.text('9311 2233 4455 6'), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.qrCodeKey), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.barcodeKey), findsOneWidget);

      // Open Full-Screen Offline Scan View
      await tester.ensureVisible(
        find.byKey(const Key('fullscreen_offline_slip_button')),
      );
      await tester.tap(find.byKey(const Key('fullscreen_offline_slip_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fullscreen_offline_badge')), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.qrCodeKey), findsOneWidget);
      expect(find.byKey(EmergencySlipCard.barcodeKey), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('fullscreen_close_button')),
      );
      await tester.tap(find.byKey(const Key('fullscreen_close_button')));
      await tester.pumpAndSettle();

      // Verify Settings -> Offline Self-Check works offline
      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('run_offline_self_check_button')),
      );
      await tester.tap(find.byKey(const Key('run_offline_self_check_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('offline_self_check_results')), findsOneWidget);
      expect(
        find.text('All 6 offline engines verified (0 network calls).'),
        findsOneWidget,
      );
    });
  });
}
