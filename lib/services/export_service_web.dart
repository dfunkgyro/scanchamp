import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';

class ExportService {
  Future<String?> saveText(String filename, String content) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    return saveBytes(filename, bytes, mimeType: 'text/plain');
  }

  Future<String?> saveBytes(
    String filename,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final blob = html.Blob([bytes], mimeType);
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)
      ..download = filename
      ..style.display = 'none';
    html.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    html.Url.revokeObjectUrl(url);
    return filename;
  }
}
