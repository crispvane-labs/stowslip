// Regression tests for the defects fixed in the v1.0.0 security, privacy,
// correctness and accessibility audit. Each group names the audit finding.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stowslip/main.dart';
import 'package:stowslip/models/emergency_slip.dart';
import 'package:stowslip/models/vault_slip_record.dart';
import 'package:stowslip/screens/slip_editor_screen.dart';
import 'package:stowslip/screens/vault_screen.dart';
import 'package:stowslip/services/biometric_auth_service.dart';
import 'package:stowslip/services/boolean_search_parser.dart';
import 'package:stowslip/services/data_directory_service.dart';
import 'package:stowslip/services/media_import_service.dart';
import 'package:stowslip/services/offline_cache_service.dart';
import 'package:stowslip/services/payload_builder.dart';
import 'package:stowslip/services/pdf_print_service.dart';
import 'package:stowslip/services/photos_saver_service.dart';
import 'package:stowslip/services/pin_lock_service.dart';
import 'package:stowslip/services/vault_storage_service.dart';
import 'package:stowslip/widgets/monochrome_button.dart';

class _FakeBiometricAuth implements BiometricAuthService {
  _FakeBiometricAuth({this.supported = true, this.succeed = false});

  bool supported;
  bool succeed;

  @override
  Future<bool> isBiometricOrDeviceAuthSupported() async => supported;

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    return BiometricAuthResult(
      status: succeed
          ? BiometricAuthStatus.authenticated
          : BiometricAuthStatus.cancelledOrFailed,
      message: succeed ? null : 'Authentication failed.',
    );
  }
}

/// Secure storage that behaves like a macOS build signed without a team: the
/// data-protection Keychain rejects every call, the login Keychain works.
class _TeamlessMacKeychain extends FlutterSecureStorage {
  _TeamlessMacKeychain({this.errorStatus = -34018});

  final int errorStatus;
  final Map<String, String> legacy = {};
  int rejected = 0;

  bool _legacy(AppleOptions? o) =>
      o is MacOsOptions && !o.usesDataProtectionKeychain;

  Never _reject() {
    rejected++;
    throw PlatformException(
      code: 'Unexpected security result code',
      details: errorStatus,
    );
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _legacy(mOptions) ? legacy[key] : _reject();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (!_legacy(mOptions)) _reject();
    legacy[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (!_legacy(mOptions)) _reject();
    legacy.remove(key);
  }
}

/// Vault storage whose encrypted slip file cannot be read.
class _UnreadableVaultStorage extends InMemoryVaultStorageService {
  _UnreadableVaultStorage({super.initialSettings});

  @override
  Future<List<VaultSlipRecord>> loadSlips() async =>
      throw const FormatException('vault cannot be decrypted');
}

class _RecordingPhotosSaver implements PhotosSaverService {
  int calls = 0;

  @override
  Future<PhotoSaveResult> savePngToPhotos({
    required Uint8List pngBytes,
    required String albumName,
    required String fileName,
  }) async {
    calls++;
    return const PhotoSaveResult(
      status: PhotoSaveStatus.saved,
      message: 'Saved.',
    );
  }
}

EmergencySlip _slip({
  String qr = 'QR-SECRET-PAYLOAD-123',
  String barcode = '9312345678901',
  String pin = '',
  SlipInputMode mode = SlipInputMode.giftCard,
  CurrencyCountryOption? currency,
}) {
  return EmergencySlip(
    inputMode: mode,
    currency: currency ?? CurrencyCountryOption.defaults.first,
    dollars: 50,
    cents: 0,
    qrPayload: qr,
    barcodeData: barcode,
    barcodePin: pin,
    category: EmergencyCategory.food,
  );
}

VaultSlipRecord _record(String id, {EmergencySlip? slip}) => VaultSlipRecord(
      id: id,
      title: 'Food slip $id',
      slip: slip ?? _slip(),
      createdAt: DateTime(2026, 12, 26),
      updatedAt: DateTime(2026, 12, 26),
    );

SlipEditorScreen _editor({
  EmergencySlip? loadedSlip,
  ValueChanged<EmergencySlip>? onSlipChanged,
}) {
  return SlipEditorScreen(
    themeMode: ThemeMode.light,
    onThemeModeChanged: (_) {},
    loadedSlip: loadedSlip,
    onSlipChanged: onSlipChanged,
  );
}

Future<void> _tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A1/A3 Android release manifest (air-gap + backup exclusion)', () {
    String read(String path) => File(path).readAsStringSync();

