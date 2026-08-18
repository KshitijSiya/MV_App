import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'save_file_result.dart';

Future<SaveFileResult> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsBytes(bytes);
  
  return SaveFileResult(
    filePath: file.path,
    fileName: fileName,
    mimeType: mimeType,
    bytes: bytes,
    isWeb: false,
  );
}

Future<void> openExportedFile(SaveFileResult result) async {
  if (result.filePath != null) {
    await OpenFilex.open(result.filePath!);
  }
}

Future<void> shareExportedFile(SaveFileResult result) async {
  if (result.filePath != null) {
    await Share.shareXFiles(
      [XFile(result.filePath!, mimeType: result.mimeType)],
      subject: 'Financial Report: ${result.fileName}',
    );
  }
}
