import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  bool openInNewTab = false,
}) async {
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsBytes(bytes);
  
  await Share.shareXFiles(
    [XFile(file.path, mimeType: mimeType)],
    subject: 'Exported Financial Report',
  );
}
