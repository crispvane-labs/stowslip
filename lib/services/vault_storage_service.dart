import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import '../models/vault_slip_record.dart';
import 'data_directory_service.dart';
import 'pin_lock_service.dart';

/// User preferences persisted locally on-device with zero telemetry.
///
/// All keyboard shortcuts default to empty (`unassigned`) until the user
/// explicitly clicks to assign a shortcut in Settings.
class StowSlipSettings {
  const StowSlipSettings({
    this.themeMode = ThemeMode.system,
    this.biometricVaultLock = true,
    this.pinLockEnabled = false,
    this.autoLockSeconds = 60,
    this.customDataDirectoryPath = '',
    this.shortcuts = const {
      'new_slip': '',
      'open_vault': '',
      'save_photos': '',
      'print_slip': '',
      'open_help': '',
    },
  });

  final ThemeMode themeMode;
  final bool biometricVaultLock;
  final bool pinLockEnabled;
  final int autoLockSeconds;
  final String customDataDirectoryPath;
  final Map<String, String> shortcuts;

  bool get hasAnyVaultLock => biometricVaultLock || pinLockEnabled;

  bool get hasCustomDataDirectory => customDataDirectoryPath.trim().isNotEmpty;

  String get displayDataDirectoryLabel => hasCustomDataDirectory
      ? customDataDirectoryPath.trim()
      : 'Device Documents/${DataDirectoryService.defaultFolderName}';

  StowSlipSettings copyWith({
    ThemeMode? themeMode,
    bool? biometricVaultLock,
    bool? pinLockEnabled,
    int? autoLockSeconds,
    String? customDataDirectoryPath,
    Map<String, String>? shortcuts,
  }) {
    return StowSlipSettings(
      themeMode: themeMode ?? this.themeMode,
      biometricVaultLock: biometricVaultLock ?? this.biometricVaultLock,
      pinLockEnabled: pinLockEnabled ?? this.pinLockEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      customDataDirectoryPath:
          customDataDirectoryPath ?? this.customDataDirectoryPath,
      shortcuts: shortcuts ?? this.shortcuts,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'themeMode': themeMode.name,
      'biometricVaultLock': biometricVaultLock,
      'pinLockEnabled': pinLockEnabled,
      'autoLockSeconds': autoLockSeconds,
      'customDataDirectoryPath': customDataDirectoryPath,
      'shortcuts': shortcuts,
    };
  }

  factory StowSlipSettings.fromJson(Map<String, dynamic> json) {
    final mode = ThemeMode.values.firstWhere(
      (e) => e.name == json['themeMode'],
      orElse: () => ThemeMode.system,
    );
    final rawShortcuts = (json['shortcuts'] as Map?)?.map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    );
    return StowSlipSettings(
      themeMode: mode,
      biometricVaultLock: (json['biometricVaultLock'] as bool?) ?? true,
      pinLockEnabled: (json['pinLockEnabled'] as bool?) ?? false,
      autoLockSeconds: ((json['autoLockSeconds'] as num?)?.toInt() ?? 60).clamp(
        0,
        86400,
      ),
      customDataDirectoryPath:
          (json['customDataDirectoryPath'] as String?) ?? '',
      shortcuts: rawShortcuts ?? const StowSlipSettings().shortcuts,
    );
  }
}

/// Abstract encrypted local vault + settings + optional 4-digit PIN storage.
abstract class VaultStorageService {
  Future<List<VaultSlipRecord>> loadSlips();

  Future<void> saveSlips(List<VaultSlipRecord> slips);

  Future<StowSlipSettings> loadSettings();

  Future<void> saveSettings(StowSlipSettings settings);

  Future<PinHashRecord?> loadPinHash();

  Future<void> savePinHash(PinHashRecord record);

  Future<void> clearPinHash();

  /// Persisted failed-PIN counter so the escalating lockout survives restarts.
  Future<PinAttemptState> loadPinAttemptState();

  Future<void> savePinAttemptState(PinAttemptState state);
}

/// Encrypts and decrypts small text payloads (vault file, active-slip cache,
/// data-folder sync bundle) so nothing that contains a QR payload, barcode
/// number, or gift-card PIN is ever written to disk or a cloud-drive folder in
/// plaintext.
abstract class VaultPayloadProtector {
  Future<String> protect(String plaintext);

