import 'package:material_ui/material_ui.dart';
import '../theme/stowslip_theme.dart';

/// Accessible pure monochrome button with four rounded corners and active tick.
///
/// - Light Mode unselected: #000000 bg, #FFFFFF text.
/// - Light Mode selected/active: #FFFFFF bg, #000000 text, '✓ ' prefix, #000000 outline.
/// - Dark Mode unselected: #FFFFFF bg, #000000 text.
/// - Dark Mode selected/active: #000000 bg, #FFFFFF text, '✓ ' prefix, #FFFFFF outline.
class MonochromeButton extends StatefulWidget {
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
  State<MonochromeButton> createState() => _MonochromeButtonState();
}

class _MonochromeButtonState extends State<MonochromeButton> {
  bool _focused = false;

  String get label => widget.label;
  VoidCallback? get onPressed => widget.onPressed;
  bool get isSelected => widget.isSelected;
  bool get compact => widget.compact;
  String? get semanticsLabel => widget.semanticsLabel;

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

    final displayLabel = MonochromeButton.formatLabel(
      label,
      isSelected: isSelected,
    );

    // Keyboard focus must be visible (WCAG 2.2 SC 2.4.7 / 2.4.11). The default
    // focus tint is nearly invisible on pure black or white, so a ring in the
    // label colour is drawn just inside the button edge while it has keyboard
    // focus. Being inset, it contrasts with the button fill on any background.
    final showFocusRing =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

    // One semantics node per button: the visible label is announced once,
    // together with its role, selected state and enabled state.
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      selected: isSelected,
      focusable: onPressed != null,
      focused: _focused,
      label: semanticsLabel ?? displayLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: CustomPaint(
        foregroundPainter: showFocusRing
            ? _FocusRingPainter(
                color: fgColor,
                radius: StowSlipTheme.buttonRadius,
              )
            : null,
        child: ElevatedButton(
          onPressed: onPressed,
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
          },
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
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const double inset = 4;
  static const double strokeWidth = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(inset);
    if (rect.width <= 0 || rect.height <= 0) return;
    final innerRadius = radius > inset ? radius - inset : 0.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(innerRadius)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
