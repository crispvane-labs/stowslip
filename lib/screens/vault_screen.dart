import 'package:material_ui/material_ui.dart';
import '../models/vault_slip_record.dart';
import '../services/biometric_auth_service.dart';
import '../services/boolean_search_parser.dart';
import '../widgets/emergency_slip_card.dart';
import '../widgets/keyboard_dismiss_wrapper.dart';
import '../widgets/monochrome_button.dart';

/// Feature 4: Biometric-locked encrypted local vault with full MIT Libraries
/// Boolean & search operator filtering across saved emergency slips.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.slips,
    required this.isLocked,
    required this.biometricLockEnabled,
    required this.authService,
    required this.onUnlockSuccess,
    required this.onLockNow,
    required this.onLoadSlipIntoEditor,
    required this.onDeleteSlip,
  });

  final List<VaultSlipRecord> slips;
  final bool isLocked;
  final bool biometricLockEnabled;
  final BiometricAuthService authService;
  final VoidCallback onUnlockSuccess;
  final VoidCallback onLockNow;
  final ValueChanged<VaultSlipRecord> onLoadSlipIntoEditor;
  final ValueChanged<String> onDeleteSlip;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  final _searchController = TextEditingController();
  bool _isAuthenticating = false;
  String? _authError;
  String? _expandedSlipId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _unlockVault() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isAuthenticating = true;
      _authError = null;
    });

    final result = await widget.authService.authenticate(
      reason: 'Unlock your encrypted StowSlip emergency vault.',
    );

    if (!mounted) return;
    setState(() {
      _isAuthenticating = false;
      if (result.status == BiometricAuthStatus.authenticated) {
        _authError = null;
      } else {
        _authError = result.message ?? 'Could not unlock vault.';
      }
    });

    if (result.status == BiometricAuthStatus.authenticated) {
      widget.onUnlockSuccess();
    }
  }

  List<VaultSlipRecord> get _filteredSlips {
    final query = BooleanSearchQuery.parse(_searchController.text);
    return widget.slips.where((record) {
      return query.matches(
        fullText: record.toSearchableText(),
        fields: record.toSearchFields(),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;

    if (widget.biometricLockEnabled && widget.isLocked) {
      return KeyboardDismissWrapper(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              key: const Key('vault_locked_card'),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                border: Border.all(color: fg, width: 2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Encrypted Local Vault Locked',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your saved emergency QR and barcode slips are encrypted '
                    'locally with AES-256-GCM. Authenticate with Face ID, '
                    'Touch ID, or device screen lock to view or search.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  MonochromeButton(
                    key: const Key('unlock_vault_button'),
                    label: _isAuthenticating
                        ? 'Authenticating...'
                        : 'Unlock Vault',
                    onPressed: _isAuthenticating ? null : _unlockVault,
                  ),
                  if (_authError != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _authError!,
                      key: const Key('vault_auth_error'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final filtered = _filteredSlips;

    return KeyboardDismissWrapper(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Local Vault (${filtered.length}/${widget.slips.length})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (widget.biometricLockEnabled)
                  MonochromeButton(
                    key: const Key('lock_vault_now_button'),
                    label: 'Lock Now',
                    compact: true,
                    onPressed: widget.onLockNow,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('vault_search_input'),
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search Vault (Boolean & field operators)',
                hintText:
                    'e.g. currency:AUD AND (food OR med*) -expired',
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: Icon(Icons.close, color: fg),
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            if (widget.slips.isEmpty)
              Container(
                key: const Key('vault_empty_state'),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  border: Border.all(color: fg, width: 1.5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'No slips saved in your encrypted vault yet. Create a slip '
                  'in the Editor tab and tap "Save to Vault" to store it '
                  'offline with AES-256-GCM encryption.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else if (filtered.isEmpty)
              Container(
                key: const Key('vault_no_matches_state'),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  border: Border.all(color: fg, width: 1.5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'No saved slips match "${_searchController.text.trim()}".',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...filtered.map((record) {
                final isExpanded = _expandedSlipId == record.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Container(
                    key: Key('vault_record_${record.id}'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      border: Border.all(color: fg, width: 1.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          record.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${record.slip.formattedPriceCaption} · '
                          '${record.slip.category.label}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          record.slip.formattedExpiryLabel,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (isExpanded) ...[
                          const SizedBox(height: 12),
                          EmergencySlipCard(slip: record.slip),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            MonochromeButton(
                              label: isExpanded ? 'Hide Slip' : 'View Slip',
                              compact: true,
                              isSelected: isExpanded,
                              onPressed: () {
                                setState(() {
                                  _expandedSlipId =
                                      isExpanded ? null : record.id;
                                });
                              },
                            ),
                            MonochromeButton(
                              label: 'Open in Editor',
                              compact: true,
                              onPressed: () =>
                                  widget.onLoadSlipIntoEditor(record),
                            ),
                            MonochromeButton(
                              label: 'Delete',
                              compact: true,
                              onPressed: () => widget.onDeleteSlip(record.id),
                            ),
                          ],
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
