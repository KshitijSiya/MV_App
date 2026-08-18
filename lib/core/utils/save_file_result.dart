import 'dart:typed_data';

class SaveFileResult {
  final String? filePath;
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final bool isWeb;

  SaveFileResult({
    this.filePath,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    required this.isWeb,
  });
}
