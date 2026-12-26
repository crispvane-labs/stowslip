import 'package:material_ui/material_ui.dart';
import '../theme/stowslip_theme.dart';

/// Accessible pure monochrome button with four rounded corners and active tick.
///
/// - Light Mode unselected: #000000 bg, #FFFFFF text.
/// - Light Mode selected/active: #FFFFFF bg, #000000 text, '✓ ' prefix, #000000 outline.
/// - Dark Mode unselected: #FFFFFF bg, #000000 text.
/// - Dark Mode selected/active: #000000 bg, #FFFFFF text, '✓ ' prefix, #FFFFFF outline.
class MonochromeButton extends StatelessWidget {
  const MonochromeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isSelected = false,
    this.compact = false,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isSelected;
  final bool compact;
  final String? semanticsLabel;

  /// Prepends '✓ ' when selected without duplicating an existing tick prefix.
  static String formatLabel(String rawLabel, {required bool isSelected}) {
    final trimmed = rawLabel.trim();
    if (!isSelected) return trimmed;
    if (trimmed.startsWith('✓')) return trimmed;
    return '✓ $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bgColor;
    final Color fgColor;
    final BorderSide borderSide;

    if (isDark) {
      if (isSelected) {
        bgColor = StowSlipTheme.pureBlack;
        fgColor = StowSlipTheme.pureWhite;
        borderSide = const BorderSide(
          color: StowSlipTheme.pureWhite,
          width: 2.0,
        );
      } else {
        bgColor = StowSlipTheme.pureWhite;
        fgColor = StowSlipTheme.pureBlack;
        borderSide = const BorderSide(
          color: StowSlipTheme.pureWhite,
          width: 1.5,
        );
      }
    } else {
      if (isSelected) {
        bgColor = StowSlipTheme.pureWhite;
        fgColor = StowSlipTheme.pureBlack;
        borderSide = const BorderSide(
          color: StowSlipTheme.pureBlack,
          width: 2.0,
        );
      } else {
        bgColor = StowSlipTheme.pureBlack;
        fgColor = StowSlipTheme.pureWhite;
        borderSide = const BorderSide(
          color: StowSlipTheme.pureBlack,
          width: 1.5,
        );
      }
    }

    final displayLabel = formatLabel(label, isSelected: isSelected);

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel ?? displayLabel,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          disabledBackgroundColor: bgColor,
          disabledForegroundColor: fgColor,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: Size(compact ? 44 : 48, compact ? 40 : 48),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 10 : 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StowSlipTheme.buttonRadius),
            side: borderSide,
          ),
          textStyle: TextStyle(
            fontSize: compact ? 13 : 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(displayLabel),
      ),
    );
  }
}
