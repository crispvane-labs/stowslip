import 'package:material_ui/material_ui.dart';
import '../services/boolean_search_parser.dart';
import '../widgets/keyboard_dismiss_wrapper.dart';
import '../widgets/monochrome_button.dart';

/// Immutable article inside StowSlip's alphabetical Help hub.
class HelpTopic {
  const HelpTopic({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
  });

  final String id;
  final String title;
  final String summary;
  final String body;
}

/// Feature 4: Pure monochrome Help hub with `Search Help` pinned at the top
/// (powered by `BooleanSearchQuery`) followed alphabetically by all Help topics.
///
/// Strictly omits deprecated search-operator menu items and opens each topic
/// inline without spawning duplicate windows.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  /// Alphabetically ordered Help topics (verified by automated tests).
  static const List<HelpTopic> topics = [
    HelpTopic(
      id: 'about',
      title: 'About StowSlip',
      summary: 'Non-custodial offline emergency QR and 1D barcode slip utility.',
      body:
          'StowSlip is a 100% offline, non-custodial mobile utility for '
          'formatting, storing, and printing emergency payment or prepaid '
          'gift-card slips for food, bottled water, and medicine during '
          'outages or travel.\n\n'
          'StowSlip never holds, clears, or transmits money and collects zero '
          'personal telemetry.',
    ),
    HelpTopic(
      id: 'features',
      title: 'Features and Usage guide',
      summary: 'Dual QR + 1D barcode slips, zero-EXIF Photos, PDF print & vault.',
      body:
          '1. Editor: Enter currency country code, exact dollars and cents, '
          'expiry date, QR payload, and optional 1D retail barcode (Code 128, '
          'EAN-13, UPC-A, ITF, or Code 39). The card renders Price -> Expiry '
          '-> QR Code -> 1D Barcode -> Human-readable Barcode Numbers -> '
          'Bottom Info Text on one scrollable screen.\n\n'
          '2. Save to Photos (Zero-EXIF): Exports a high-DPI PNG stripped of '
          'all EXIF/tEXt/iTXt metadata chunks and guides you to move it into '
          'iOS Hidden Album or Android Google Photos Locked Folder.\n\n'
          '3. Export Documents & Print: Saves zero-EXIF PNG and vector A4/US '
          'Letter PDF sheets with wallet cut lines and prints via AirPrint or '
          'Android Print Framework.\n\n'
          '4. Encrypted Vault: Saves slips on-device with AES-256-GCM '
          'encryption behind Face ID / Touch ID / BiometricPrompt.',
    ),
    HelpTopic(
      id: 'legal',
      title: 'Legal & Licenses',
      summary: 'Non-custodial disclosure, open-source license, and trademarks.',
      body:
          'Non-Custodial Financial Disclosure:\n'
          'StowSlip is a local formatting and printing utility. It does not '
          'operate a bank account, stored-value facility, or non-cash payment '
          'facility. Treat printed or saved slips like physical cash.\n\n'
          'Trademark Notice:\n'
          'QR Code is a registered trademark of DENSO WAVE INCORPORATED.\n'
          'StowSlip brand name and icons are reserved under TRADEMARK_NOTICE.md.\n\n'
          'Public Project Documentation:\n'
          'https://crispvanelabs.com/stowslip',
    ),
    HelpTopic(
      id: 'privacy',
      title: 'Privacy & Security',
      summary: 'Zero-PII architecture, AES-256-GCM local vault, and zero tracking.',
      body:
          'StowSlip processes 100% of slip generation, PNG metadata stripping, '
          'PDF creation, and AES-256-GCM vault encryption locally on your '
          'device.\n\n'
          '- Zero direct cloud uploads, zero analytics SDKs, zero ads, and '
          'zero network permissions in Release builds.\n'
          '- Vault encryption keys are stored strictly in iOS Keychain / '
          'Android Keystore and never leave your device.\n'
          '- Data saved to Documents/StowSlip_app_data (or a folder you select '
          'via Choose Folder) is encrypted with AES-256-GCM before writing; '
          'any cloud-drive replication is performed only by your OS or '
          'selected drive app.\n'
          '- Optional 4-digit PIN locks use salted PBKDF2-SHA256 with '
          'persistent escalating lockout after 5 failed attempts.\n'
          '- Exported PNG images strip all EXIF, tEXt, iTXt, zTXt, and tIME '
          'metadata chunks and automatically re-mask gift-card PINs.\n'
          '- Full Privacy Policy: https://crispvanelabs.com/stowslip/privacy',
    ),
    HelpTopic(
      id: 'report',
      title: 'Report a Concern',
      summary: 'Coordinated vulnerability reporting and support guidance.',
      body:
          'If you discover a security vulnerability, accessibility defect, or '
          'barcode rendering issue, please follow the coordinated disclosure '
          'instructions in SECURITY.md or visit:\n\n'
          'https://crispvanelabs.com/stowslip/support\n\n'
          'Never include real gift-card numbers, PINs, or personal bank '
          'credentials in a bug report.',
    ),
    HelpTopic(
      id: 'third_party',
      title: 'Third Party Notices & Consent',
      summary: 'Open-source Flutter packages and DENSO WAVE QR attribution.',
      body:
          'QR Code is a registered trademark of DENSO WAVE INCORPORATED.\n\n'
          'StowSlip uses open-source Flutter packages (barcode_widget, gal, '
          'pdf, printing, path_provider, flutter_secure_storage, local_auth, '
          'cryptography) strictly on-device with no third-party telemetry or '
          'external data sharing.',
    ),
  ];

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _searchController = TextEditingController();
  String? _selectedTopicId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<HelpTopic> get _filteredTopics {
    final query = BooleanSearchQuery.parse(_searchController.text);
    return HelpScreen.topics.where((topic) {
      return query.matches(
        fullText: '${topic.title} ${topic.summary} ${topic.body}',
        fields: {'section': topic.title},
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    final filtered = _filteredTopics;

    return KeyboardDismissWrapper(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Help',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),

            // PINNED AT TOP: SEARCH HELP (FULL BOOLEAN ENGINE)
            TextField(
              key: const Key('help_search_input'),
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search Help',
                hintText: 'e.g. privacy AND (vault OR exif) -print',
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

            if (filtered.isEmpty)
              Container(
                key: const Key('help_no_matches'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: fg, width: 1.5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'No Help topics match "${_searchController.text.trim()}".',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...filtered.map((topic) {
                final isSelected = _selectedTopicId == topic.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    key: Key('help_topic_${topic.id}'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: fg,
                        width: isSelected ? 2.0 : 1.5,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MonochromeButton(
                          key: Key('help_button_${topic.id}'),
                          label: topic.title,
                          isSelected: isSelected,
                          onPressed: () {
                            setState(() {
                              _selectedTopicId = isSelected ? null : topic.id;
                            });
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          topic.summary,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (isSelected) ...[
                          const SizedBox(height: 10),
                          Divider(color: fg, thickness: 1),
                          const SizedBox(height: 10),
                          Text(
                            topic.body,
                            key: Key('help_body_${topic.id}'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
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
