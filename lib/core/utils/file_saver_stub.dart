import 'dart:typed_data';

Future<void> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  bool openInNewTab = false,
}) async {
  throw UnsupportedError('Platform not supported');
}
