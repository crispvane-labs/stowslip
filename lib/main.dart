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
import 'services/documents_export_service.dart';
import 'services/media_import_service.dart';
import 'services/photos_saver_service.dart';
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
    this.vaultStorage,
    this.biometricAuth,
  });

  final ThemeMode? initialThemeMode;
  final PhotosSaverService? photosSaver;
  final DocumentsExportService? documentsExporter;
  final Future<Uint8List> Function(GlobalKey boundaryKey)? imageExporter;
  final MediaImportService? mediaImporter;
  final Future<ScannedCodeResult?> Function(BuildContext context)? liveScanner;
  final VaultStorageService? vaultStorage;
  final BiometricAuthService? biometricAuth;

  @override
  State<StowSlipApp> createState() => _StowSlipAppState();
}

class _StowSlipAppState extends State<StowSlipApp> with WidgetsBindingObserver {
  late final VaultStorageService _vaultStorage;
  late final BiometricAuthService _biometricAuth;

  StowSlipSection _activeSection = StowSlipSection.editor;
  late StowSlipSettings _settings;
  List<VaultSlipRecord> _vaultSlips = const [];
  bool _vaultLocked = true;
  DateTime? _backgroundedAt;

  EmergencySlip? _loadedSlip;
  int _loadedSlipRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vaultStorage = widget.vaultStorage ?? EncryptedLocalVaultStorageService();
    _biometricAuth = widget.biometricAuth ?? LocalBiometricAuthService();
    _settings = StowSlipSettings(
      themeMode: widget.initialThemeMode ?? ThemeMode.system,
    );
    _loadPersistedState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_settings.biometricVaultLock) return;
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
    try {
      final loadedSettings = await _vaultStorage.loadSettings();
      final loadedSlips = await _vaultStorage.loadSlips();
      if (!mounted) return;
      setState(() {
        _settings = widget.initialThemeMode != null
            ? loadedSettings.copyWith(themeMode: widget.initialThemeMode)
            : loadedSettings;
        _vaultSlips = loadedSlips;
        _vaultLocked = _settings.biometricVaultLock;
      });
    } catch (_) {
      // Keep safe monochrome defaults if local storage is unavailable.
    }
  }

  Future<void> _updateSettings(StowSlipSettings next) async {
    setState(() {
      _settings = next;
      if (!next.biometricVaultLock) {
        _vaultLocked = false;
      }
    });
    try {
      await _vaultStorage.saveSettings(next);
    } catch (_) {
      // Non-fatal in restricted environments.
    }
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
  }

  Future<void> _deleteVaultSlip(String id) async {
    final updated = _vaultSlips.where((r) => r.id != id).toList();
    await _vaultStorage.saveSlips(updated);
    if (!mounted) return;
    setState(() => _vaultSlips = updated);
  }

  void _openVaultSlipInEditor(VaultSlipRecord record) {
    setState(() {
      _loadedSlip = record.slip;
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
          documentsExporter: widget.documentsExporter,
          imageExporter: widget.imageExporter,
          mediaImporter: widget.mediaImporter,
          liveScanner: widget.liveScanner,
          onSaveToVault: _saveSlipToVault,
          loadedSlip: _loadedSlip,
          loadedSlipRevision: _loadedSlipRevision,
          showAppBar: false,
        );
      case StowSlipSection.help:
        return const HelpScreen();
      case StowSlipSection.settings:
        return SettingsScreen(
          settings: _settings,
          onSettingsChanged: _updateSettings,
        );
      case StowSlipSection.vault:
        return VaultScreen(
          slips: _vaultSlips,
          isLocked: _vaultLocked,
          biometricLockEnabled: _settings.biometricVaultLock,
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
                                setState(() => _activeSection = section);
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
