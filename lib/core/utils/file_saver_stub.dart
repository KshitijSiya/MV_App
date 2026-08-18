import 'dart:typed_data';
import 'save_file_result.dart';

Future<SaveFileResult> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  throw UnsupportedError('Platform not supported');
}

Future<void> openExportedFile(SaveFileResult result) async {
  throw UnsupportedError('Platform not supported');
}

Future<void> shareExportedFile(SaveFileResult result) async {
  throw UnsupportedError('Platform not supported');
}
