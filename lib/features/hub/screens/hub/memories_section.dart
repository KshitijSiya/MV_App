// lib/features/hub/screens/hub/memories_section.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/hub/screens/hub/hub_section_helpers.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/app_network_image.dart';
import 'package:mv_app/core/widgets/receipt_image_picker.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';
import 'package:mv_app/features/hub/screens/hub/hub_tab.dart';

/// Festival memories: up to ${AppLimits.maxMemories} photos (D31).
class MemoriesSection extends StatefulWidget {
  const MemoriesSection({
    super.key,
    required this.festival,
    required this.isLocked,
    required this.stream,
    required this.isUploading,
    required this.onAddPhoto,
  });

  final FestivalModel festival;

  /// The festival is locked (T10): its write controls are hidden.
  final bool isLocked;
  final Stream<List<MemoryModel>> stream;

  /// A photo is uploading (state kept by [HubTab], see [MemoryUploader]).
  final bool isUploading;
  final VoidCallback onAddPhoto;

  @override
  State<MemoriesSection> createState() => _MemoriesSectionState();
}

class _MemoriesSectionState extends State<MemoriesSection> with HubSectionHelpers<MemoriesSection> {
  final HubService _hubService = HubService();

  bool get _locked => widget.isLocked;

  @override
  bool get isHubLocked => _locked;

  // ==========================================
  // 📸 MEMORIES GALLERY (Max 3)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MemoryModel>>(
      stream: widget.stream,
      builder: (context, snapshot) {
        final memories = snapshot.data ?? [];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${memories.length} / ${AppLimits.maxMemories} Photos',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  Builder(
                    builder: (context) {
                      final user = context.watch<CurrentUserProvider>();
                      if (_locked || !user.canWrite || memories.length >= AppLimits.maxMemories) {
                        return const SizedBox.shrink();
                      }
                      return widget.isUploading 
                          ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
                          : OnlineOnly(child: TextButton.icon(
                              onPressed: () => widget.onAddPhoto(),
                              icon: const Icon(Icons.add_a_photo, size: 18),
                              label: const Text('Add Photo'),
                            ));
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: memories.isEmpty
                  ? buildEmptyState(Icons.photo_library_outlined, 'No memories yet')
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: memories.length,
                      itemBuilder: (context, index) {
                        final memory = memories[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => FullscreenImageScreen(imageUrl: memory.imageUrl),
                                ),
                              );
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Stack(
                                  children: [
                                    AppNetworkImage(
                                      StorageService.getOptimizedImageUrl(memory.imageUrl, maxWidth: 1024),
                                      height: 300,
                                      width: double.infinity,
                                    ),
                                    // Delete button
                                    Positioned(
                                      top: 8,
                                      right: 8,
                                      child: Builder(
                                        builder: (context) {
                                          final user = context.watch<CurrentUserProvider>();
                                          final canDelete = !_locked && PermissionService.canManageHubItem(
                                            createdBy: memory.createdBy,
                                            createdAt: memory.createdAt,
                                            currentUserUid: user.uidOrEmpty,
                                            currentUserRole: user.role,
                                          );

                                          if (!canDelete) return const SizedBox.shrink();
      
                                          return OnlineOnly(child: GestureDetector(
                                            onTap: () => showDeleteConfirmation('Delete this memory photo permanently?',
                                                () => _hubService.deleteMemory(festivalId: widget.festival.id, memoryId: memory.id)),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.6),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.delete, color: Colors.white, size: 20),
                                            ),
                                          ));
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                if (memory.caption.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                                    child: Text(memory.caption, style: Theme.of(context).textTheme.bodyLarge),
                                  ),
                                Padding(
                                  padding: EdgeInsets.fromLTRB(12, memory.caption.isNotEmpty ? 0 : 12, 12, 12),
                                  child: Text('Added by ${memory.creatorName} on ${DateFormat.yMMMd().format(memory.createdAt)}', 
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey)),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Picks, uploads and saves a memory photo. Mixed into [HubTab]'s state, so
/// an upload keeps going (and its spinner stays) while the user switches
/// sections (T11: moved as is from hub_tab.dart).
mixin MemoryUploader on State<HubTab> {
  final HubService _uploadHubService = HubService();
  bool isUploadingMemory = false;

  Future<void> pickAndUploadMemory() async {
    if (isUploadingMemory) return;

    final canAdd = await _uploadHubService.canAddMemory(widget.festival.id);
    if (!canAdd) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(HubService.memoryLimitMessage)),
        );
      }
      return;
    }

    if (!mounted) return;
    final picked = await pickPhoto(context, preset: ImagePreset.memory, allowCamera: false);
    if (picked == null) return;

    // Show caption dialog
    if (!mounted) return;
    final captionController = TextEditingController();
    final captionResult = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Caption (optional)'),
        content: TextField(
          controller: captionController,
          inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxCaptionLength)],
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null), // Cancel aborts upload
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''), // Skip uploads without caption
            child: const Text('Skip'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, captionController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (captionResult == null) return; // User pressed Cancel
    final caption = captionResult;

    if (!mounted) return;
    setState(() {
      isUploadingMemory = true;
    });
    final user = context.read<CurrentUserProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Uploading memory photo...')),
    );

    try {
      // Check the limit again right before uploading (someone may have added
      // a photo while this one was being picked), so a full festival never
      // uploads anything (T07, D31). The save's transaction is the real check.
      if (!await _uploadHubService.canAddMemory(widget.festival.id)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(HubService.memoryLimitMessage)),
          );
        }
        return;
      }
      if (!mounted) return;

      // Photo first, as its own step, then the Firestore save (CONVENTIONS §1).
      final imageUrl = await runSafeUpload(
        context,
        () => StorageService().uploadMemoryImage(
          picked.file,
          'memory_${widget.festival.id}_${DateTime.now().millisecondsSinceEpoch}',
        ),
      );
      if (imageUrl == null || !mounted) return;

      await runSafeSave(
        context,
        () async {
          await _uploadHubService.addMemory(
            festivalId: widget.festival.id,
            memory: MemoryModel(
              id: '',
              imageUrl: imageUrl,
              caption: caption,
              createdBy: user.uidOrEmpty,
              creatorName: user.username,
              createdAt: DateTime.now(),
            ),
          );
        },
        successMessage: 'Memory photo saved!',
      );
    } finally {
      if (mounted) {
        setState(() {
          isUploadingMemory = false;
        });
      }
    }
  }
}