  Future<String> unprotect(String envelope);
}

/// [VaultPayloadProtector] backed by a caller-supplied 256-bit key.
class KeyedVaultPayloadProtector implements VaultPayloadProtector {
  KeyedVaultPayloadProtector(List<int> keyBytes)
    : _keyBytes = List<int>.unmodifiable(keyBytes) {
    if (keyBytes.length != 32) {
      throw ArgumentError('AES-256-GCM requires a 32-byte key.');
    }
  }

  final List<int> _keyBytes;

  @override
  Future<String> protect(String plaintext) =>
      VaultCipher.encryptString(plaintext, _keyBytes);

  @override
  Future<String> unprotect(String envelope) =>
      VaultCipher.decryptString(envelope, _keyBytes);
}

/// Keychain / Keystore access with one macOS-specific recovery path.
///
/// On macOS the plugin defaults to the data-protection Keychain, which only
/// works when the app is signed with a development team. In a build without
/// one, every call fails with `errSecMissingEntitlement` (-34018), so the
/// vault key, settings and PIN could never be stored and the vault was
/// unusable. For exactly that error the call is retried against the login
/// Keychain. Any other failure (for example a locked Keychain) is rethrown
/// unchanged, so a correctly signed build never switches stores.
class KeychainStore {
  KeychainStore(this._storage, {bool? allowLegacyMacOsKeychain})
    : _allowLegacy = allowLegacyMacOsKeychain ?? Platform.isMacOS;

  static const int errSecMissingEntitlement = -34018;
  static const MacOsOptions legacyKeychain = MacOsOptions(
    usesDataProtectionKeychain: false,
  );

  final FlutterSecureStorage _storage;
  final bool _allowLegacy;
  bool _useLegacy = false;

  bool _isMissingEntitlement(Object error) =>
      _allowLegacy &&
      error is PlatformException &&
      error.details == errSecMissingEntitlement;

  Future<T> _run<T>(Future<T> Function(MacOsOptions? options) call) async {
    if (_useLegacy) return call(legacyKeychain);
    try {
      return await call(null);
    } catch (error) {
      if (!_isMissingEntitlement(error)) rethrow;
      _useLegacy = true;
      return call(legacyKeychain);
    }
  }

  Future<String?> read({required String key}) =>
      _run((options) => _storage.read(key: key, mOptions: options));

  Future<void> write({required String key, required String value}) =>
      _run(
        (options) => _storage.write(key: key, value: value, mOptions: options),
      );

  Future<void> delete({required String key}) =>
      _run((options) => _storage.delete(key: key, mOptions: options));
}

/// [VaultPayloadProtector] whose 256-bit key lives in the OS Keychain /
/// Keystore. The key is created once and memoised so that concurrent first-run
/// writes can never race and generate two different keys.
class SecureStorageVaultProtector implements VaultPayloadProtector {
  SecureStorageVaultProtector({FlutterSecureStorage? secureStorage})
    : _keychain = KeychainStore(secureStorage ?? defaultSecureStorage);

  /// One shared instance so the vault key, settings, PIN hash and attempt
  /// counter are always read from the same Keychain / Keystore store.
  static const FlutterSecureStorage defaultSecureStorage =
      FlutterSecureStorage();

  static const String keyStorageKey = 'stowslip_aes256_vault_key_v1';

  final KeychainStore _keychain;
  Future<List<int>>? _keyFuture;

  Future<List<int>> _key() {
    return _keyFuture ??= _loadOrCreateKey().catchError((Object error) {
      _keyFuture = null;
      throw error;
    });
  }

  Future<List<int>> _loadOrCreateKey() async {
    final existing = await _keychain.read(key: keyStorageKey);
    if (existing != null && existing.isNotEmpty) {
      return base64Decode(existing);
    }
    final freshKey = VaultCipher.generateRandomKeyBytes();
    await _keychain.write(
      key: keyStorageKey,
      value: base64Encode(freshKey),
    );
    return freshKey;
  }

  @override
  Future<String> protect(String plaintext) async =>
      VaultCipher.encryptString(plaintext, await _key());

