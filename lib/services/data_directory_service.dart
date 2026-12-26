import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/emergency_slip.dart';
import '../models/vault_slip_record.dart';
import 'vault_storage_service.dart';

/// Result of picking or syncing the StowSlip data folder.
enum FolderSyncStatus { synced, cancelled, failed }

class FolderSyncResult {
  const FolderSyncResult({
    required this.status,
    required this.message,
    this.folderPath,
  });

  final FolderSyncStatus status;
  final String message;
  final String? folderPath;
}

/// Manages StowSlip's default `Documents/StowSlip_app_data` directory and
/// user-chosen alternate local or cloud-drive folders (Google Drive, iCloud
/// Drive, Dropbox, OneDrive) via native OS file-provider folder picking with
/// zero OAuth secrets or direct network calls.
abstract class DataDirectoryService {
  static const String defaultFolderName = 'StowSlip_app_data';

  /// Resolves the active storage directory (`<Documents>/StowSlip_app_data` by
  /// default, or [customFolderPath] when selected in Settings).
  Future<Directory> resolveDataDirectory({String? customFolderPath});

  /// Opens the native OS folder picker so the user can choose an alternate
  /// local folder or mounted Google Drive, iCloud Drive, Dropbox, or OneDrive
  /// folder.
  Future<String?> pickAlternateFolder();

  /// Checks that [folderPath] can really be used as the data folder (it is a
  /// file-system path and the app may create and write files in it). Returns
  /// `null` when usable, otherwise a message explaining why it was rejected.
  Future<String?> validateFolder(String folderPath);

  /// Writes the active slip and the vault bundle into the active data folder
  /// (creating `exports/` alongside it). Slip contents are always written
  /// AES-256-GCM encrypted; they are never stored in plaintext.
  Future<FolderSyncResult> syncAllAppData({
    String? customFolderPath,
    required EmergencySlip? activeSlip,
    required List<VaultSlipRecord> vaultSlips,
  });
}

class LocalDataDirectoryService implements DataDirectoryService {
  const LocalDataDirectoryService({
    this.documentsDirectoryProvider,
    this.directoryPicker,
    this.payloadProtector,
  });

  static const String activeSlipFileName = 'active_slip.json';
  static const String allDataFileName = 'stowslip_all_data.json';

  final Future<Directory> Function()? documentsDirectoryProvider;
  final Future<String?> Function()? directoryPicker;

  /// Encrypts slip contents before they are written. When absent, slip
  /// contents are omitted from the folder rather than written in plaintext.
  final VaultPayloadProtector? payloadProtector;

  @override
  Future<Directory> resolveDataDirectory({String? customFolderPath}) async {
    final trimmed = customFolderPath?.trim() ?? '';
    final Directory target;
    if (trimmed.isNotEmpty) {
      target = Directory(trimmed);
    } else {
      final docsDir = await (documentsDirectoryProvider ??
          getApplicationDocumentsDirectory)();
      target = Directory(
        '${docsDir.path}${Platform.pathSeparator}${DataDirectoryService.defaultFolderName}',
      );
    }
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
    return target;
  }