    test('release manifest removes INTERNET and ACCESS_NETWORK_STATE', () {
      final release = read('android/app/src/release/AndroidManifest.xml');
      for (final permission in [
        'android.permission.INTERNET',
        'android.permission.ACCESS_NETWORK_STATE',
      ]) {
        expect(
          RegExp(
            '<uses-permission\\s+android:name="${RegExp.escape(permission)}"'
            '\\s+tools:node="remove"\\s*/>',
          ).hasMatch(release),
          isTrue,
          reason: '$permission must be removed from the merged manifest',
        );
      }
      final main = read('android/app/src/main/AndroidManifest.xml');
      expect(main.contains('android.permission.INTERNET'), isFalse);
      expect(main.contains('ACCESS_NETWORK_STATE'), isFalse);
    });

    test('telemetry uploader components are stripped and backup is disabled',
        () {
      final main = read('android/app/src/main/AndroidManifest.xml');
      for (final component in [
        'com.google.android.datatransport.runtime.backends.TransportBackendDiscovery',
        'com.google.android.datatransport.runtime.scheduling.jobscheduling.JobInfoSchedulerService',
        'com.google.android.datatransport.runtime.scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver',
      ]) {
        expect(
          RegExp(
            'android:name="${RegExp.escape(component)}"\\s+tools:node="remove"',
          ).hasMatch(main),
          isTrue,
          reason: '$component must be removed',
        );
      }
      expect(main, contains('android:allowBackup="false"'));
      expect(main, contains('android:fullBackupContent="false"'));
      expect(
        main,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      final rules =
          read('android/app/src/main/res/xml/data_extraction_rules.xml');
      expect(rules, contains('<cloud-backup>'));
      expect(rules, contains('<device-transfer>'));
      expect('<exclude domain="root"'.allMatches(rules).length, 2);
    });

    test('macOS release entitlements grant no network access', () {
      final entitlements = read('macos/Runner/Release.entitlements');
      expect(entitlements.contains('com.apple.security.network'), isFalse);
    });

    test('lib/ contains no HTTP or socket code', () {
      final forbidden = RegExp(
        r"dart:io'\s+show\s+.*(HttpClient|Socket)|HttpClient\(|Socket\.connect|"
        r"package:http/|package:dio/|WebSocket",
      );
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        expect(
          forbidden.hasMatch(entity.readAsStringSync()),
          isFalse,
          reason: '${entity.path} must not contain network code',
        );
      }
    });
  });

  group('S1 vault lock cannot be bypassed from Settings while locked', () {
    testWidgets('lock toggles, timeout and PIN changes are refused',
        (tester) async {
      final pin = await tester.runAsync(
        () => PinLockService.hashPin('4829', iterations: 1000),
      );
      final storage = InMemoryVaultStorageService(
        initialSlips: [_record('s1')],
        initialSettings: const StowSlipSettings(
          biometricVaultLock: true,
          pinLockEnabled: true,
          autoLockSeconds: 0,
        ),
        initialPinHash: pin,
      );
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          dataDirectoryService: InMemoryDataDirectoryService(),
          biometricAuth: _FakeBiometricAuth(),
          pinHashIterations: 1000,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();

      await _tapVisible(tester, const Key('settings_biometric_off'));
      await _tapVisible(tester, const Key('settings_pin_off'));
      await _tapVisible(tester, const Key('settings_timeout_300'));
      await _tapVisible(tester, const Key('settings_remove_pin_button'));

      final settings = await storage.loadSettings();
      expect(settings.biometricVaultLock, isTrue);
      expect(settings.pinLockEnabled, isTrue);
      expect(settings.autoLockSeconds, 0);
      expect((await storage.loadPinHash())?.hashBase64, pin!.hashBase64);
      expect(
        find.byKey(const Key('settings_lock_status_banner')),
        findsOneWidget,
      );

      // Replacing the PIN while locked must also be refused.
      await _tapVisible(tester, const Key('settings_set_pin_button'));
      await tester.enterText(
        find.byKey(const Key('settings_pin_entry_input')),
        '1111',
      );
      await tester.enterText(
        find.byKey(const Key('settings_pin_confirm_input')),
        '1111',
      );
      await tester.tap(find.byKey(const Key('settings_pin_dialog_save')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect((await storage.loadPinHash())?.hashBase64, pin.hashBase64);

      // The vault is still locked.
      await tester.tap(find.byKey(const Key('nav_vault')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);
      expect(find.byKey(const Key('vault_record_s1')), findsNothing);
    });

    testWidgets('after unlocking, the lock can be turned off', (tester) async {
      final storage = InMemoryVaultStorageService(
        initialSlips: [_record('s1')],
        initialSettings: const StowSlipSettings(biometricVaultLock: true),
      );
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          dataDirectoryService: InMemoryDataDirectoryService(),
          biometricAuth: _FakeBiometricAuth(succeed: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_vault')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('unlock_vault_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, const Key('settings_biometric_off'));
      expect((await storage.loadSettings()).biometricVaultLock, isFalse);
    });

    testWidgets(
        'a device with no screen lock is not locked out of its own vault',
        (tester) async {
      final storage = InMemoryVaultStorageService(
        initialSettings: const StowSlipSettings(biometricVaultLock: true),
      );
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          dataDirectoryService: InMemoryDataDirectoryService(),
          biometricAuth: _FakeBiometricAuth(supported: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, const Key('settings_biometric_off'));
      expect((await storage.loadSettings()).biometricVaultLock, isFalse);
    });
  });

  group('S2 data folder never holds slip contents in plaintext', () {
    late Directory temp;
    final protector = KeyedVaultPayloadProtector(List<int>.filled(32, 3));

    setUp(() => temp = Directory.systemTemp.createTempSync('stowslip_s2_'));
    tearDown(() => temp.deleteSync(recursive: true));

    test('bundle and active slip are AES-256-GCM envelopes', () async {
      final service = LocalDataDirectoryService(payloadProtector: protector);
      final slip = _slip(pin: '8642');
      final result = await service.syncAllAppData(
        customFolderPath: temp.path,
        activeSlip: slip,
        vaultSlips: [_record('a', slip: slip)],
      );
      expect(result.status, FolderSyncStatus.synced);

      for (final file in temp.listSync(recursive: true).whereType<File>()) {
        final text = file.readAsStringSync();
        for (final secret in ['QR-SECRET-PAYLOAD-123', '9312345678901', '8642']) {
          expect(text.contains(secret), isFalse, reason: file.path);
        }
      }

      final bundle = jsonDecode(
        File('${temp.path}/${LocalDataDirectoryService.allDataFileName}')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(bundle['encryption'], 'AES-256-GCM');
      expect(bundle.containsKey('slips'), isFalse);
      final decrypted = jsonDecode(
        await protector.unprotect(jsonEncode(bundle['slipsEncrypted'])),
      ) as List<dynamic>;
      expect((decrypted.single as Map)['qrPayload'], 'QR-SECRET-PAYLOAD-123');
    });

    test('without a key nothing sensitive is written and legacy plaintext is '
        'removed', () async {
      final legacy =
          File('${temp.path}/${LocalDataDirectoryService.activeSlipFileName}')
            ..writeAsStringSync(jsonEncode(_record('legacy').toJson()));
      const service = LocalDataDirectoryService();
      await service.syncAllAppData(
        customFolderPath: temp.path,
        activeSlip: _slip(),
        vaultSlips: [_record('a')],
      );
      expect(legacy.existsSync(), isFalse);
      final bundleText =
          File('${temp.path}/${LocalDataDirectoryService.allDataFileName}')
              .readAsStringSync();
      expect(bundleText.contains('QR-SECRET-PAYLOAD-123'), isFalse);
      expect(bundleText, contains('slips-omitted'));
    });

    test('offline cache is encrypted, round-trips, and still reads a legacy '
        'plaintext cache', () async {
      final cache = LocalOfflineCacheService(
        customFolderPathProvider: () => temp.path,
        payloadProtector: protector,
      );
      await cache.saveLastActiveSlip(_slip(pin: '8642'));
      final file =
          File('${temp.path}/${LocalDataDirectoryService.activeSlipFileName}');
      final raw = file.readAsStringSync();
      expect(VaultCipher.isEnvelope(raw), isTrue);
      expect(raw.contains('QR-SECRET-PAYLOAD-123'), isFalse);
      expect(raw.contains('8642'), isFalse);
      expect((await cache.loadLastActiveSlip())?.barcodePin, '8642');

      file.writeAsStringSync(jsonEncode(_record('legacy').toJson()));
      expect(
        (await cache.loadLastActiveSlip())?.qrPayload,
        'QR-SECRET-PAYLOAD-123',
      );

      // A cache encrypted with another device's key is ignored, not a crash.
      final other = LocalOfflineCacheService(
        customFolderPathProvider: () => temp.path,
        payloadProtector: KeyedVaultPayloadProtector(List<int>.filled(32, 4)),
      );
      await cache.saveLastActiveSlip(_slip());
      expect(await other.loadLastActiveSlip(), isNull);
    });
  });

  group('S3 PIN attempts are throttled and survive restarts', () {
    test('limiter escalates, caps, and clamps a rolled-back clock', () {
      expect(PinAttemptLimiter.lockoutFor(4), Duration.zero);
      expect(PinAttemptLimiter.lockoutFor(5), const Duration(seconds: 30));
      expect(PinAttemptLimiter.lockoutFor(6), const Duration(seconds: 60));
      expect(PinAttemptLimiter.lockoutFor(50), PinAttemptLimiter.maxLockout);

      final now = DateTime(2026, 12, 26, 12);
      var state = PinAttemptState.none;
      for (var i = 0; i < 4; i++) {
        state = PinAttemptLimiter.registerFailure(state, now);
        expect(PinAttemptLimiter.remainingLockout(state, now), Duration.zero);
      }
      state = PinAttemptLimiter.registerFailure(state, now);
      expect(
        PinAttemptLimiter.remainingLockout(state, now),
        const Duration(seconds: 30),
      );
      expect(
        PinAttemptLimiter.remainingLockout(
          state,
          now.add(const Duration(seconds: 31)),
        ),
        Duration.zero,
      );
      // Clock moved back a year: still locked, but never beyond the cap.
      expect(
        PinAttemptLimiter.remainingLockout(
          state,
          now.subtract(const Duration(days: 365)),
        ),
        PinAttemptLimiter.maxLockout,
      );

      final restored = PinAttemptState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
      );
      expect(restored.failedAttempts, 5);
      expect(restored.lockedUntil, state.lockedUntil!.toUtc());
    });

    testWidgets('fifth wrong PIN locks entry; correct PIN is refused until '
        'the lockout ends', (tester) async {
      final pin = await tester.runAsync(
        () => PinLockService.hashPin('4829', iterations: 1000),
      );
      var now = DateTime(2026, 12, 26, 12);
      final saved = <PinAttemptState>[];
      var unlocked = 0;

      Widget build(PinAttemptState state) => MaterialApp(
            home: Scaffold(
              body: VaultScreen(
                slips: const [],
                isLocked: true,
                biometricLockEnabled: false,
                pinLockEnabled: true,
                storedPinHash: pin,
                pinAttemptState: state,
                onPinAttemptStateChanged: (next) async => saved.add(next),
                clock: () => now,
                authService: _FakeBiometricAuth(),
                onUnlockSuccess: () => unlocked++,
                onLockNow: () {},
                onLoadSlipIntoEditor: (_) {},
                onDeleteSlip: (_) {},
              ),
            ),
          );

      Future<void> attempt(String value) async {
        await tester.enterText(find.byKey(const Key('vault_pin_input')), value);
        await tester.tap(find.byKey(const Key('unlock_with_pin_button')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(build(PinAttemptState.none));
      for (var i = 0; i < 5; i++) {
        await attempt('0000');
      }
      expect(saved.last.failedAttempts, 5);
      expect(saved.last.lockedUntil, isNotNull);
      expect(find.textContaining('locked for 30 seconds'), findsOneWidget);

      final attemptsBefore = saved.length;
      await attempt('4829');
      expect(unlocked, 0, reason: 'correct PIN must not work during lockout');
      expect(saved.length, attemptsBefore, reason: 'no verification happened');
      expect(find.textContaining('Too many incorrect PIN attempts'),
          findsOneWidget);

      // A restart restores the persisted lockout instead of resetting it.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(build(saved.last));
      await attempt('4829');
      expect(unlocked, 0);

      now = now.add(const Duration(seconds: 31));
      await attempt('4829');
      expect(unlocked, 1);
      expect(saved.last.failedAttempts, 0);
      expect(saved.last.lockedUntil, isNull);
    });

    test('attempt state is persisted by the encrypted storage service',
        () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = EncryptedLocalVaultStorageService();
      expect((await storage.loadPinAttemptState()).failedAttempts, 0);
      final state = PinAttemptState(
        failedAttempts: 6,
        lockedUntil: DateTime.utc(2026, 12, 26, 13),
      );
      await storage.savePinAttemptState(state);
      final loaded =
          await EncryptedLocalVaultStorageService().loadPinAttemptState();
      expect(loaded.failedAttempts, 6);
      expect(loaded.lockedUntil, state.lockedUntil);
    });
  });

  group('S4 an unreadable vault is preserved, and never drops the lock', () {
    late Directory temp;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('stowslip_s4_');
      FlutterSecureStorage.setMockInitialValues({});
    });
    tearDown(() => temp.deleteSync(recursive: true));

    EncryptedLocalVaultStorageService storageWith(int keyByte) =>
        EncryptedLocalVaultStorageService(
          protector: KeyedVaultPayloadProtector(List<int>.filled(32, keyByte)),
          customFolderPathProvider: () => temp.path,
        );

    File vaultFile() => File(
          '${temp.path}/${EncryptedLocalVaultStorageService.vaultFileName}',
        );

    test('saving over a vault that cannot be decrypted keeps a backup copy',
        () async {
      await storageWith(1).saveSlips([_record('original')]);
      final originalBytes = vaultFile().readAsStringSync();

      final other = storageWith(2);
      await expectLater(other.loadSlips(), throwsA(anything));
      await other.saveSlips([_record('new')]);

      final backups = temp
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('.unreadable-'))
          .toList();
      expect(backups, hasLength(1));
      expect(backups.single.readAsStringSync(), originalBytes);
      expect((await other.loadSlips()).single.id, 'new');
      // The original owner can still recover the preserved copy.
      backups.single.copySync(vaultFile().path);
      expect((await storageWith(1).loadSlips()).single.id, 'original');
    });

    test('normal saves leave no backup or temp files behind', () async {
      final storage = storageWith(1);
      await storage.saveSlips([_record('a')]);
      await storage.saveSlips([_record('a'), _record('b')]);
      expect(await storage.loadSlips(), hasLength(2));
      expect(
        temp.listSync().map((e) => e.path.split('/').last).toList(),
        [EncryptedLocalVaultStorageService.vaultFileName],
      );
      expect(VaultCipher.isEnvelope(vaultFile().readAsStringSync()), isTrue);
    });

    testWidgets('settings and lock still load when the vault file is unreadable',
        (tester) async {
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: _UnreadableVaultStorage(
            initialSettings: const StowSlipSettings(biometricVaultLock: true),
          ),
          dataDirectoryService: InMemoryDataDirectoryService(),
          biometricAuth: _FakeBiometricAuth(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_vault')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vault_locked_card')), findsOneWidget);
    });
  });

  group('S5 macOS build without a signing team can still use the vault', () {
    test('missing-entitlement errors fall back to the login Keychain',
        () async {
      final keychain = _TeamlessMacKeychain();
      final store = KeychainStore(keychain, allowLegacyMacOsKeychain: true);
      expect(await store.read(key: 'k'), isNull);
      await store.write(key: 'k', value: 'v');
      expect(await store.read(key: 'k'), 'v');
      expect(keychain.legacy, {'k': 'v'});
      expect(keychain.rejected, 1, reason: 'the failing store is tried once');
      await store.delete(key: 'k');
      expect(await store.read(key: 'k'), isNull);

      final protector = SecureStorageVaultProtector(secureStorage: keychain);
      final sealed = await protector.protect('secret');
      expect(sealed.contains('secret'), isFalse);
      expect(await protector.unprotect(sealed), 'secret');
    }, testOn: 'mac-os');

    test('other Keychain errors and other platforms never switch stores',
        () async {
      final locked = KeychainStore(
        _TeamlessMacKeychain(errorStatus: -25308),
        allowLegacyMacOsKeychain: true,
      );
      await expectLater(
        locked.read(key: 'k'),
        throwsA(isA<PlatformException>()),
      );
      final notMac = KeychainStore(
        _TeamlessMacKeychain(),
        allowLegacyMacOsKeychain: false,
      );
      await expectLater(
        notMac.write(key: 'k', value: 'v'),
        throwsA(isA<PlatformException>()),
      );
    });
  });

  group('S8 PIN verification fails closed; settings are range-checked', () {
    test('malformed stored PIN records never verify', () async {
      final good = await PinLockService.hashPin('2580', iterations: 1000);
      final bad = [
        PinHashRecord(
          saltBase64: good.saltBase64,
          hashBase64: good.hashBase64,
          iterations: 0,
        ),
        PinHashRecord(
          saltBase64: good.saltBase64,
          hashBase64: '',
          iterations: 1000,
        ),
        PinHashRecord(
          saltBase64: '***not base64***',
          hashBase64: good.hashBase64,
          iterations: 1000,
        ),
      ];
      for (final record in bad) {
        expect(
          await PinLockService.verifyPin(
            candidatePin: '2580',
            storedRecord: record,
          ),
          isFalse,
        );
      }
    });

    test('auto-lock timeout is clamped to a sane range', () {
      expect(
        StowSlipSettings.fromJson({'autoLockSeconds': -5}).autoLockSeconds,
        0,
      );
      expect(
        StowSlipSettings.fromJson({'autoLockSeconds': 999999999})
            .autoLockSeconds,
        86400,
      );
    });
  });

  group('S6 imported card image copies are removed from the app cache', () {
    test('only files inside the given cache root are deleted', () async {
      final cache = Directory.systemTemp.createTempSync('stowslip_cache_');
      final elsewhere = Directory.systemTemp.createTempSync('stowslip_user_');
      try {
        final copy = File('${cache.path}/picked.jpg')..writeAsStringSync('x');
        final original = File('${elsewhere.path}/card.jpg')
          ..writeAsStringSync('x');

        expect(
          await DeviceMediaImportService.deleteIfInside(
            original.path,
            [cache.path],
          ),
          isFalse,
        );
        expect(original.existsSync(), isTrue);

        expect(
          await DeviceMediaImportService.deleteIfInside(
            '${cache.path}/../${elsewhere.path.split('/').last}/card.jpg',
            [cache.path],
          ),
          isFalse,
        );
        expect(original.existsSync(), isTrue);

        expect(
          await DeviceMediaImportService.deleteIfInside(copy.path, [cache.path]),
          isTrue,
        );
        expect(copy.existsSync(), isFalse);
      } finally {
        cache.deleteSync(recursive: true);
        elsewhere.deleteSync(recursive: true);
      }
    });
  });

  group('S7 gift-card PIN is re-masked before the slip image is captured', () {
    testWidgets('a revealed PIN is hidden at capture time', (tester) async {
      bool? pinVisibleAtCapture;
      final saver = _RecordingPhotosSaver();
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          dataDirectoryService: InMemoryDataDirectoryService(),
          photosSaver: saver,
          imageExporter: (_) async {
            pinVisibleAtCapture =
                find.textContaining('PIN: 8642').evaluate().isNotEmpty;
            return Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('barcode_data_input')));
      await tester.enterText(
        find.byKey(const Key('barcode_data_input')),
        '9312345678901',
      );
      await tester.enterText(
        find.byKey(const Key('barcode_pin_input')),
        '8642',
      );
      await tester.pumpAndSettle();

      final reveal = find.textContaining('Tap to reveal');
      await tester.ensureVisible(reveal);
      await tester.pumpAndSettle();
      await tester.tap(reveal);
      await tester.pumpAndSettle();
      expect(find.textContaining('PIN: 8642'), findsOneWidget);

      await _tapVisible(tester, const Key('save_to_photos_button'));
      expect(saver.calls, 1);
      expect(pinVisibleAtCapture, isFalse);
      expect(find.textContaining('PIN: 8642'), findsNothing);
    });
  });

  group('C1 wildcard search runs in linear time', () {
    test('a pathological pattern finishes immediately', () {
      final query = BooleanSearchQuery.parse('a*a*a*a*a*a*a*a*a*a*a*a*b');
      final watch = Stopwatch()..start();
      expect(query.matches(fullText: 'a' * 41), isFalse);
      expect(query.matches(fullText: '${'a' * 4000} ${'a' * 40}b'), isTrue);
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('wildcard semantics are unchanged', () {
      const text = 'Emergency Medicine reserve colour color wom?n 9312345678901';
      bool m(String q, [Map<String, String> f = const {}]) =>
          BooleanSearchQuery.parse(q).matches(fullText: text, fields: f);
      expect(m('med*'), isTrue);
      expect(m('medic?ne'), isTrue);
      expect(m('medic??ne'), isFalse);
      expect(m('colo#r'), isTrue);
      expect(m('co#r'), isFalse);
      expect(m('*serve'), isTrue);
      expect(m('9312*901'), isTrue);
      expect(m('xyz*'), isFalse);
      expect(m('expires:2027-1*', {'expires': '2027-12-31'}), isTrue);
      expect(m('expires:2028*', {'expires': '2027-12-31'}), isFalse);
      expect(m('med* NEAR/2 res*'), isTrue);
    });

    test('very long or deeply nested queries are bounded, not a crash', () {
      final nested = '${'(' * 5000}water${')' * 5000}';
      expect(
        () => BooleanSearchQuery.parse(nested).matches(fullText: 'water'),
        returnsNormally,
      );
      expect(
        () => BooleanSearchQuery.parse('NOT ' * 5000).matches(fullText: 'x'),
        returnsNormally,
      );
    });
  });

  group('C6 colon terms that are not field qualifiers search full text', () {
    test('pasted payment links and times are found', () {
      const text = 'Slip upi://pay?pa=user@upi opens 12:30 daily';
      const fields = {'currency': 'INR'};
      bool m(String q) =>
          BooleanSearchQuery.parse(q).matches(fullText: text, fields: fields);
      expect(m('upi://pay'), isTrue);
      expect(m('12:30'), isTrue);
      expect(m('currency:INR'), isTrue);
      expect(m('currency:AUD'), isFalse);
      expect(m('nosuch:value'), isFalse);
    });
  });

  group('C2 data folder is validated before it is adopted', () {
    test('document-provider URIs and unwritable paths are rejected', () async {
      const service = LocalDataDirectoryService();
      expect(
        await service.validateFolder(
          'content://com.android.externalstorage.documents/tree/primary%3ADocs',
        ),
        isNotNull,
      );
      expect(await service.validateFolder('   '), isNotNull);

      final temp = Directory.systemTemp.createTempSync('stowslip_c2_');
      try {
        expect(await service.validateFolder(temp.path), isNull);
        expect(temp.listSync(), isEmpty, reason: 'write probe is cleaned up');
        final blocker = File('${temp.path}/not_a_folder')..writeAsStringSync('');
        expect(await service.validateFolder('${blocker.path}/sub'), isNotNull);
      } finally {
        temp.deleteSync(recursive: true);
      }
    });

    testWidgets('an unusable folder is not saved and the reason is shown',
        (tester) async {
      final storage = InMemoryVaultStorageService();
      final folders = InMemoryDataDirectoryService(
        pickedFolderPath: 'content://provider/tree/primary%3AStowSlip',
      )..validationError = 'StowSlip cannot write directly to that location.';
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: storage,
          dataDirectoryService: folders,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, const Key('settings_choose_folder_button'));

      expect((await storage.loadSettings()).customDataDirectoryPath, isEmpty);
      expect(
        find.textContaining('cannot write directly to that location'),
        findsOneWidget,
      );
    });

    test('switching folders carries the vault across', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final a = Directory.systemTemp.createTempSync('stowslip_a_');
      final b = Directory.systemTemp.createTempSync('stowslip_b_');
      try {
        var current = a.path;
        final protector = KeyedVaultPayloadProtector(List<int>.filled(32, 5));
        final storage = EncryptedLocalVaultStorageService(
          protector: protector,
          customFolderPathProvider: () => current,
        );
        await storage.saveSlips([_record('one')]);
        current = b.path;
        expect(await storage.loadSlips(), isEmpty);
        await storage.saveSlips([_record('one')]);
        expect((await storage.loadSlips()).single.id, 'one');
        expect(
          File('${a.path}/${EncryptedLocalVaultStorageService.vaultFileName}')
              .existsSync(),
          isTrue,
          reason: 'the previous folder is left intact',
        );
      } finally {
        a.deleteSync(recursive: true);
        b.deleteSync(recursive: true);
      }
    });
  });

  group('C3 editor keeps the slip being edited', () {
    testWidgets('typed values survive switching tabs', (tester) async {
      await tester.pumpWidget(
        StowSlipApp(
          initialThemeMode: ThemeMode.light,
          vaultStorage: InMemoryVaultStorageService(),
          dataDirectoryService: InMemoryDataDirectoryService(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('qr_payload_input')));
      await tester.enterText(
        find.byKey(const Key('qr_payload_input')),
        'QR-KEEP-ME-42',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_help')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_editor')));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const Key('qr_payload_input')),
      );
      expect(field.controller!.text, 'QR-KEEP-ME-42');
      // Restoring in-progress work is silent; it is not a "loaded from vault".
      expect(
        find.text(SlipEditorScreen.defaultLoadedSlipNotice),
        findsNothing,
      );
    });

    testWidgets('a saved bank-transfer slip keeps its exact QR payload',
        (tester) async {
      const payload = 'payid:reserve@example.org?currency=AUD&amount=50.00';
      EmergencySlip? latest;
      await tester.pumpWidget(
        MaterialApp(
          home: _editor(
            loadedSlip: _slip(qr: payload, mode: SlipInputMode.bankTransfer),
            onSlipChanged: (slip) => latest = slip,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('qr_payload_input')),
      );
      expect(field.controller!.text, payload);
      expect(find.byKey(const Key('payee_id_input')), findsNothing);

      await tester.ensureVisible(find.text('Medicine'));
      await tester.tap(find.text('Medicine'));
      await tester.pumpAndSettle();
      expect(latest?.qrPayload, payload);
      expect(latest?.category, EmergencyCategory.medicine);
    });
  });

  group('C7 every editor change reaches the offline cache', () {
    testWidgets('currency, category and barcode type changes are reported',
        (tester) async {
      final changes = <EmergencySlip>[];
      await tester.pumpWidget(
        MaterialApp(home: _editor(onSlipChanged: changes.add)),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('US · USD'));
      await tester.tap(find.text('US · USD'));
      await tester.pumpAndSettle();
      expect(changes.last.currency.currencyCode, 'USD');

      await tester.ensureVisible(find.text('No expiry'));
      await tester.tap(find.text('No expiry'));
      await tester.pumpAndSettle();
      expect(changes.last.expiryDate, isNull);

      await tester.ensureVisible(find.text('Medicine'));
      await tester.tap(find.text('Medicine'));
      await tester.pumpAndSettle();
      expect(changes.last.category, EmergencyCategory.medicine);
    });
  });

  group('C4 printed PDF never drops the currency', () {
    test('symbols outside Latin-1 are spelled out', () {
      final eur = CurrencyCountryOption.defaults
          .firstWhere((c) => c.currencyCode == 'EUR');
      final caption = PdfPrintService.printSafe(
        _slip(currency: eur).formattedPriceCaption,
      );
      expect(caption, 'EU · EUR EUR 50 and 00 cents');
      expect(caption.runes.every((r) => r <= 0xFF), isTrue);
      expect(PdfPrintService.printSafe('₹20'), 'INR 20');
      expect(PdfPrintService.printSafe('£5 \$3'), '£5 \$3');
    });

    test('EUR and INR slips still build a valid PDF', () async {
      for (final code in ['EUR', 'INR']) {
        final currency = CurrencyCountryOption.defaults
            .firstWhere((c) => c.currencyCode == code);
        final bytes = await PdfPrintService.buildEmergencySlipPdf(
          slip: _slip(currency: currency),
        );
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });
  });

  group('C5 bank QR standards are tied to their currency', () {
    final aud = CurrencyCountryOption.defaults.first;
    final eur = CurrencyCountryOption.defaults
        .firstWhere((c) => c.currencyCode == 'EUR');

    test('SEPA requires EUR and UPI requires INR', () {
      expect(
        PayloadBuilder.currencyMismatch(
          standard: BankQrStandard.sepaEpc,
          currency: aud,
        ),
        contains('EUR'),
      );
      expect(
        PayloadBuilder.currencyMismatch(
          standard: BankQrStandard.upi,
          currency: aud,
        ),
        contains('INR'),
      );
      expect(
        PayloadBuilder.currencyMismatch(
          standard: BankQrStandard.auPayId,
          currency: eur,
        ),
        isNull,
      );
      expect(
        PayloadBuilder.buildBankTransferPayload(
          standard: BankQrStandard.sepaEpc,
          payeeIdentifier: 'DE89370400440532013000',
          payeeName: 'Reserve',
          currency: aud,
          dollars: 10,
          cents: 0,
        ),
        isEmpty,
      );
    });

    test('line breaks cannot inject extra fields into a SEPA QR', () {
      final payload = PayloadBuilder.buildBankTransferPayload(
        standard: BankQrStandard.sepaEpc,
        payeeIdentifier: 'DE89370400440532013000',
        payeeName: 'Reserve\nEUR999999.00',
        currency: eur,
        dollars: 10,
        cents: 0,
        reference: 'Line1\r\nLine2',
      );
      final lines = payload.split('\n');
      expect(lines, hasLength(11));
      expect(lines[5], 'Reserve EUR999999.00');
      expect(lines[7], 'EUR10.00');
      expect(lines[10], 'Line1 Line2');
    });

    testWidgets('the editor explains a mismatch and blocks output',
        (tester) async {
      await tester.pumpWidget(MaterialApp(home: _editor()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(SlipInputMode.bankTransfer.label));
      await tester.tap(find.text(SlipInputMode.bankTransfer.label));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bank_currency_error')), findsNothing);

      await tester.ensureVisible(find.text(BankQrStandard.sepaEpc.label));
      await tester.tap(find.text(BankQrStandard.sepaEpc.label));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bank_currency_error')), findsOneWidget);
      expect(find.textContaining('only support EUR'), findsOneWidget);
    });
  });

  group('X1/X4 buttons: one semantics node and a visible focus ring', () {
    testWidgets('label, role and state are exposed exactly once',
        (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MonochromeButton(
                label: 'Biometric Lock On',
                isSelected: true,
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('✓ Biometric Lock On'), findsOneWidget);
      final node = tester.getSemantics(find.byType(MonochromeButton));
      expect(
        node,
        isSemantics(
          label: '✓ Biometric Lock On',
          isButton: true,
          isSelected: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(node.childrenCount, 0);
      tester.semantics.tap(find.semantics.byLabel('✓ Biometric Lock On'));
      await tester.pump();
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('disabled buttons are announced as disabled', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MonochromeButton(label: 'Verifying PIN...', onPressed: null),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(MonochromeButton)),
        isSemantics(
          label: 'Verifying PIN...',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      handle.dispose();
    });

    testWidgets('keyboard focus draws a contrasting ring', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MonochromeButton(label: 'Save', onPressed: () {}),
            ),
          ),
        ),
      );
      CustomPaint ring() => tester.widget<CustomPaint>(
            find
                .descendant(
                  of: find.byType(MonochromeButton),
                  matching: find.byType(CustomPaint),
                )
                .first,
          );
      expect(ring().foregroundPainter, isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(ring().foregroundPainter, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ring().foregroundPainter, isNotNull);
    });
  });

  group('X2/X3 status messages and the PIN toggle are accessible', () {
    testWidgets('PIN reveal control is a labelled button', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: _editor(loadedSlip: _slip(pin: '8642')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Reveal card PIN')), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('Reveal card PIN'))),
        isSemantics(isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('status banner is announced as a live region', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(home: _editor(loadedSlip: _slip())),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text(SlipEditorScreen.defaultLoadedSlipNotice)),
        isSemantics(isLiveRegion: true),
      );
      handle.dispose();
    });
  });
}
