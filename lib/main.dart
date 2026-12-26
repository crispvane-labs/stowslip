import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'models/emergency_slip.dart';
import 'models/vault_slip_record.dart';
import 'screens/help_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/slip_editor_screen.dart';
import 'screens/vault_screen.dart';
import 'services/biometric_auth_service.dart';
import 'services/code_scanner_service.dart';
import 'services/data_directory_service.dart';
import 'services/documents_export_service.dart';
import 'services/media_import_service.dart';
import 'services/offline_cache_service.dart';
import 'services/photos_saver_service.dart';
import 'services/pin_lock_service.dart';
import 'services/vault_storage_service.dart';
import 'theme/stowslip_theme.dart';
import 'widgets/monochrome_button.dart';

void main() {
  runApp(const StowSlipApp());
}

/// Top-level sections ordered alphabetically (`Editor`, `Help`, `Settings`, `Vault`).
enum StowSlipSection {
  editor('Editor'),
  help('Help'),
  settings('Settings'),
  vault('Vault');

  const StowSlipSection(this.label);
  final String label;
}

class StowSlipApp extends StatefulWidget {
  const StowSlipApp({
    super.key,
    this.initialThemeMode,
    this.photosSaver,
    this.documentsExporter,
    this.imageExporter,
    this.mediaImporter,
    this.liveScanner,
    this.webcamPhotoCapturer,
    this.isDesktopOverride,
    this.vaultStorage,
    this.offlineCache,
    this.dataDirectoryService,
    this.biometricAuth,
    this.pinHashIterations = PinLockService.defaultIterations,
  });

  final ThemeMode? initialThemeMode;
  final PhotosSaverService? photosSaver;
  final DocumentsExportService? documentsExporter;
  final Future<Uint8List> Function(GlobalKey boundaryKey)? imageExporter;
  final MediaImportService? mediaImporter;
  final Future<ScannedCodeResult?> Function(BuildContext context)? liveScanner;
  final Future<ScannedCodeResult?> Function(BuildContext context)?
      webcamPhotoCapturer;
  final bool? isDesktopOverride;
  final VaultStorageService? vaultStorage;
  final OfflineCacheService? offlineCache;
  final DataDirectoryService? dataDirectoryService;
  final BiometricAuthService? biometricAuth;
  final int pinHashIterations;

  @override
  State<StowSlipApp> createState() => _StowSlipAppState();
}

class _StowSlipAppState extends State<StowSlipApp> with WidgetsBindingObserver {
  late final DataDirectoryService _dataDirectoryService;
  late final VaultStorageService _vaultStorage;
  late final OfflineCacheService _offlineCache;
  late final DocumentsExportService _documentsExporter;
  late final BiometricAuthService _biometricAuth;

  StowSlipSection _activeSection = StowSlipSection.editor;
  late StowSlipSettings _settings;
  List<VaultSlipRecord> _vaultSlips = const [];
  PinHashRecord? _pinHash;
  PinAttemptState _pinAttempts = PinAttemptState.none;
  bool _vaultLocked = true;
  DateTime? _backgroundedAt;
  String? _folderSyncStatusMessage;
  String? _lockStatusMessage;
  String? _editorNotice;

