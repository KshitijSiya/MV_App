import 'dart:typed_data';
import 'dart:html' as html;

Future<void> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  bool openInNewTab = false,
}) async {
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  if (openInNewTab) {
    html.window.open(url, '_blank');
  } else {
    final anchor = html.AnchorElement(href: url)
      ..setAttribute("download", fileName)
      ..click();
    html.Url.revokeObjectUrl(url);
  }
}
