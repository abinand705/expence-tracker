import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

class FileExportResult {
  final bool success;
  final String? pathOrUri;
  final String? message;
  final bool shared;

  const FileExportResult({
    required this.success,
    this.pathOrUri,
    this.message,
    this.shared = false,
  });
}

class FileExportService {
  /// Saves or downloads file using FilePicker.saveFile (Web, Android SAF, Desktop)
  /// with a fallback to Share sheet.
  static Future<FileExportResult> saveOrDownloadFile({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(content));

    try {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        dialogTitle: 'Save $fileName',
      );
      if (uri != null) {
        return FileExportResult(
          success: true,
          pathOrUri: uri.toString(),
          message: 'Saved $fileName successfully',
        );
      }
    } catch (e) {
      debugPrint('FilePicker.saveFile exception: $e');
    }

    // If FilePicker.saveFile returned null or threw, fallback to Share sheet
    try {
      final xfile = XFile.fromData(
        bytes,
        name: fileName,
        mimeType: mimeType,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xfile],
          subject: fileName,
          text: 'MoneyTrack export: $fileName',
        ),
      );
      return FileExportResult(
        success: true,
        shared: true,
        message: 'Exported $fileName',
      );
    } catch (e) {
      debugPrint('Share fallback exception: $e');
      return FileExportResult(
        success: false,
        message: 'Failed to save or share file: $e',
      );
    }
  }

  /// Picks a JSON file for restore
  static Future<Map<String, dynamic>?> pickJsonFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (files.isEmpty) {
      return null;
    }

    final platformFile = files.first;
    final bytes = await platformFile.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('Selected file is empty.');
    }

    final content = utf8.decode(bytes);
    if (content.trim().isEmpty) {
      throw Exception('Selected file is empty or could not be read.');
    }

    final dynamic decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid JSON structure: expected a JSON object at root.');
    }

    return decoded;
  }
}