  EmergencySlip? _loadedSlip;
  EmergencySlip? _latestActiveSlip;
  int _loadedSlipRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = StowSlipSettings(
      themeMode: widget.initialThemeMode ?? ThemeMode.system,
    );
    // One Keychain / Keystore backed AES-256-GCM key protects every file that
    // holds slip contents: the vault, the active-slip cache, and the bundle
    // written to the data folder (which may be a cloud-drive folder).
    final VaultPayloadProtector? protector =
        (widget.vaultStorage == null ||
            widget.offlineCache == null ||
            widget.dataDirectoryService == null)
        ? SecureStorageVaultProtector()
        : null;
    _dataDirectoryService =
        widget.dataDirectoryService ??
        LocalDataDirectoryService(payloadProtector: protector);
    _vaultStorage =
        widget.vaultStorage ??
        EncryptedLocalVaultStorageService(
          protector: protector,
          customFolderPathProvider: () => _settings.customDataDirectoryPath,
          dataDirectoryService: _dataDirectoryService,
        );
    _offlineCache = widget.offlineCache ??
        LocalOfflineCacheService(
          customFolderPathProvider: () => _settings.customDataDirectoryPath,
          dataDirectoryService: _dataDirectoryService,
          payloadProtector: protector,
        );
    _documentsExporter = widget.documentsExporter ??
        LocalDocumentsExportService(
          customFolderPathProvider: () => _settings.customDataDirectoryPath,
          dataDirectoryService: _dataDirectoryService,
        );
    _biometricAuth = widget.biometricAuth ?? LocalBiometricAuthService();
    _loadPersistedState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_settings.hasAnyVaultLock) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt = DateTime.now();
      if (_settings.autoLockSeconds == 0 && !_vaultLocked) {
        setState(() => _vaultLocked = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      final bgAt = _backgroundedAt;
      _backgroundedAt = null;
      if (bgAt != null) {
        final elapsed = DateTime.now().difference(bgAt).inSeconds;
        if (elapsed >= _settings.autoLockSeconds && !_vaultLocked) {
          setState(() => _vaultLocked = true);
        }
      }
    }
  }

  Future<void> _loadPersistedState() async {
    // Each item is loaded independently: an unreadable vault file must never
    // discard the saved settings or silently drop the PIN lock.
    var loadedSettings = const StowSlipSettings();
    var settingsLoaded = false;
    try {
      loadedSettings = await _vaultStorage.loadSettings();
      settingsLoaded = true;
    } catch (_) {
      // Keep safe locked defaults if local storage is unavailable.
    }
    PinHashRecord? loadedPin;
    var loadedAttempts = PinAttemptState.none;
    try {
      loadedPin = await _vaultStorage.loadPinHash();
      loadedAttempts = await _vaultStorage.loadPinAttemptState();
    } catch (_) {
      // A PIN lock without a readable hash falls back to the biometric gate.
    }
    if (!mounted) return;
    setState(() {
      if (settingsLoaded) {
        _settings = widget.initialThemeMode != null
            ? loadedSettings.copyWith(themeMode: widget.initialThemeMode)
            : loadedSettings;
      }
      _pinHash = loadedPin;
      _pinAttempts = loadedAttempts;
      _vaultLocked = _settings.hasAnyVaultLock;
    });

    try {
      final loadedSlips = await _vaultStorage.loadSlips();
      if (!mounted) return;
      setState(() => _vaultSlips = loadedSlips);
    } catch (_) {
      // The unreadable vault file is preserved on disk by the storage layer
      // before anything new is written over it.
    }

    try {
      final cachedActiveSlip = await _offlineCache.loadLastActiveSlip();
      if (!mounted) return;
      if (cachedActiveSlip != null && _loadedSlip == null) {
        setState(() {
          _loadedSlip = cachedActiveSlip;
          _loadedSlipRevision++;
        });
      }
    } catch (_) {
      // Non-fatal if offline cache path is unavailable in test bindings.
    }

    // Re-write the data folder so any plaintext files left by StowSlip 1.0.0
    // are replaced by encrypted ones without waiting for the next save.
    try {
      await _dataDirectoryService.syncAllAppData(
        customFolderPath: _settings.customDataDirectoryPath,
        activeSlip: _loadedSlip,
        vaultSlips: _vaultSlips,
      );
    } catch (_) {
      // Non-fatal: retried on the next vault save or manual sync.
    }
  }

  /// True while a lock is configured and the vault has not been unlocked.
  bool get _lockEngaged => _settings.hasAnyVaultLock && _vaultLocked;

  /// A locked vault must not be unlockable by simply switching its locks off.
  /// Weakening changes are refused until the user has authenticated, unless
  /// the only lock is the device lock and the device has none configured (in
  /// which case there is nothing an attacker could be bypassing).
  Future<bool> _mayWeakenLock() async {
    if (!_lockEngaged) return true;
    final pinActive = _settings.pinLockEnabled && _pinHash != null;
    if (!pinActive) {
      try {
        if (!await _biometricAuth.isBiometricOrDeviceAuthSupported()) {
          return true;
        }
      } catch (_) {
        // Fall through and refuse.
      }
    }
    if (mounted) {
      setState(() {
        _lockStatusMessage =
            'Unlock the vault in the Vault tab before changing or turning off '
            'its lock.';
      });
    }
    return false;
  }

  static bool _weakensLock(StowSlipSettings from, StowSlipSettings to) {
    return (from.biometricVaultLock && !to.biometricVaultLock) ||
        (from.pinLockEnabled && !to.pinLockEnabled) ||
        to.autoLockSeconds > from.autoLockSeconds;
  }

  Future<void> _updateSettings(StowSlipSettings next) async {
    if (_weakensLock(_settings, next) && !await _mayWeakenLock()) return;
    if (!mounted) return;
    setState(() {
      _settings = next;
      _lockStatusMessage = null;
      if (!next.hasAnyVaultLock) {
        _vaultLocked = false;
      }
    });
    try {
      await _vaultStorage.saveSettings(next);
    } catch (_) {
      // Non-fatal in restricted environments.
    }
  }

  Future<void> _setPinCode(String pin) async {
    // Setting or replacing the PIN while locked would let anyone holding the
    // device choose their own PIN and unlock with it.
    if (!await _mayWeakenLock()) return;
    final hashRecord = await PinLockService.hashPin(
      pin,
      iterations: widget.pinHashIterations,
    );
    await _vaultStorage.savePinHash(hashRecord);
    await _vaultStorage.savePinAttemptState(PinAttemptState.none);
    final updatedSettings = _settings.copyWith(pinLockEnabled: true);
    await _vaultStorage.saveSettings(updatedSettings);
    if (!mounted) return;
    setState(() {
      _pinHash = hashRecord;
      _pinAttempts = PinAttemptState.none;
      _settings = updatedSettings;
      _lockStatusMessage = null;
    });
  }

  Future<void> _removePinCode() async {
    if (!await _mayWeakenLock()) return;
    await _vaultStorage.clearPinHash();
    await _vaultStorage.savePinAttemptState(PinAttemptState.none);
    final updatedSettings = _settings.copyWith(pinLockEnabled: false);
    await _vaultStorage.saveSettings(updatedSettings);
    if (!mounted) return;
    setState(() {
      _pinHash = null;
      _pinAttempts = PinAttemptState.none;
      _settings = updatedSettings;
      _lockStatusMessage = null;
      if (!updatedSettings.hasAnyVaultLock) {
        _vaultLocked = false;
      }
    });
  }

  Future<void> _recordPinAttempts(PinAttemptState next) async {
    if (mounted) setState(() => _pinAttempts = next);
    try {
      await _vaultStorage.savePinAttemptState(next);
    } catch (_) {
      // The in-memory counter still throttles this session.
    }
  }

  Future<void> _chooseDataFolder() async {
    String? chosen;
    try {
      chosen = await _dataDirectoryService.pickAlternateFolder();
    } catch (_) {
      chosen = null;
    }
    if (!mounted) return;
    if (chosen == null || chosen.trim().isEmpty) {
      setState(() {
        _folderSyncStatusMessage = 'Folder selection was cancelled.';
      });
      return;
    }

    // Never adopt a folder the app cannot actually write to: every later
    // vault read and save would fail.
    final problem = await _dataDirectoryService.validateFolder(chosen.trim());
    if (!mounted) return;
    if (problem != null) {
      setState(() => _folderSyncStatusMessage = problem);
      return;
    }

    await _switchDataFolder(chosen.trim());
  }

  Future<void> _resetDataFolderToDefault() => _switchDataFolder('');

  /// Points the app at a new data folder and carries the vault across, so the
  /// saved slips are not left behind in the previous folder.
  Future<void> _switchDataFolder(String folderPath) async {
    await _updateSettings(
      _settings.copyWith(customDataDirectoryPath: folderPath),
    );
    try {
      var merged = _vaultSlips;
      try {
        final existing = await _vaultStorage.loadSlips();
        final knownIds = _vaultSlips.map((r) => r.id).toSet();
        merged = [
          ..._vaultSlips,
          ...existing.where((r) => !knownIds.contains(r.id)),
        ];
      } catch (_) {
        // An unreadable vault already in that folder is kept as a backup copy
        // by the storage layer when the current vault is written.
      }
      if (merged.isNotEmpty) {
        await _vaultStorage.saveSlips(merged);
      }
      if (mounted) setState(() => _vaultSlips = merged);
    } catch (_) {
      // Reported through the sync status below.
    }
    await _syncDataFolderNow();
  }

  Future<void> _syncDataFolderNow() async {
    final result = await _dataDirectoryService.syncAllAppData(
      customFolderPath: _settings.customDataDirectoryPath,
      activeSlip: _latestActiveSlip ?? _loadedSlip,
      vaultSlips: _vaultSlips,
    );
    if (!mounted) return;
    setState(() => _folderSyncStatusMessage = result.message);
  }

  Future<void> _saveSlipToVault(EmergencySlip slip) async {
    final now = DateTime.now();
    final record = VaultSlipRecord(
      id: 'slip_${now.microsecondsSinceEpoch}',
      title: '${slip.category.label} — ${slip.formattedPriceCaption}',
      slip: slip,
      createdAt: now,
      updatedAt: now,
    );
    final updated = [record, ..._vaultSlips];
    await _vaultStorage.saveSlips(updated);
    if (!mounted) return;
    setState(() => _vaultSlips = updated);
    await _dataDirectoryService.syncAllAppData(
      customFolderPath: _settings.customDataDirectoryPath,
      activeSlip: _latestActiveSlip ?? slip,
      vaultSlips: updated,
    );
  }

  Future<void> _deleteVaultSlip(String id) async {
    final updated = _vaultSlips.where((r) => r.id != id).toList();
    await _vaultStorage.saveSlips(updated);
    if (!mounted) return;
    setState(() => _vaultSlips = updated);
    await _dataDirectoryService.syncAllAppData(
      customFolderPath: _settings.customDataDirectoryPath,
      activeSlip: _latestActiveSlip ?? _loadedSlip,
      vaultSlips: updated,
    );
  }

  void _openVaultSlipInEditor(VaultSlipRecord record) {
    setState(() {
      _loadedSlip = record.slip;
      _latestActiveSlip = record.slip;
      _editorNotice = 'Loaded saved slip from encrypted vault into Editor.';
      _loadedSlipRevision++;
      _activeSection = StowSlipSection.editor;
    });
  }

  Widget _buildActiveSection() {
    switch (_activeSection) {
      case StowSlipSection.editor:
        return SlipEditorScreen(
          themeMode: _settings.themeMode,
          onThemeModeChanged: (mode) =>
              _updateSettings(_settings.copyWith(themeMode: mode)),
          photosSaver: widget.photosSaver,
          documentsExporter: _documentsExporter,
          imageExporter: widget.imageExporter,
          mediaImporter: widget.mediaImporter,
          liveScanner: widget.liveScanner,
          webcamPhotoCapturer: widget.webcamPhotoCapturer,
          isDesktopOverride: widget.isDesktopOverride,
          onSaveToVault: _saveSlipToVault,
          onSlipChanged: (slip) {
            _latestActiveSlip = slip;
            _editorNotice = null;
            _offlineCache.saveLastActiveSlip(slip);
          },
          // The editor is rebuilt whenever the user changes tab, so hand back
          // the slip as last edited rather than the one originally loaded.
          loadedSlip: _latestActiveSlip ?? _loadedSlip,
          loadedSlipNotice: _editorNotice,
          loadedSlipRevision: _loadedSlipRevision,
          showAppBar: false,
        );
      case StowSlipSection.help:
        return const HelpScreen();
      case StowSlipSection.settings:
        return SettingsScreen(
          settings: _settings,
          onSettingsChanged: _updateSettings,
          hasPinConfigured: _pinHash != null,
          onSetPin: _setPinCode,
          onRemovePin: _removePinCode,
          onChooseDataFolder: _chooseDataFolder,
          onSyncDataFolderNow: _syncDataFolderNow,
          onResetDataFolder: _resetDataFolderToDefault,
          folderSyncStatusMessage: _folderSyncStatusMessage,
          lockStatusMessage: _lockStatusMessage,
        );
      case StowSlipSection.vault:
        return VaultScreen(
          slips: _vaultSlips,
          isLocked: _vaultLocked,
          biometricLockEnabled: _settings.biometricVaultLock,
          pinLockEnabled: _settings.pinLockEnabled,
          storedPinHash: _pinHash,
          pinAttemptState: _pinAttempts,
          onPinAttemptStateChanged: _recordPinAttempts,
          authService: _biometricAuth,
          onUnlockSuccess: () => setState(() => _vaultLocked = false),
          onLockNow: () => setState(() => _vaultLocked = true),
          onLoadSlipIntoEditor: _openVaultSlipInEditor,
          onDeleteSlip: _deleteVaultSlip,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StowSlip',
      debugShowCheckedModeBanner: false,
      themeMode: _settings.themeMode,
      theme: StowSlipTheme.light(),
      darkTheme: StowSlipTheme.dark(),
      home: Builder(
        builder: (innerContext) {
          final fg = Theme.of(innerContext).colorScheme.onSurface;
          return Scaffold(
            appBar: AppBar(
              title: const Text('StowSlip'),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(54),
                child: Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: StowSlipSection.values.map((section) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: MonochromeButton(
                              key: Key('nav_${section.name}'),
                              label: section.label,
                              compact: true,
                              isSelected: _activeSection == section,
                              onPressed: () {
                                FocusManager.instance.primaryFocus?.unfocus();
                                setState(() {
                                  _activeSection = section;
                                  _lockStatusMessage = null;
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Divider(height: 1, thickness: 1, color: fg),
                  ],
                ),
              ),
            ),
            body: _buildActiveSection(),
          );
        },
      ),
    );
  }
}
