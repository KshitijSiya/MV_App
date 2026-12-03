import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/receipt_image_picker.dart';
import 'package:mv_app/core/widgets/vendor_tile.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/hub/widgets/add_vendor_dialog.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';

class HubTab extends StatefulWidget {
  final FestivalModel festival;

  const HubTab({super.key, required this.festival});

  @override
  State<HubTab> createState() => _HubTabState();
}

class _HubTabState extends State<HubTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final HubService _hubService = HubService();
  int _selectedChipIndex = 0; // Default: To-Do
  String _vendorSearchQuery = '';
  bool _isUploadingMemory = false;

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
        return _buildTodoSection();
      case 1:
        return _buildNotesSection();
      case 2:
        return _buildVendorsSection();
      case 3:
        return _buildMemoriesSection();
      default:
        return const SizedBox.shrink();
    }
  }

  // ==========================================
  // ☑️ TO-DO / TO-BUY GROUPED CHECKLIST
  // ==========================================
  Widget _buildTodoSection() {
    return StreamBuilder<List<TodoGroupModel>>(
      stream: _todoStream,
      builder: (context, snapshot) {
        var groups = snapshot.data ?? [];
        
        // Smart Sort: Incomplete groups on top (by oldest first), Completed groups at bottom
        groups.sort((a, b) {
          if (a.isAllDone && !b.isAllDone) return 1;
          if (!a.isAllDone && b.isAllDone) return -1;
          return a.createdAt.compareTo(b.createdAt);
        });

        final totalItems = groups.fold<int>(0, (sum, g) => sum + g.items.length);
        final completedItems = groups.fold<int>(0, (sum, g) => sum + g.completedCount);

        return Column(
          children: [
            // Progress bar header
            if (totalItems > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('$completedItems / $totalItems Tasks',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                        Text('${totalItems > 0 ? (completedItems / totalItems * 100).toInt() : 0}%',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: totalItems > 0 ? completedItems / totalItems : 0,
                        minHeight: 8,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),

            // Group list
            Expanded(
              child: groups.isEmpty
                  ? _buildEmptyState(Icons.checklist, 'No checklists yet')
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: groups.length,
                      itemBuilder: (context, index) => _buildTodoGroupCard(groups[index]),
                    ),
            ),

            // Add group FAB
            _buildAddButton('Add Group', () => _showAddTodoGroupDialog()),
          ],
        );
      },
    );
  }

  Widget _buildTodoGroupCard(TodoGroupModel group) {
    return Builder(
      builder: (context) {
        final user = context.watch<CurrentUserProvider>();
        final canManage = PermissionService.canManageHubItem(
          createdBy: group.createdBy,
          createdAt: group.createdAt,
          currentUserUid: user.uidOrEmpty,
          currentUserRole: user.role,
        );
        final canCheck = user.canWrite;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ExpansionTile(
            initiallyExpanded: !group.isAllDone,
            leading: Checkbox(
              value: group.isAllDone && group.items.isNotEmpty,
              tristate: true,
              onChanged: canCheck ? (val) => _toggleEntireGroup(group, canCheck) : null,
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    group.title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: group.isAllDone && group.items.isNotEmpty ? TextDecoration.lineThrough : null,
                      color: group.isAllDone && group.items.isNotEmpty ? Colors.grey : null,
                    ),
                  ),
                ),
                Text('by ${group.creatorName}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            subtitle: Text('${group.completedCount} / ${group.items.length} done'),
            trailing: canManage
                ? PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'add_item') {
                        _showAddTodoItemDialog(group);
                      } else if (val == 'rename') {
                        _showRenameTodoGroupDialog(group);
                      } else if (val == 'delete') {
                        _showDeleteConfirmation('Delete "${group.title}" group permanently?',
                            () => _hubService.deleteTodoGroup(festivalId: widget.festival.id, groupId: group.id));
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'add_item', child: Text('Add Items')),
                      const PopupMenuItem(value: 'rename', child: Text('Rename Group')),
                      const PopupMenuItem(value: 'delete', child: Text('Delete Group', style: TextStyle(color: Colors.red))),
                    ],
                  )
                : null,
            children: group.items.map((item) {
              return ListTile(
                leading: Checkbox(
                  value: item.isDone,
                  onChanged: canCheck ? (val) => _toggleTodoItem(group, item) : null,
                ),
                title: Text(
                  item.text,
                  style: TextStyle(
                    decoration: item.isDone ? TextDecoration.lineThrough : null,
                    color: item.isDone ? Colors.grey : null,
                  ),
                ),
                subtitle: item.isDone && item.completedByName.isNotEmpty
                    ? Text('✓ by ${item.completedByName}', 
                        style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 11))
                    : null,
                dense: true,
              );
            }).toList(),
          ),
        );
      },
    );
  }

  void _toggleTodoItem(TodoGroupModel group, TodoItemModel item) {
    final currentUserName = context.read<CurrentUserProvider>().username;
    final newIsDone = !item.isDone;
    final updatedItems = group.items.map((i) {
      if (i.id == item.id) {
        return TodoItemModel(
          id: i.id,
          text: i.text,
          isDone: newIsDone,
          createdBy: i.createdBy,
          creatorName: i.creatorName,
          completedByName: newIsDone ? currentUserName : '',
          createdAt: i.createdAt,
        );
      }
      return i;
    }).toList();

    runSafeSave(
      context,
      () => _hubService.updateTodoGroupItems(
        festivalId: widget.festival.id,
        groupId: group.id,
        items: updatedItems,
      ),
    );
  }

  void _toggleEntireGroup(TodoGroupModel group, bool canCheck) {
    if (!canCheck) return;
    final currentUserName = context.read<CurrentUserProvider>().username;
    final newIsDone = !group.isAllDone;
    final updatedItems = group.items.map((i) {
      return TodoItemModel(
        id: i.id,
        text: i.text,
        isDone: newIsDone,
        createdBy: i.createdBy,
        creatorName: i.creatorName,
        completedByName: newIsDone ? currentUserName : '',
        createdAt: i.createdAt,
      );
    }).toList();

    runSafeSave(
      context,
      () => _hubService.updateTodoGroupItems(
        festivalId: widget.festival.id,
        groupId: group.id,
        items: updatedItems,
      ),
    );
  }

  void _removeTodoItem(TodoGroupModel group, TodoItemModel item) {
    final updatedItems = group.items.where((i) => i.id != item.id).toList();
    runSafeSave(
      context,
      () => _hubService.updateTodoGroupItems(
        festivalId: widget.festival.id,
        groupId: group.id,
        items: updatedItems,
      ),
    );
  }

  void _showAddTodoGroupDialog() {
    final titleController = TextEditingController();
    final itemsController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Checklist Group'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Group Name'),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: itemsController,
                decoration: const InputDecoration(
                  labelText: 'Tasks (Optional)',
                  hintText: 'Enter multiple items line-by-line',
                  alignLabelWithHint: true,
                ),
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Create',
            onPressed: () async {
              if (titleController.text.trim().isEmpty) {
                _showValidation(ctx, 'Please enter a group name.');
                return;
              }
              final user = ctx.read<CurrentUserProvider>();
              final userName = user.username;

              final rawItems = itemsController.text
                  .split('\n')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .map((e) => e.length > AppLimits.maxNameLength ? e.substring(0, AppLimits.maxNameLength) : e)
                  .toList();

              final newItems = rawItems.map((text) => TodoItemModel(
                id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                text: text,
                createdBy: user.uidOrEmpty,
                creatorName: userName,
                createdAt: DateTime.now(),
              )).toList();

              final ok = await runSafeSave(
                ctx,
                () => _hubService.addTodoGroup(
                  festivalId: widget.festival.id,
                  group: TodoGroupModel(
                    id: '',
                    title: titleController.text.trim(),
                    items: newItems,
                    createdBy: user.uidOrEmpty,
                    creatorName: userName,
                    createdAt: DateTime.now(),
                  ),
                ),
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showAddTodoItemDialog(TodoGroupModel group) {
    final itemsController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add to "${group.title}"'),
        content: TextField(
          controller: itemsController,
          decoration: const InputDecoration(
            labelText: 'New Tasks',
            hintText: 'Enter multiple items line-by-line',
            alignLabelWithHint: true,
          ),
          autofocus: true,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Add',
            onPressed: () async {
              if (itemsController.text.trim().isEmpty) {
                _showValidation(ctx, 'Please enter at least one task.');
                return;
              }
              final user = ctx.read<CurrentUserProvider>();
              final userName = user.username;
              final rawItems = itemsController.text
                  .split('\n')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .map((e) => e.length > AppLimits.maxNameLength ? e.substring(0, AppLimits.maxNameLength) : e)
                  .toList();
              
              final newItems = rawItems.map((text) => TodoItemModel(
                id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                text: text,
                createdBy: user.uidOrEmpty,
                creatorName: userName,
                createdAt: DateTime.now(),
              )).toList();

              final updatedItems = [...group.items, ...newItems];

              final ok = await runSafeSave(
                ctx,
                () => _hubService.updateTodoGroupItems(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  items: updatedItems,
                ),
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showRenameTodoGroupDialog(TodoGroupModel group) {
    final titleController = TextEditingController(text: group.title);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Group'),
        content: TextField(
          controller: titleController,
          decoration: const InputDecoration(labelText: 'Group Name'),
          autofocus: true,
          inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Save',
            onPressed: () async {
              if (titleController.text.trim().isEmpty) {
                _showValidation(ctx, 'Please enter a group name.');
                return;
              }
              final ok = await runSafeSave(
                ctx,
                () => _hubService.updateTodoGroupTitle(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  title: titleController.text.trim(),
                ),
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 📝 NOTES & ANNOUNCEMENTS
  // ==========================================
  Widget _buildNotesSection() {
    return StreamBuilder<List<NoteModel>>(
      stream: _notesStream,
      builder: (context, snapshot) {
        final notes = snapshot.data ?? [];
        return Column(
          children: [
            Expanded(
              child: notes.isEmpty
                  ? _buildEmptyState(Icons.note_alt_outlined, 'No notes yet')
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: notes.length,
                      itemBuilder: (context, index) {
                        final note = notes[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(note.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Text(
                                  note.content,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(DateFormat.yMMMd().format(note.createdAt),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey, fontSize: 11)),
                              ],
                            ),
                            trailing: Builder(
                              builder: (context) {
                                final user = context.watch<CurrentUserProvider>();
                                final canManage = PermissionService.canManageHubItem(
                                  createdBy: note.createdBy,
                                  createdAt: note.createdAt,
                                  currentUserUid: user.uidOrEmpty,
                                  currentUserRole: user.role,
                                );

                                if (!canManage) return const SizedBox.shrink();

                                return PopupMenuButton<String>(
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _showEditNoteDialog(note);
                                    } else if (val == 'delete') {
                                      _showDeleteConfirmation('Delete "${note.title}"?',
                                          () => _hubService.deleteNote(festivalId: widget.festival.id, noteId: note.id));
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                                  ],
                                );
                              },
                            ),
                            onTap: () => _showNoteDetailSheet(note),
                          ),
                        );
                      },
                    ),
            ),
            _buildAddButton('Add Note', () => _showAddNoteDialog()),
          ],
        );
      },
    );
  }

  void _showAddNoteDialog() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Note'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Title'),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
                maxLength: AppLimits.maxNoteLength,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Save',
            onPressed: () async {
              if (titleController.text.trim().isEmpty) {
                _showValidation(ctx, 'Please enter a title.');
                return;
              }
              final user = ctx.read<CurrentUserProvider>();
              final ok = await runSafeSave(
                ctx,
                () => _hubService.addNote(
                  festivalId: widget.festival.id,
                  note: NoteModel(
                    id: '',
                    title: titleController.text.trim(),
                    content: contentController.text.trim(),
                    createdBy: user.uidOrEmpty,
                    creatorName: user.username,
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                  ),
                ),
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showEditNoteDialog(NoteModel note) {
    final titleController = TextEditingController(text: note.title);
    final contentController = TextEditingController(text: note.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Note'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Title'),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
                maxLength: AppLimits.maxNoteLength,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Save',
            onPressed: () async {
              if (titleController.text.trim().isEmpty) {
                _showValidation(ctx, 'Please enter a title.');
                return;
              }
              final ok = await runSafeSave(
                ctx,
                () => _hubService.updateNote(
                  festivalId: widget.festival.id,
                  noteId: note.id,
                  data: {
                    'title': titleController.text.trim(),
                    'content': contentController.text.trim(),
                  },
                ),
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showNoteDetailSheet(NoteModel note) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.all(20.0),
            child: ListView(
              controller: scrollController,
              children: [
                Text(note.title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('${DateFormat.yMMMd().format(note.createdAt)}  •  by ${note.creatorName}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey)),
                const SizedBox(height: 16),
                Text(note.content, style: Theme.of(context).textTheme.bodyLarge),
              ],
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // 📞 VENDOR DIRECTORY (GLOBAL)
  // ==========================================
  Widget _buildVendorsSection() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search vendors by name or phone...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: (val) {
              setState(() {
                _vendorSearchQuery = val;
              });
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<List<VendorModel>>(
            stream: _vendorsStream,
            builder: (context, snapshot) {
              var allVendors = snapshot.data ?? [];
              
              if (_vendorSearchQuery.trim().isNotEmpty) {
                final query = _vendorSearchQuery.toLowerCase();
                allVendors = allVendors.where((v) {
                  return v.name.toLowerCase().contains(query) || v.phone.toLowerCase().contains(query) || v.notes.toLowerCase().contains(query);
                }).toList();
              }

              if (allVendors.isEmpty) {
                return _buildEmptyState(Icons.phone, 'No vendors found');
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                itemCount: allVendors.length,
                itemBuilder: (context, index) {
                  final vendor = allVendors[index];
                  final user = context.watch<CurrentUserProvider>();
                  return VendorTile(
                    vendor: vendor,
                    canDelete: PermissionService.canManageHubItem(
                      createdBy: vendor.createdBy,
                      createdAt: vendor.createdAt,
                      currentUserUid: user.uidOrEmpty,
                      currentUserRole: user.role,
                    ),
                    onDelete: () => _showDeleteConfirmation(
                        'Delete "${vendor.name}"?', () => _hubService.deleteVendor(vendor.id)),
                  );
                },
              );
            },
          ),
        ),
        _buildAddButton('Add Vendor', () => showAddVendorDialog(context)),
      ],
    );
  }

  // ==========================================
  // 📸 MEMORIES GALLERY (Max 3)
  // ==========================================
  Widget _buildMemoriesSection() {
    return StreamBuilder<List<MemoryModel>>(
      stream: _memoriesStream,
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
                      if (!user.canWrite || memories.length >= AppLimits.maxMemories) {
                        return const SizedBox.shrink();
                      }
                      return _isUploadingMemory 
                          ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
                          : TextButton.icon(
                              onPressed: () => _pickAndUploadMemory(),
                              icon: const Icon(Icons.add_a_photo, size: 18),
                              label: const Text('Add Photo'),
                            );
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: memories.isEmpty
                  ? _buildEmptyState(Icons.photo_library_outlined, 'No memories yet')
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
                                    Image.network(
                                      StorageService.getOptimizedImageUrl(memory.imageUrl, maxWidth: 1024),
                                      fit: BoxFit.cover,
                                      height: 300,
                                      width: double.infinity,
                                      loadingBuilder: (context, child, loadingProgress) {
                                        if (loadingProgress == null) return child;
                                        return const SizedBox(
                                          height: 300,
                                          child: Center(child: CircularProgressIndicator())
                                        );
                                      },
                                      errorBuilder: (_, __, ___) => Container(
                                        height: 300,
                                        color: Colors.grey[300],
                                        child: const Icon(Icons.broken_image, size: 40),
                                      ),
                                    ),
                                    // Delete button
                                    Positioned(
                                      top: 8,
                                      right: 8,
                                      child: Builder(
                                        builder: (context) {
                                          final user = context.watch<CurrentUserProvider>();
                                          final canDelete = PermissionService.canManageHubItem(
                                            createdBy: memory.createdBy,
                                            createdAt: memory.createdAt,
                                            currentUserUid: user.uidOrEmpty,
                                            currentUserRole: user.role,
                                          );

                                          if (!canDelete) return const SizedBox.shrink();
      
                                          return GestureDetector(
                                            onTap: () => _showDeleteConfirmation('Delete this memory photo permanently?',
                                                () => _hubService.deleteMemory(festivalId: widget.festival.id, memoryId: memory.id)),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.6),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.delete, color: Colors.white, size: 20),
                                            ),
                                          );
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

  Future<void> _pickAndUploadMemory() async {
    if (_isUploadingMemory) return;

    final canAdd = await _hubService.canAddMemory(widget.festival.id);
    if (!canAdd) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maximum memory photos allowed per festival reached')),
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
      _isUploadingMemory = true;
    });
    final user = context.read<CurrentUserProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Uploading memory photo...')),
    );

    try {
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
          await _hubService.addMemory(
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
          _isUploadingMemory = false;
        });
      }
    }
  }

  // ==========================================
  // SHARED HELPERS
  // ==========================================
  Widget _buildEmptyState(IconData icon, String title) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton(String label, VoidCallback onPressed) {
    return Builder(
      builder: (context) {
        // Hidden until the role has loaded, and for Viewers (CONVENTIONS §7).
        if (!context.watch<CurrentUserProvider>().canWrite) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.all(12.0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.add),
              label: Text(label),
            ),
          ),
        );
      },
    );
  }

  /// Asks for confirmation, then runs [action] through the safe-save helper.
  void _showDeleteConfirmation(String message, Future<void> Function() action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Delete',
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final ok = await runSafeSave(ctx, action);
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void _showValidation(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
