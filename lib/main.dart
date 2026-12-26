import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'screens/slip_editor_screen.dart';
import 'services/documents_export_service.dart';
import 'services/photos_saver_service.dart';
import 'theme/stowslip_theme.dart';

void main() {
  runApp(const StowSlipApp());
}

class StowSlipApp extends StatefulWidget {
  const StowSlipApp({
    super.key,
    this.initialThemeMode = ThemeMode.system,
    this.photosSaver,
    this.documentsExporter,
    this.imageExporter,
  });

  final ThemeMode initialThemeMode;
  final PhotosSaverService? photosSaver;
  final DocumentsExportService? documentsExporter;
  final Future<Uint8List> Function(GlobalKey boundaryKey)? imageExporter;

  @override
  State<StowSlipApp> createState() => _StowSlipAppState();
}

class _StowSlipAppState extends State<StowSlipApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StowSlip',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: StowSlipTheme.light(),
      darkTheme: StowSlipTheme.dark(),
      home: SlipEditorScreen(
        themeMode: _themeMode,
        onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
        photosSaver: widget.photosSaver,
        documentsExporter: widget.documentsExporter,
        imageExporter: widget.imageExporter,
      ),
    );
  }
}
