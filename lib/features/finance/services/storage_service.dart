// lib/features/finance/services/storage_service.dart
// --- WEB-COMPATIBLE VERSION ---

import 'dart:typed_data'; // Required for Uint8List
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _imagePicker = ImagePicker();

  /// Picks an image from the user's gallery.
  /// Returns null if no image is selected.
  Future<XFile?> pickImage() async {
    try {
      final XFile? file =
          await _imagePicker.pickImage(source: ImageSource.gallery);
      return file;
    } catch (e) {
      print('Error picking image: $e');
      return null;
    }
  }

  /// Uploads the selected receipt image to Firebase Storage.
  /// [file] is the image file from image_picker
  /// [billId] is the unique ID of the bill this receipt belongs to
  /// Returns the public download URL of the uploaded image.
  Future<String> uploadReceiptImage(XFile file, String billId) async {
    try {
      // Create a unique file name to avoid overwrites
      final String fileExtension = file.name.split('.').last;
      final String fileName = '${const Uuid().v4()}.$fileExtension';

      // Create a reference to the path you want to upload to
      final Reference ref =
          _storage.ref().child('receipts').child(billId).child(fileName);

      // --- WEB FIX START ---
      // Instead of using File(file.path) which crashes Web,
      // we read the file as bytes and upload the data.
      // This works universally on Mobile and Web.
      final Uint8List fileBytes = await file.readAsBytes();
      
      final UploadTask uploadTask = ref.putData(
        fileBytes, 
        SettableMetadata(contentType: 'image/jpeg'), // Helps browser display it correctly
      );
      // --- WEB FIX END ---

      // Wait for the upload to complete
      final TaskSnapshot snapshot = await uploadTask;

      // Get the download URL
      final String downloadUrl = await snapshot.ref.getDownloadURL();

      return downloadUrl;
    } catch (e) {
      print('Error uploading receipt image: $e');
      rethrow;
    }
  }

  /// Deletes a receipt image from Firebase Storage.
  /// Used if an edit fails or a bill is permanently deleted.
  Future<void> deleteReceiptImage(String imageUrl) async {
    try {
      // Get reference from the URL
      final Reference ref = _storage.refFromURL(imageUrl);

      // Delete the file
      await ref.delete();
    } catch (e) {
      // We can silently fail here if the image doesn't exist
      print('Error deleting image: $e');
    }
  }
}