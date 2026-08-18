import 'dart:typed_data';
import 'dart:html' as html;
import 'save_file_result.dart';

Future<SaveFileResult> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  return SaveFileResult(
    filePath: null,
    fileName: fileName,
    mimeType: mimeType,
    bytes: bytes,
    isWeb: true,
  );
}

Future<void> openExportedFile(SaveFileResult result) async {
  final blob = html.Blob([result.bytes], result.mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
  html.Url.revokeObjectUrl(url);
}

Future<void> shareExportedFile(SaveFileResult result) async {
  final blob = html.Blob([result.bytes], result.mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute("download", result.fileName)
    ..click();
  html.Url.revokeObjectUrl(url);
}
