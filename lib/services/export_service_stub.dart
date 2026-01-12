import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

class ExportService {
  Future<String?> saveText(String filename, String content) async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save export',
      fileName: filename,
    );
    if (path == null) return null;
    final file = File(path);
    await file.writeAsString(content);
    return path;
  }

  Future<String?> saveBytes(
    String filename,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save export',
      fileName: filename,
    );
    if (path == null) return null;
    final file = File(path);
    await file.writeAsBytes(bytes);
    return path;
  }
}
