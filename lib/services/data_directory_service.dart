import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/emergency_slip.dart';
import '../models/vault_slip_record.dart';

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

  /// Writes all QR code, 1D barcode, active slip, and vault index data into
  /// the active data folder (creating `exports/` alongside it).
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
  });

  final Future<Directory> Function()? documentsDirectoryProvider;
  final Future<String?> Function()? directoryPicker;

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

      // 1. Save active slip (QR code, 1D barcode, currency, price, expiry).
      if (activeSlip != null) {
        final now = DateTime.now();
        final activeRecord = VaultSlipRecord(
          id: 'active_offline_slip',
          title: 'Active Emergency Slip',
          slip: activeSlip,
          createdAt: now,
          updatedAt: now,
        );
        final activeFile = File('${dir.path}${sep}active_slip.json');
        await activeFile.writeAsString(
          const JsonEncoder.withIndent('  ').convert(activeRecord.toJson()),
          flush: true,
        );
      }

      // 2. Save complete QR + 1D barcode records & metadata bundle.
      final bundle = {
        'schemaVersion': 1,
        'app': 'StowSlip',
        'folderName': DataDirectoryService.defaultFolderName,
        'syncedAt': DateTime.now().toUtc().toIso8601String(),
        'slipCount': vaultSlips.length,
        'slips': vaultSlips.map((s) => s.toJson()).toList(),
      };
      final dataFile = File('${dir.path}${sep}stowslip_all_data.json');
      await dataFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(bundle),
        flush: true,
      );

      final label = (customFolderPath?.trim().isNotEmpty ?? false)
          ? dir.path
          : 'Documents/${DataDirectoryService.defaultFolderName}';
      return FolderSyncResult(
        status: FolderSyncStatus.synced,
        message: 'Synced all QR codes, barcodes, and app data to $label.',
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
