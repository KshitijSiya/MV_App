// lib/features/finance/services/storage_service.dart
// --- CLOUDINARY VERSION (NO CREDIT CARD REQUIRED) ---

import 'dart:typed_data';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/safe_save.dart';

class StorageService {
  // Replace these strings with YOUR values from the Cloudinary Dashboard
  final String _cloudName = 'dfvst2rac'; 
  final String _uploadPreset = 'mv_app_preset'; 

  late final CloudinaryPublic _cloudinary;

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

  /// Uploads the receipt to Cloudinary.
  /// [file] is the image file.
  /// [billId] is used for the folder/tag (optional, but good for organization).
  Future<String> uploadReceiptImage(XFile file, String billId) async {
    try {
      Uint8List bytes = await file.readAsBytes();

      // Final safety net; the picker already checks this (CONVENTIONS §1).
      if (bytes.lengthInBytes > AppLimits.maxImageBytes) {
        throw const SafeSaveException(AppLimits.imageTooLargeMessage);
      }

      CloudinaryResponse response = await _cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          bytes,
          identifier: billId, // This acts as the file name
          folder: 'receipts', // Keeps your cloud organized
          resourceType: CloudinaryResourceType.Image,
        ),
      );

      return response.secureUrl;
    } catch (e) {
      print('Error uploading to Cloudinary: $e');
      rethrow;
    }
  }

  /// Uploads a memory image to Cloudinary (in a separate folder).
  Future<String> uploadMemoryImage(XFile file, String memoryId) async {
    try {
      Uint8List bytes = await file.readAsBytes();

      // Final safety net; the picker already checks this (CONVENTIONS §1).
      if (bytes.lengthInBytes > AppLimits.maxImageBytes) {
        throw const SafeSaveException(AppLimits.imageTooLargeMessage);
      }

      CloudinaryResponse response = await _cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          bytes,
          identifier: memoryId,
          folder: 'memories', // Separate folder for memories
          resourceType: CloudinaryResourceType.Image,
        ),
      );

      return response.secureUrl;
    } catch (e) {
      print('Error uploading memory to Cloudinary: $e');
      rethrow;
    }
  }
}