  @override
  Future<String?> pickAlternateFolder() async {
    if (directoryPicker != null) {
      return directoryPicker!();
    }
    final uri = await FilePicker.pickDirectory(
      dialogTitle:
          'Choose StowSlip Folder (Local, Google Drive, iCloud Drive, Dropbox, or OneDrive)',
    );
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      return uri.toFilePath();
    }
    return uri.toString();
  }

  @override
  Future<String?> validateFolder(String folderPath) async {
    final trimmed = folderPath.trim();
    const unusable =
        'StowSlip cannot write directly to that location. Choose a folder in '
        'device storage (for example inside Documents). The current data '
        'folder was kept.';
    if (trimmed.isEmpty) return unusable;
    // Android Storage Access Framework and other document providers hand back
    // `content://` style URIs that are not file-system paths.
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(trimmed)) {
      return unusable;
    }
    try {
      final dir = Directory(trimmed);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File(
        '${dir.path}${Platform.pathSeparator}.stowslip_write_test',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return null;
    } catch (_) {
      return unusable;
    }
  }

  @override
  Future<FolderSyncResult> syncAllAppData({
    String? customFolderPath,
    required EmergencySlip? activeSlip,
    required List<VaultSlipRecord> vaultSlips,
  }) async {
    try {
      final dir = await resolveDataDirectory(
        customFolderPath: customFolderPath,
      );
      final sep = Platform.pathSeparator;

      // Ensure exports/ subfolder exists for PNG & PDF slip files.
      final exportsDir = Directory('${dir.path}${sep}exports');
      if (!await exportsDir.exists()) {
        await exportsDir.create(recursive: true);
      }

      final protector = payloadProtector;

      // 1. Save active slip (QR code, 1D barcode, currency, price, expiry),
      //    encrypted. A leftover plaintext copy from an older version is
      //    removed when no protector is available.
      final activeFile = File('${dir.path}$sep$activeSlipFileName');
      if (activeSlip != null && protector != null) {
        final now = DateTime.now();
        final activeRecord = VaultSlipRecord(
          id: 'active_offline_slip',
          title: 'Active Emergency Slip',
          slip: activeSlip,
          createdAt: now,
          updatedAt: now,
        );
        await activeFile.writeAsString(
          await protector.protect(jsonEncode(activeRecord.toJson())),
          flush: true,
        );
      } else if (protector == null && await activeFile.exists()) {
        final existing = await activeFile.readAsString();
        if (!VaultCipher.isEnvelope(existing)) {
          await activeFile.delete();
        }
      }

      // 2. Save the vault bundle. Only non-sensitive metadata is readable; all
      //    slip records are stored inside an AES-256-GCM envelope.
      final bundle = <String, dynamic>{
        'schemaVersion': 2,
        'app': 'StowSlip',
        'folderName': DataDirectoryService.defaultFolderName,
        'syncedAt': DateTime.now().toUtc().toIso8601String(),
        'slipCount': vaultSlips.length,
        'encryption': protector == null ? 'slips-omitted' : 'AES-256-GCM',
        if (protector != null)
          'slipsEncrypted': jsonDecode(
            await protector.protect(
              jsonEncode(vaultSlips.map((s) => s.toJson()).toList()),
            ),
          ),
      };
      final dataFile = File('${dir.path}$sep$allDataFileName');
      await dataFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(bundle),
        flush: true,
      );

      final label = (customFolderPath?.trim().isNotEmpty ?? false)
          ? dir.path
          : 'Documents/${DataDirectoryService.defaultFolderName}';
      return FolderSyncResult(
        status: FolderSyncStatus.synced,
        message:
            'Synced all QR codes, barcodes, and app data (encrypted) to $label.',
        folderPath: dir.path,
      );
    } catch (_) {
      return const FolderSyncResult(
        status: FolderSyncStatus.failed,
        message:
            'Could not write to the selected folder. Check folder permissions '
            'or choose another local / cloud-drive folder.',
      );
    }
  }
}

/// Deterministic in-memory folder service for widget tests.
class InMemoryDataDirectoryService implements DataDirectoryService {
  InMemoryDataDirectoryService({this.pickedFolderPath});

  String? pickedFolderPath;
  int syncCalls = 0;
  String? lastSyncedCustomPath;

  @override
  Future<Directory> resolveDataDirectory({String? customFolderPath}) async {
    final path = (customFolderPath?.trim().isNotEmpty ?? false)
        ? customFolderPath!.trim()
        : '/Documents/${DataDirectoryService.defaultFolderName}';
    return Directory(path);
  }

  @override
  Future<String?> pickAlternateFolder() async => pickedFolderPath;

  /// Set to simulate a folder the app is not allowed to write to.
  String? validationError;

  @override
  Future<String?> validateFolder(String folderPath) async => validationError;

  @override
  Future<FolderSyncResult> syncAllAppData({
    String? customFolderPath,
    required EmergencySlip? activeSlip,
    required List<VaultSlipRecord> vaultSlips,
  }) async {
    syncCalls++;
    lastSyncedCustomPath = customFolderPath;
    final label = (customFolderPath?.trim().isNotEmpty ?? false)
        ? customFolderPath!.trim()
        : 'Documents/${DataDirectoryService.defaultFolderName}';
    return FolderSyncResult(
      status: FolderSyncStatus.synced,
      message: 'Synced all QR codes, barcodes, and app data to $label.',
      folderPath: label,
    );
  }
}
