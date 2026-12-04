import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/hub/screens/hub/memories_section.dart';
import 'package:mv_app/features/hub/screens/hub/notes_section.dart';
import 'package:mv_app/features/hub/screens/hub/todo_section.dart';
import 'package:mv_app/features/hub/screens/hub/vendors_section.dart';

class HubTab extends StatefulWidget {
  final FestivalModel festival;

  /// True while the festival is effectively locked (T10, D27): every write to
  /// its to-dos, notes and memories is hidden. Vendors are global, so they stay.
  final bool isLocked;

  const HubTab({super.key, required this.festival, this.isLocked = false});

  @override
  State<HubTab> createState() => _HubTabState();
}

class _HubTabState extends State<HubTab> with AutomaticKeepAliveClientMixin, MemoryUploader {
  @override
  bool get wantKeepAlive => true;

  final HubService _hubService = HubService();
  int _selectedChipIndex = 0; // Default: To-Do
  String _vendorSearchQuery = '';

  late Stream<List<TodoGroupModel>> _todoStream;
  late Stream<List<NoteModel>> _notesStream;
  late Stream<List<VendorModel>> _vendorsStream;
  late Stream<List<MemoryModel>> _memoriesStream;

  static const List<String> _chipLabels = ['To-Do', 'Notes', 'Vendors', 'Memories'];
  static const List<IconData> _chipIcons = [
    Icons.checklist,
    Icons.note_alt_outlined,
    Icons.phone,
    Icons.photo_library_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _initStreams();
  }

  @override
  void didUpdateWidget(HubTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.festival.id != widget.festival.id) {
      _initStreams();
    }
  }

  void _initStreams() {
    _todoStream = _hubService.getTodoGroupsStream(widget.festival.id);
    _notesStream = _hubService.getNotesStream(widget.festival.id);
    _vendorsStream = _hubService.getGlobalVendorsStream();
    _memoriesStream = _hubService.getMemoriesStream(widget.festival.id);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        // Horizontal Scrolling Chip Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _chipLabels.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final isSelected = _selectedChipIndex == index;
                return ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_chipIcons[index], size: 16,
                        color: isSelected
                            ? Theme.of(context).colorScheme.onSecondaryContainer
                            : Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Text(_chipLabels[index]),
                    ],
                  ),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _selectedChipIndex = index);
                    }
                  },
                );
              },
            ),
          ),
        ),

        const Divider(height: 1),

        // Active Subsection Content
        Expanded(
          child: _buildActiveSubsection(),
        ),
      ],
    );
  }

  Widget _buildActiveSubsection() {
    switch (_selectedChipIndex) {
      case 0:
        return TodoSection(festival: widget.festival, isLocked: widget.isLocked, stream: _todoStream);
      case 1:
        return NotesSection(festival: widget.festival, isLocked: widget.isLocked, stream: _notesStream);
      case 2:
        return VendorsSection(
          festival: widget.festival,
          isLocked: widget.isLocked,
          stream: _vendorsStream,
          searchQuery: _vendorSearchQuery,
          onSearchChanged: (val) {
            setState(() {
              _vendorSearchQuery = val;
            });
          },
        );
      case 3:
        return MemoriesSection(
          festival: widget.festival,
          isLocked: widget.isLocked,
          stream: _memoriesStream,
          isUploading: isUploadingMemory,
          onAddPhoto: () => pickAndUploadMemory(),
        );
      default:
        return const SizedBox.shrink();
    }
  }

}