  @override
  Future<String> unprotect(String envelope) async =>
      VaultCipher.decryptString(envelope, await _key());
}

/// Pure-Dart AES-256-GCM authenticated cipher helper for encrypting local vault
/// payloads before writing to disk.
class VaultCipher {
  static final AesGcm _algorithm = AesGcm.with256bits();

  static List<int> generateRandomKeyBytes() {
    final rng = Random.secure();
    return List<int>.generate(32, (_) => rng.nextInt(256));
  }

  /// Returns true when [raw] is an AES-256-GCM envelope produced by
  /// [encryptString] (as opposed to legacy plaintext JSON).
  static bool isEnvelope(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map &&
          decoded['v'] == 1 &&
          decoded['n'] is String &&
          decoded['c'] is String &&
          decoded['m'] is String;
    } catch (_) {
      return false;
    }
  }

  static Future<String> encryptString(
    String plaintext,
    List<int> keyBytes,
  ) async {
    final secretKey = SecretKey(keyBytes);
    final nonce = _algorithm.newNonce();
    final secretBox = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: secretKey,
      nonce: nonce,
    );
    return jsonEncode({
      'v': 1,
      'n': base64Encode(secretBox.nonce),
      'c': base64Encode(secretBox.cipherText),
      'm': base64Encode(secretBox.mac.bytes),
    });
  }

  static Future<String> decryptString(
    String encodedEnvelope,
    List<int> keyBytes,
  ) async {
    final decoded = jsonDecode(encodedEnvelope) as Map<String, dynamic>;
    final secretBox = SecretBox(
      base64Decode(decoded['c'] as String),
      nonce: base64Decode(decoded['n'] as String),
      mac: Mac(base64Decode(decoded['m'] as String)),
    );
    final clearBytes = await _algorithm.decrypt(
      secretBox,
      secretKey: SecretKey(keyBytes),
    );
    return utf8.decode(clearBytes);
  }
}

/// Production on-device encrypted vault storage using Keychain/Keystore
/// (`FlutterSecureStorage`) for the 256-bit AES-GCM key and an encrypted local
/// file inside the app sandbox Documents directory.
class EncryptedLocalVaultStorageService implements VaultStorageService {
  EncryptedLocalVaultStorageService({
    FlutterSecureStorage? secureStorage,
    VaultPayloadProtector? protector,
    this.customFolderPathProvider,
    DataDirectoryService? dataDirectoryService,
  }) : _keychain = KeychainStore(
         secureStorage ?? SecureStorageVaultProtector.defaultSecureStorage,
       ),
       _protector =
           protector ??
           SecureStorageVaultProtector(secureStorage: secureStorage),
       _dataDirectoryService =
           dataDirectoryService ?? const LocalDataDirectoryService();

  static const String vaultFileName = 'stowslip_vault.enc';
  static const String _settingsStorageKey = 'stowslip_settings_v1';
  static const String _pinHashStorageKey = 'stowslip_pin_hash_v1';
  static const String _pinAttemptStorageKey = 'stowslip_pin_attempts_v1';

  final KeychainStore _keychain;
  final VaultPayloadProtector _protector;
  final String Function()? customFolderPathProvider;
  final DataDirectoryService _dataDirectoryService;

  /// Path of the vault file this instance last read or wrote successfully.
  /// Until a file is known to be readable it is never overwritten in place.
  String? _knownGoodVaultPath;

  Future<File> _vaultFile() async {
    final customPath = customFolderPathProvider?.call();
    final dir = await _dataDirectoryService.resolveDataDirectory(
      customFolderPath: customPath,
    );
    return File('${dir.path}${Platform.pathSeparator}$vaultFileName');
  }

  @override
  Future<List<VaultSlipRecord>> loadSlips() async {
    final file = await _vaultFile();
    if (!await file.exists()) return const [];
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return const [];
    final plaintext = await _protector.unprotect(raw);
    final list = jsonDecode(plaintext) as List<dynamic>;
    _knownGoodVaultPath = file.path;
    return list
        .whereType<Map<String, dynamic>>()
        .map(VaultSlipRecord.fromJson)
        .toList();
  }

