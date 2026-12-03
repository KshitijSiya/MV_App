// lib/core/widgets/receipt_image_picker.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/widgets/app_network_image.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';

/// Compression settings for a picked photo (CONVENTIONS §1).
enum ImagePreset {
  receipt(AppLimits.receiptImageMaxSize, AppLimits.receiptImageQuality),
  memory(AppLimits.memoryImageMaxSize, AppLimits.memoryImageQuality);

  const ImagePreset(this.maxSize, this.quality);
  final double maxSize;
  final int quality;
}

/// A photo that was picked, compressed and passed the 2 MB check.
class PickedPhoto {
  const PickedPhoto(this.file, this.bytes);
  final XFile file;
  final Uint8List bytes;
}

/// Picks one photo, compressed with [preset], and checks the 2 MB limit
/// straight away. Returns null if the user cancels or the photo is too big
/// (a message is shown in that case).
///
/// With [allowCamera] a camera/gallery bottom sheet is shown first;
/// otherwise the gallery opens directly.
Future<PickedPhoto?> pickPhoto(
  BuildContext context, {
  required ImagePreset preset,
  bool allowCamera = true,
}) async {
  ImageSource? source = ImageSource.gallery;
  if (allowCamera) {
    source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.image),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
  }

  if (!context.mounted) return null;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;

  try {
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: preset.quality,
      maxWidth: preset.maxSize,
      maxHeight: preset.maxSize,
    );
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > AppLimits.maxImageBytes) {
      messenger?.showSnackBar(
        SnackBar(content: const Text(AppLimits.imageTooLargeMessage), backgroundColor: errorColor),
      );
      return null;
    }
    return PickedPhoto(file, bytes);
  } catch (e) {
    debugPrint('Error picking image: $e');
    messenger?.showSnackBar(
      SnackBar(content: const Text('Could not open that photo. Please try another one.'), backgroundColor: errorColor),
    );
    return null;
  }
}

/// Receipt photo section for the add and edit receipt screens:
/// preview (new photo from bytes, or the existing one from its URL),
/// a remove action, and a button that picks a new photo.
class ReceiptImagePicker extends StatelessWidget {
  const ReceiptImagePicker({
    super.key,
    required this.photo,
    required this.onPicked,
    required this.onRemoved,
    this.existingUrl,
    this.preset = ImagePreset.receipt,
    this.pickLabel = 'Upload Receipt (Optional)',
    this.changeLabel = 'Change Receipt',
    this.showEmptyPlaceholder = false,
  });

  /// The newly picked photo, if any.
  final PickedPhoto? photo;

  /// The photo already saved (edit screen), shown when no new photo is picked.
  final String? existingUrl;

  final ValueChanged<PickedPhoto> onPicked;

  /// Called when the user removes the new or the existing photo.
  final VoidCallback onRemoved;

  final ImagePreset preset;
  final String pickLabel;
  final String changeLabel;

  /// Show a "No receipt image uploaded." box when there is no photo.
  final bool showEmptyPlaceholder;

  Future<void> _pick(BuildContext context) async {
    final picked = await pickPhoto(context, preset: preset);
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final hasExisting = existingUrl != null && existingUrl!.isNotEmpty;
    final hasAny = photo != null || hasExisting;

    Widget preview;
    if (photo != null) {
      preview = Column(
        children: [
          const Text('Receipt Preview:'),
          const SizedBox(height: 8),
          Image.memory(photo!.bytes, height: 200, fit: BoxFit.cover),
          TextButton(onPressed: onRemoved, child: const Text('Remove Image')),
        ],
      );
    } else if (hasExisting) {
      preview = Column(
        children: [
          const Text('Current Image:'),
          const SizedBox(height: 8),
          AppNetworkImage(
            StorageService.getOptimizedImageUrl(existingUrl!, maxWidth: 800),
            height: 200,
          ),
          TextButton(
            onPressed: onRemoved,
            child: const Text('Remove Current Image', style: TextStyle(color: Colors.red)),
          ),
        ],
      );
    } else if (showEmptyPlaceholder) {
      preview = Container(
        height: 100,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!),
        ),
        child: Center(
          child: Text('No receipt image uploaded.', style: TextStyle(color: Colors.grey[600])),
        ),
      );
    } else {
      preview = const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        preview,
        const SizedBox(height: 16),
        TextButton.icon(
          icon: const Icon(Icons.camera_alt),
          label: Text(hasAny ? changeLabel : pickLabel),
          onPressed: () => _pick(context),
        ),
      ],
    );
  }
}
