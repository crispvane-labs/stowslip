import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/data_directory_service.dart';
import '../services/offline_cache_service.dart';
import '../services/pin_lock_service.dart';
import '../services/vault_storage_service.dart';
import '../widgets/keyboard_dismiss_wrapper.dart';
import '../widgets/monochrome_button.dart';

/// Feature 4, 6, 8 & 9: Pure monochrome Settings screen containing:
/// - `Switch Light/Dark modes` (Light mode, Dark mode, Auto mode)
/// - `Biometric Vault Lock` toggle and `4-Digit Optional PIN Code Lock`
/// - `App Data Folder & Cloud Drive Sync` (`StowSlip_app_data` + `Choose Folder`)
/// - `Offline Mode (Zero Network)` self-check
/// - `Shortcut Mapping` (all actions unassigned by default; user clicks to assign)
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.hasPinConfigured = false,
    this.onSetPin,
    this.onRemovePin,
    this.onChooseDataFolder,
    this.onSyncDataFolderNow,
    this.onResetDataFolder,
    this.folderSyncStatusMessage,
    this.lockStatusMessage,
  });

  final StowSlipSettings settings;
  final ValueChanged<StowSlipSettings> onSettingsChanged;
  final bool hasPinConfigured;
  final Future<void> Function(String pin)? onSetPin;
  final Future<void> Function()? onRemovePin;
  final Future<void> Function()? onChooseDataFolder;
  final Future<void> Function()? onSyncDataFolderNow;
  final Future<void> Function()? onResetDataFolder;
  final String? folderSyncStatusMessage;

  /// Shown when a lock change was refused because the vault is still locked.
  final String? lockStatusMessage;

  static const Map<String, String> _shortcutLabels = {
    'new_slip': 'Create New Emergency Slip',
    'open_vault': 'Open Encrypted Vault',
    'save_photos': 'Save Zero-EXIF PNG to Photos',
    'print_slip': 'Print Emergency Paper Sheet',
    'open_help': 'Open Help Hub',
  };

  static const List<int> _timeoutOptions = [0, 30, 60, 300];

  String _formatTimeout(int seconds) {
    if (seconds == 0) return 'Immediate';
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    return '$mins min';
  }

  Future<void> _openSetPinDialog(BuildContext context) async {
    final chosenPin = await showDialog<String>(
      context: context,
      builder: (_) => _SetPinDialog(hasPinConfigured: hasPinConfigured),
    );
    if (chosenPin != null && onSetPin != null) {
      await onSetPin!(chosenPin);
    }
  }

  Future<void> _assignShortcutDialog(
    BuildContext context,
    String actionId,
    String actionLabel,
  ) async {
    final controller = TextEditingController(
      text: settings.shortcuts[actionId] ?? '',
    );
    final fg = Theme.of(context).colorScheme.onSurface;

    final updatedKey = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Theme.of(dialogContext).scaffoldBackgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: fg, width: 1.5),
          ),
          title: Text('Shortcut: $actionLabel'),
          content: TextField(
            key: Key('shortcut_input_$actionId'),
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Key Combination (e.g. Cmd+Shift+S)',
              hintText: 'Leave empty to unassign',
            ),
          ),
          actions: [
            MonochromeButton(
              label: 'Clear',
              compact: true,
              onPressed: () => Navigator.of(dialogContext).pop(''),
            ),
            MonochromeButton(
              label: 'Save',
              compact: true,
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
            ),
          ],
        );
      },
    );

    controller.dispose();
    if (updatedKey != null) {
      final nextShortcuts = Map<String, String>.from(settings.shortcuts);
      nextShortcuts[actionId] = updatedKey;
      onSettingsChanged(settings.copyWith(shortcuts: nextShortcuts));
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;

    return KeyboardDismissWrapper(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Settings',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),

            // 1. SWITCH LIGHT/DARK MODES (INCLUDES AUTO MODE)
            Text(
              'Switch Light/Dark modes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MonochromeButton(
                  key: const Key('settings_theme_auto'),
                  label: 'Auto mode',
                  compact: true,
                  isSelected: settings.themeMode == ThemeMode.system,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(themeMode: ThemeMode.system),
                  ),
                ),
                MonochromeButton(
                  key: const Key('settings_theme_light'),
                  label: 'Light mode',
                  compact: true,
                  isSelected: settings.themeMode == ThemeMode.light,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(themeMode: ThemeMode.light),
                  ),
                ),
                MonochromeButton(
                  key: const Key('settings_theme_dark'),
                  label: 'Dark mode',
                  compact: true,
                  isSelected: settings.themeMode == ThemeMode.dark,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(themeMode: ThemeMode.dark),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 2. BIOMETRIC VAULT LOCK & AUTO-LOCK TIMEOUT
            Divider(color: fg, thickness: 1),
            const SizedBox(height: 16),
            Text(
              'Biometric Vault Lock',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Require Face ID, Touch ID, or device screen lock before viewing '
              'or searching saved slips in your encrypted local vault.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MonochromeButton(
                  key: const Key('settings_biometric_on'),
                  label: 'Biometric Lock On',
                  compact: true,
                  isSelected: settings.biometricVaultLock,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(biometricVaultLock: true),
                  ),
                ),
                MonochromeButton(
                  key: const Key('settings_biometric_off'),
                  label: 'Biometric Lock Off',
                  compact: true,
                  isSelected: !settings.biometricVaultLock,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(biometricVaultLock: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 2B. 4-DIGIT OPTIONAL PIN CODE LOCK
            Text(
              '4-Digit Optional PIN Code Lock',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Optional 4-digit numeric PIN stored as a salted PBKDF2-SHA256 '
              'hash in device Keychain / Keystore. Use alongside or instead of '
              'biometrics to lock your encrypted vault.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MonochromeButton(
                  key: const Key('settings_pin_on'),
                  label: 'PIN Lock On',
                  compact: true,
                  isSelected: settings.pinLockEnabled && hasPinConfigured,
                  onPressed: () {
                    if (hasPinConfigured) {
                      onSettingsChanged(
                        settings.copyWith(pinLockEnabled: true),
                      );
                    } else {
                      _openSetPinDialog(context);
                    }
                  },
                ),
                MonochromeButton(
                  key: const Key('settings_pin_off'),
                  label: 'PIN Lock Off',
                  compact: true,
                  isSelected: !settings.pinLockEnabled,
                  onPressed: () => onSettingsChanged(
                    settings.copyWith(pinLockEnabled: false),
                  ),
                ),
                MonochromeButton(
                  key: const Key('settings_set_pin_button'),
                  label:
                      hasPinConfigured ? 'Change 4-Digit PIN' : 'Set 4-Digit PIN',
                  compact: true,
                  onPressed: () => _openSetPinDialog(context),
                ),
                if (hasPinConfigured)
                  MonochromeButton(
                    key: const Key('settings_remove_pin_button'),
                    label: 'Remove PIN',
                    compact: true,
                    onPressed: () async {
                      if (onRemovePin != null) {
                        await onRemovePin!();
                      }
                    },
                  ),
              ],
            ),
            if (lockStatusMessage != null) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const Key('settings_lock_status_banner'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border.all(color: fg, width: 1.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    lockStatusMessage!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            if (settings.hasAnyVaultLock) ...[
              const SizedBox(height: 14),
              Text(
                'Lock-on-Background Timeout',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _timeoutOptions.map((sec) {
                  return MonochromeButton(
                    key: Key('settings_timeout_$sec'),
                    label: _formatTimeout(sec),
                    compact: true,
                    isSelected: settings.autoLockSeconds == sec,
                    onPressed: () => onSettingsChanged(
                      settings.copyWith(autoLockSeconds: sec),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 24),

            // 3. APP DATA FOLDER & CLOUD DRIVE SYNC (StowSlip_app_data + CHOOSE FOLDER)
            Divider(color: fg, thickness: 1),
            const SizedBox(height: 16),
            Text(
              'App Data Folder & Cloud Drive Sync',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'All QR codes, 1D barcodes, encrypted vault records, and exports '
              'are saved by default to Device Documents/${DataDirectoryService.defaultFolderName}. '
              'Use "Choose Folder" to select an alternate local folder or a '
              'Google Drive, iCloud Drive, Dropbox, or OneDrive folder to save '
              'and sync all data.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: fg, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Active Data Folder:',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settings.displayDataDirectoryLabel,
                    key: const Key('settings_active_data_folder'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MonochromeButton(
                  key: const Key('settings_choose_folder_button'),
                  label: 'Choose Folder',
                  compact: true,
                  isSelected: settings.hasCustomDataDirectory,
                  onPressed: onChooseDataFolder,
                ),
                MonochromeButton(
                  key: const Key('settings_sync_folder_now_button'),
                  label: 'Sync Now',
                  compact: true,
                  onPressed: onSyncDataFolderNow,
                ),
                if (settings.hasCustomDataDirectory)
                  MonochromeButton(
                    key: const Key('settings_reset_folder_button'),
                    label: 'Reset to Default (${DataDirectoryService.defaultFolderName})',
                    compact: true,
                    onPressed: onResetDataFolder,
                  ),
              ],
            ),
            if (folderSyncStatusMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('settings_folder_status_banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: fg, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    folderSyncStatusMessage!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),

            // 4. 100% OFFLINE MODE VERIFICATION (ZERO NETWORK)
            Divider(color: fg, thickness: 1),
            const SizedBox(height: 16),
            Text(
              'Offline Mode (Zero Network)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'StowSlip requires zero internet or cellular signal. All QR '
              'codes, 1D barcodes, encrypted vault slips, 4-digit PIN locks, '
              'and exports run 100% locally on-device.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            const _OfflineSelfCheckWidget(),
            const SizedBox(height: 24),

            // 4. SHORTCUT MAPPING (ALL UNASSIGNED BY DEFAULT)
            Divider(color: fg, thickness: 1),
            const SizedBox(height: 16),
            Text(
              'Shortcut Mapping',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'All shortcuts are unassigned by default. Tap any action below '
              'to assign or clear a hardware keyboard shortcut.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ..._shortcutLabels.entries.map((entry) {
              final assigned = (settings.shortcuts[entry.key] ?? '').trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: fg, width: 1.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.value,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              assigned.isEmpty ? 'Unassigned' : assigned,
                              key: Key('shortcut_value_${entry.key}'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      MonochromeButton(
                        key: Key('shortcut_assign_${entry.key}'),
                        label: assigned.isEmpty ? 'Assign' : 'Edit',
                        compact: true,
                        isSelected: assigned.isNotEmpty,
                        onPressed: () => _assignShortcutDialog(
                          context,
                          entry.key,
                          entry.value,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _OfflineSelfCheckWidget extends StatefulWidget {
  const _OfflineSelfCheckWidget();

  @override
  State<_OfflineSelfCheckWidget> createState() =>
      _OfflineSelfCheckWidgetState();
}

class _OfflineSelfCheckWidgetState extends State<_OfflineSelfCheckWidget> {
  bool _running = false;
  OfflineSelfCheckResult? _result;

  Future<void> _runCheck() async {
    setState(() => _running = true);
    final res = await OfflineGuaranteeService.runOfflineSelfCheck();
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MonochromeButton(
          key: const Key('run_offline_self_check_button'),
          label: _running
              ? 'Verifying Offline Engines...'
              : 'Verify 100% Offline Ready',
          compact: true,
          isSelected: _result?.allPassed == true,
          onPressed: _running ? null : _runCheck,
        ),
        if (_result != null) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('offline_self_check_results'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: fg, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _result!.allPassed
                      ? 'All 6 offline engines verified (0 network calls).'
                      : 'One or more offline checks failed.',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                ..._result!.checks.entries.map((e) {
                  return Text(
                    '${e.value ? '✓' : '✗'} ${e.key}',
                    style: Theme.of(context).textTheme.bodySmall,
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SetPinDialog extends StatefulWidget {
  const _SetPinDialog({required this.hasPinConfigured});

  final bool hasPinConfigured;

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return AlertDialog(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: fg, width: 1.5),
      ),
      title: Text(
        widget.hasPinConfigured ? 'Change 4-Digit PIN' : 'Set 4-Digit PIN',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('settings_pin_entry_input'),
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: const InputDecoration(
              labelText: 'Enter 4-digit PIN',
              hintText: '••••',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('settings_pin_confirm_input'),
            controller: _confirmController,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: const InputDecoration(
              labelText: 'Confirm 4-digit PIN',
              hintText: '••••',
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              key: const Key('settings_pin_dialog_error'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ],
      ),
      actions: [
        MonochromeButton(
          label: 'Cancel',
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
        MonochromeButton(
          key: const Key('settings_pin_dialog_save'),
          label: 'Save PIN',
          compact: true,
          onPressed: () {
            final pin = _pinController.text.trim();
            final confirm = _confirmController.text.trim();
            if (!PinLockService.isValidFourDigitPin(pin)) {
              setState(() {
                _errorText = 'Enter exactly 4 numeric digits (0-9).';
              });
              return;
            }
            if (pin != confirm) {
              setState(() {
                _errorText = 'PIN entries do not match.';
              });
              return;
            }
            Navigator.of(context).pop(pin);
          },
        ),
      ],
    );
  }
}
