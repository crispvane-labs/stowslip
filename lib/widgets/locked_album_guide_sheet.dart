import 'package:material_ui/material_ui.dart';
import '../widgets/monochrome_button.dart';

enum _GuidePlatform { ios, android }

/// Pure monochrome guided handoff sheet shown after saving a zero-EXIF slip
/// to Photos, explaining how to move the slip into the OS Hidden Album (iOS)
/// or Google Photos Locked Folder (Android).
class LockedAlbumGuideSheet extends StatefulWidget {
  const LockedAlbumGuideSheet({super.key, this.albumName = 'StowSlip'});

  final String albumName;

  @override
  State<LockedAlbumGuideSheet> createState() => _LockedAlbumGuideSheetState();
}

class _LockedAlbumGuideSheetState extends State<LockedAlbumGuideSheet> {
  _GuidePlatform _platform = _GuidePlatform.ios;

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    final steps = _platform == _GuidePlatform.ios
        ? [
            '1. Open the Apple Photos app and open the "${widget.albumName}" album.',
            '2. Open your newly saved emergency slip image.',
            '3. Tap the More (•••) button in the top-right corner and tap "Hide".',
            '4. Your slip is now protected inside your Face ID / Touch ID Hidden Album.',
          ]
        : [
            '1. Open Google Photos and locate your saved slip in the "${widget.albumName}" album.',
            '2. Open the image and swipe up (or tap the More ⋮ menu).',
            '3. Tap "Move to Locked Folder" and confirm with your device screen lock.',
            '4. Your slip is now protected inside your biometric Locked Folder.',
          ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Saved to Photos (Zero-EXIF)',
              style: TextStyle(
                color: fg,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Because iOS and Android do not allow third-party apps to write '
              'directly into system Locked/Hidden folders, follow these quick '
              'steps to lock your slip:',
              style: TextStyle(color: fg, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: MonochromeButton(
                    label: 'iPhone / iPad',
                    compact: true,
                    isSelected: _platform == _GuidePlatform.ios,
                    onPressed: () =>
                        setState(() => _platform = _GuidePlatform.ios),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MonochromeButton(
                    label: 'Android',
                    compact: true,
                    isSelected: _platform == _GuidePlatform.android,
                    onPressed: () =>
                        setState(() => _platform = _GuidePlatform.android),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(color: fg, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: steps
                    .map(
                      (step) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          step,
                          style: TextStyle(
                            color: fg,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 16),
            MonochromeButton(
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
