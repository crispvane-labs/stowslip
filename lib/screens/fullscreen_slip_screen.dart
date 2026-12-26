import 'package:material_ui/material_ui.dart';
import '../models/emergency_slip.dart';
import '../theme/stowslip_theme.dart';
import '../widgets/emergency_slip_card.dart';
import '../widgets/monochrome_button.dart';

/// Feature 8: Full-screen, pure-white high-contrast offline presentation view
/// so users can hand or show their phone directly to a supermarket, pharmacy,
/// or bank scanner during emergencies with zero internet connection.
class FullScreenSlipScreen extends StatefulWidget {
  const FullScreenSlipScreen({
    super.key,
    required this.slip,
  });

  final EmergencySlip slip;

  @override
  State<FullScreenSlipScreen> createState() => _FullScreenSlipScreenState();
}

class _FullScreenSlipScreenState extends State<FullScreenSlipScreen> {
  bool _showPin = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StowSlipTheme.pureWhite,
      appBar: AppBar(
        backgroundColor: StowSlipTheme.pureWhite,
        foregroundColor: StowSlipTheme.pureBlack,
        title: const Text(
          'Offline Emergency Slip',
          style: TextStyle(
            color: StowSlipTheme.pureBlack,
            fontWeight: FontWeight.w800,
          ),
        ),
        iconTheme: const IconThemeData(color: StowSlipTheme.pureBlack),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '100% OFFLINE · ZERO NETWORK REQUIRED',
                key: Key('fullscreen_offline_badge'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: StowSlipTheme.pureBlack,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),
              EmergencySlipCard(
                slip: widget.slip,
                showPin: _showPin,
                onTogglePin: () => setState(() => _showPin = !_showPin),
              ),
              const SizedBox(height: 18),
              MonochromeButton(
                key: const Key('fullscreen_close_button'),
                label: 'Close Full-Screen View',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
