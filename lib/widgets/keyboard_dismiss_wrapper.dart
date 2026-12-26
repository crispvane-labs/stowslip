import 'package:material_ui/material_ui.dart';

/// Dismisses the on-screen keyboard whenever the user taps or swipes outside
/// an active text input field.
class KeyboardDismissWrapper extends StatelessWidget {
  const KeyboardDismissWrapper({super.key, required this.child});

  final Widget child;

  void _dismissKeyboard() {
    final currentFocus = FocusManager.instance.primaryFocus;
    if (currentFocus != null && currentFocus.hasFocus) {
      currentFocus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _dismissKeyboard,
      onVerticalDragStart: (_) => _dismissKeyboard(),
      onHorizontalDragStart: (_) => _dismissKeyboard(),
      child: child,
    );
  }
}
