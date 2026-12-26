import 'package:material_ui/material_ui.dart';
import '../services/vault_storage_service.dart';
import '../widgets/keyboard_dismiss_wrapper.dart';
import '../widgets/monochrome_button.dart';

/// Feature 4: Pure monochrome Settings screen containing:
/// - `Switch Light/Dark modes` (Light mode, Dark mode, Auto mode)
/// - `Biometric Vault Lock` toggle and auto-lock background timeout
/// - `Shortcut Mapping` (all actions unassigned by default; user clicks to assign)
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  final StowSlipSettings settings;
  final ValueChanged<StowSlipSettings> onSettingsChanged;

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
            if (settings.biometricVaultLock) ...[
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

            // 3. SHORTCUT MAPPING (ALL UNASSIGNED BY DEFAULT)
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
