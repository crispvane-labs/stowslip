import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/models/vault_slip_record.dart';
import 'package:stowslip/services/data_directory_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';

void main() {
  group('DataDirectoryService (Default StowSlip_app_data & Alternate Folders)', () {
    test('saves QR code, 1D barcode, and all data into Documents/StowSlip_app_data by default',
        () async {
      final tempDocs = await Directory.systemTemp.createTemp('stowslip_docs_');
      try {
        final protector = KeyedVaultPayloadProtector(List<int>.filled(32, 7));
        final service = LocalDataDirectoryService(
          documentsDirectoryProvider: () async => tempDocs,
          payloadProtector: protector,
        );
        final slip = EmergencySlip(
          inputMode: SlipInputMode.giftCard,
          currency: CurrencyCountryOption.defaults.first,
          dollars: 90,
          cents: 50,
          qrPayload: 'QR-EMERGENCY-9050',
          barcodeData: '9312345678901',
          category: EmergencyCategory.food,
        );
        final vaultRecord = VaultSlipRecord(
          id: 'v1',
          title: 'Food — AU · AUD \$90 and 50 cents',
          slip: slip,
          createdAt: DateTime(2026, 12, 26),
          updatedAt: DateTime(2026, 12, 26),
        );

        final res = await service.syncAllAppData(
          activeSlip: slip,
          vaultSlips: [vaultRecord],
        );

        expect(res.status, FolderSyncStatus.synced);
        final expectedDir = Directory(
          '${tempDocs.path}${Platform.pathSeparator}${DataDirectoryService.defaultFolderName}',
        );
        expect(expectedDir.existsSync(), isTrue);
        expect(
          Directory('${expectedDir.path}${Platform.pathSeparator}exports')
              .existsSync(),
          isTrue,
        );

        // Slip contents are written as an AES-256-GCM envelope, never in
        // plaintext, and decrypt back to the original QR + barcode data.
        final activeRaw = File(
          '${expectedDir.path}${Platform.pathSeparator}active_slip.json',
        ).readAsStringSync();
        expect(activeRaw, isNot(contains('QR-EMERGENCY-9050')));
        expect(activeRaw, isNot(contains('9312345678901')));
        final activeJson = jsonDecode(await protector.unprotect(activeRaw))
            as Map<String, dynamic>;
        expect(activeJson['qrPayload'], 'QR-EMERGENCY-9050');
        expect(activeJson['barcodeData'], '9312345678901');

        final allDataJson = jsonDecode(
          File('${expectedDir.path}${Platform.pathSeparator}stowslip_all_data.json')
              .readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(allDataJson['slipCount'], 1);
        expect(allDataJson['folderName'], 'StowSlip_app_data');
      } finally {
        if (tempDocs.existsSync()) {
          tempDocs.deleteSync(recursive: true);
        }
      }
    });

    test('syncs all QR, barcode, and app data to user-chosen cloud/alternate folder',
        () async {
      final tempCloud =
          await Directory.systemTemp.createTemp('stowslip_gdrive_');
      try {
        final service = LocalDataDirectoryService(
          directoryPicker: () async => tempCloud.path,
          payloadProtector:
              KeyedVaultPayloadProtector(List<int>.filled(32, 9)),
        );
        final picked = await service.pickAlternateFolder();
        expect(picked, tempCloud.path);

        final slip = EmergencySlip(
          inputMode: SlipInputMode.giftCard,
          currency: CurrencyCountryOption.defaults.first,
          dollars: 40,
          cents: 0,
          qrPayload: 'QR-CLOUD-SYNC-4000',
          barcodeData: '4006381333931',
          barcodeType: RetailBarcodeType.ean13,
          category: EmergencyCategory.medicine,
        );

        final res = await service.syncAllAppData(
          customFolderPath: picked,
          activeSlip: slip,
          vaultSlips: const [],
        );

        expect(res.status, FolderSyncStatus.synced);
        expect(
          File('${tempCloud.path}${Platform.pathSeparator}active_slip.json')
              .existsSync(),
          isTrue,
        );
        expect(
          File('${tempCloud.path}${Platform.pathSeparator}stowslip_all_data.json')
              .existsSync(),
          isTrue,
        );
      } finally {
        if (tempCloud.existsSync()) {
          tempCloud.deleteSync(recursive: true);
        }
      }
    });
  });

  group('Feature 9 UI: Settings Choose Folder & Default StowSlip_app_data', () {
    testWidgets('defaults to Device Documents/StowSlip_app_data and switches via Choose Folder',
        (tester) async {
      final storage = InMemoryVaultStorageService();
      final dataService = InMemoryDataDirectoryService(
        pickedFolderPath: '/Cloud/Google Drive/StowSlip_Backup',
      );

      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          dataDirectoryService: dataService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();

      // Default folder label is Device Documents/StowSlip_app_data
      expect(
        find.text('Device Documents/StowSlip_app_data'),
        findsOneWidget,
      );

      // Tap Choose Folder -> switches to Google Drive folder & syncs
      await tester.ensureVisible(
        find.byKey(const Key('settings_choose_folder_button')),
      );
      await tester.tap(find.byKey(const Key('settings_choose_folder_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('/Cloud/Google Drive/StowSlip_Backup'),
        findsOneWidget,
      );
      expect(dataService.syncCalls, 1);
      expect(
        dataService.lastSyncedCustomPath,
        '/Cloud/Google Drive/StowSlip_Backup',
      );
      expect(
        find.byKey(const Key('settings_reset_folder_button')),
        findsOneWidget,
      );

      // Tap Reset to Default -> restores Device Documents/StowSlip_app_data
      await tester.ensureVisible(
        find.byKey(const Key('settings_reset_folder_button')),
      );
      await tester.tap(find.byKey(const Key('settings_reset_folder_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Device Documents/StowSlip_app_data'),
        findsOneWidget,
      );
      expect(dataService.syncCalls, 2);
    });
  });
}