  @override
  Future<void> saveSlips(List<VaultSlipRecord> slips) async {
    final plaintext = jsonEncode(slips.map((s) => s.toJson()).toList());
    final encrypted = await _protector.protect(plaintext);
    final file = await _vaultFile();
    await _preserveUnreadableVault(file);

    // Write-then-rename so a crash or full disk mid-write can never leave a
    // truncated (undecryptable) vault behind.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(encrypted, flush: true);
    await temp.rename(file.path);
    _knownGoodVaultPath = file.path;
  }

  /// If an existing vault file cannot be decrypted (missing Keychain key after
  /// a device restore, corruption, foreign file in a shared cloud folder), keep
  /// a copy instead of silently destroying it with the next save.
  Future<void> _preserveUnreadableVault(File file) async {
    if (_knownGoodVaultPath == file.path) return;
    if (!await file.exists()) return;
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return;
    try {
      jsonDecode(await _protector.unprotect(raw)) as List<dynamic>;
    } catch (_) {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await file.copy('${file.path}.unreadable-$stamp');
    }
  }

  @override
  Future<StowSlipSettings> loadSettings() async {
    try {
      final raw = await _keychain.read(key: _settingsStorageKey);
      if (raw == null || raw.isEmpty) return const StowSlipSettings();
      return StowSlipSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const StowSlipSettings();
    }
  }

  @override
  Future<void> saveSettings(StowSlipSettings settings) async {
    await _keychain.write(
      key: _settingsStorageKey,
      value: jsonEncode(settings.toJson()),
    );
  }

  @override
  Future<PinHashRecord?> loadPinHash() async {
    try {
      final raw = await _keychain.read(key: _pinHashStorageKey);
      if (raw == null || raw.isEmpty) return null;
      return PinHashRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> savePinHash(PinHashRecord record) async {
    await _keychain.write(
      key: _pinHashStorageKey,
      value: jsonEncode(record.toJson()),
    );
  }

  @override
  Future<void> clearPinHash() async {
    await _keychain.delete(key: _pinHashStorageKey);
  }

  @override
  Future<PinAttemptState> loadPinAttemptState() async {
    try {
      final raw = await _keychain.read(key: _pinAttemptStorageKey);
      if (raw == null || raw.isEmpty) return PinAttemptState.none;
      return PinAttemptState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return PinAttemptState.none;
    }
  }

  @override
  Future<void> savePinAttemptState(PinAttemptState state) async {
    await _keychain.write(
      key: _pinAttemptStorageKey,
      value: jsonEncode(state.toJson()),
    );
  }
}

/// Deterministic in-memory vault storage for unit and widget tests.
class InMemoryVaultStorageService implements VaultStorageService {
  InMemoryVaultStorageService({
    List<VaultSlipRecord>? initialSlips,
    StowSlipSettings? initialSettings,
    PinHashRecord? initialPinHash,
    PinAttemptState initialPinAttemptState = PinAttemptState.none,
  }) : _slips = List<VaultSlipRecord>.from(initialSlips ?? const []),
       _settings = initialSettings ?? const StowSlipSettings(),
       _pinHash = initialPinHash,
       _pinAttempts = initialPinAttemptState;

  List<VaultSlipRecord> _slips;
  StowSlipSettings _settings;
  PinHashRecord? _pinHash;
  PinAttemptState _pinAttempts;

  @override
  Future<List<VaultSlipRecord>> loadSlips() async => List.unmodifiable(_slips);

  @override
  Future<void> saveSlips(List<VaultSlipRecord> slips) async {
    _slips = List<VaultSlipRecord>.from(slips);
  }

  @override
  Future<StowSlipSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(StowSlipSettings settings) async {
    _settings = settings;
  }

  @override
  Future<PinHashRecord?> loadPinHash() async => _pinHash;

  @override
  Future<void> savePinHash(PinHashRecord record) async {
    _pinHash = record;
  }

  @override
  Future<void> clearPinHash() async {
    _pinHash = null;
  }

  @override
  Future<PinAttemptState> loadPinAttemptState() async => _pinAttempts;

  @override
  Future<void> savePinAttemptState(PinAttemptState state) async {
    _pinAttempts = state;
  }
}
