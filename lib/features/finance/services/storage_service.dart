// lib/features/finance/services/storage_service.dart
// --- CLOUDINARY VERSION (NO CREDIT CARD REQUIRED) ---

import 'dart:typed_data';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:image_picker/image_picker.dart';

class StorageService {
  // Replace these strings with YOUR values from the Cloudinary Dashboard
  final String _cloudName = 'dfvst2rac'; 
  final String _uploadPreset = 'mv_app_preset'; 

  late final CloudinaryPublic _cloudinary;
  final ImagePicker _imagePicker = ImagePicker();

  StorageService() {
    _cloudinary = CloudinaryPublic(_cloudName, _uploadPreset, cache: false);
  }

  static String getOptimizedImageUrl(String url, {int maxWidth = 1280}) {
    if (!url.contains('res.cloudinary.com') || !url.contains('/image/upload/')) {
      return url;
    }

    if (url.contains('/image/upload/f_auto,q_auto,')) {
      return url;
    }

    return url.replaceFirst(
      '/image/upload/',
      '/image/upload/f_auto,q_auto,w_$maxWidth,c_limit/',
    );
  }

  /// Picks an image from the user's gallery.
  Future<XFile?> pickImage() async {
    try {
      final XFile? file =
          await _imagePicker.pickImage(
            source: ImageSource.gallery,
            imageQuality: 80,
            maxWidth: 1280,
            maxHeight: 1280,
          );
      return file;
    } catch (e) {
      print('Error picking image: $e');
      return null;
    }
  }

  /// Uploads the receipt to Cloudinary.
  /// [file] is the image file.
  /// [billId] is used for the folder/tag (optional, but good for organization).
  Future<String> uploadReceiptImage(XFile file, String billId) async {
    try {
      // 1. Prepare the file for upload
      // CloudinaryFile.fromFile works for Mobile
      // CloudinaryFile.fromByteData works for Web
      
      CloudinaryResponse response;

      // We use bytes to be 100% Web Compatible + Mobile Compatible
      Uint8List bytes = await file.readAsBytes();

      response = await _cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          bytes,
          identifier: billId, // This acts as the file name
          folder: 'receipts', // Keeps your cloud organized
          resourceType: CloudinaryResourceType.Image,
        ),
      );

      // 2. Return the Secure URL (https link)
      return response.secureUrl;
    } catch (e) {
      print('Error uploading to Cloudinary: $e');
      rethrow;
    }
  }

  /// Deleting is harder with Unsigned uploads for security reasons.
  /// Usually, we just ignore deleting for simple apps, or you delete manually 
  /// on the Cloudinary dashboard if you really need space.
  Future<void> deleteReceiptImage(String imageUrl) async {
    // For now, we do nothing. 
    // Cloudinary "Unsigned" API usually doesn't allow deletion from the app 
    // to prevent hackers from deleting your whole database.
    print("Skipping deletion for Cloudinary (Safe mode)");
  }
}