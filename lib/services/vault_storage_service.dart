import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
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
      autoLockSeconds: (json['autoLockSeconds'] as num?)?.toInt() ?? 60,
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
}

/// Pure-Dart AES-256-GCM authenticated cipher helper for encrypting local vault
/// payloads before writing to disk.
class VaultCipher {
  static final AesGcm _algorithm = AesGcm.with256bits();

  static List<int> generateRandomKeyBytes() {
    final rng = Random.secure();
    return List<int>.generate(32, (_) => rng.nextInt(256));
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
    this.customFolderPathProvider,
    DataDirectoryService? dataDirectoryService,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _dataDirectoryService =
            dataDirectoryService ?? const LocalDataDirectoryService();

  static const String _keyStorageKey = 'stowslip_aes256_vault_key_v1';
  static const String _settingsStorageKey = 'stowslip_settings_v1';
  static const String _pinHashStorageKey = 'stowslip_pin_hash_v1';

  final FlutterSecureStorage _secureStorage;
  final String Function()? customFolderPathProvider;
  final DataDirectoryService _dataDirectoryService;

  Future<List<int>> _getOrCreateMasterKey() async {
    final existing = await _secureStorage.read(key: _keyStorageKey);
    if (existing != null && existing.isNotEmpty) {
      return base64Decode(existing);
    }
    final freshKey = VaultCipher.generateRandomKeyBytes();
    await _secureStorage.write(
      key: _keyStorageKey,
      value: base64Encode(freshKey),
    );
    return freshKey;
  }

  Future<File> _vaultFile() async {
    final customPath = customFolderPathProvider?.call();
    final dir = await _dataDirectoryService.resolveDataDirectory(
      customFolderPath: customPath,
    );
    return File('${dir.path}${Platform.pathSeparator}stowslip_vault.enc');
  }

  @override
  Future<List<VaultSlipRecord>> loadSlips() async {
    final file = await _vaultFile();
    if (!await file.exists()) return const [];
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return const [];
    final key = await _getOrCreateMasterKey();
    final plaintext = await VaultCipher.decryptString(raw, key);
    final list = jsonDecode(plaintext) as List<dynamic>;
    return list
        .whereType<Map<String, dynamic>>()
        .map(VaultSlipRecord.fromJson)
        .toList();
  }

  @override
  Future<void> saveSlips(List<VaultSlipRecord> slips) async {
    final key = await _getOrCreateMasterKey();
    final plaintext = jsonEncode(slips.map((s) => s.toJson()).toList());
    final encrypted = await VaultCipher.encryptString(plaintext, key);
    final file = await _vaultFile();
    await file.writeAsString(encrypted, flush: true);
  }

  @override
  Future<StowSlipSettings> loadSettings() async {
    try {
      final raw = await _secureStorage.read(key: _settingsStorageKey);
      if (raw == null || raw.isEmpty) return const StowSlipSettings();
      return StowSlipSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const StowSlipSettings();
    }
  }

  @override
  Future<void> saveSettings(StowSlipSettings settings) async {
    await _secureStorage.write(
      key: _settingsStorageKey,
      value: jsonEncode(settings.toJson()),
    );
  }

  @override
  Future<PinHashRecord?> loadPinHash() async {
    try {
      final raw = await _secureStorage.read(key: _pinHashStorageKey);
      if (raw == null || raw.isEmpty) return null;
      return PinHashRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> savePinHash(PinHashRecord record) async {
    await _secureStorage.write(
      key: _pinHashStorageKey,
      value: jsonEncode(record.toJson()),
    );
  }

  @override
  Future<void> clearPinHash() async {
    await _secureStorage.delete(key: _pinHashStorageKey);
  }
}

/// Deterministic in-memory vault storage for unit and widget tests.
class InMemoryVaultStorageService implements VaultStorageService {
  InMemoryVaultStorageService({
    List<VaultSlipRecord>? initialSlips,
    StowSlipSettings? initialSettings,
    PinHashRecord? initialPinHash,
  })  : _slips = List<VaultSlipRecord>.from(initialSlips ?? const []),
        _settings = initialSettings ?? const StowSlipSettings(),
        _pinHash = initialPinHash;

  List<VaultSlipRecord> _slips;
  StowSlipSettings _settings;
  PinHashRecord? _pinHash;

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
}
