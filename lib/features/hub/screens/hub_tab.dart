import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_contacts/models/permissions/permission_type.dart';
import 'package:image_picker/image_picker.dart';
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
  final AuthService _authService = AuthService();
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
    return StreamBuilder<String>(
      stream: _authService.getUserRoleStream(),
      builder: (context, snapshot) {
        final role = snapshot.data ?? 'Viewer';
        final user = _authService.getCurrentUser();
        final isCreator = user?.uid == group.createdBy;
        final isWithin1Hour = DateTime.now().difference(group.createdAt).inHours < 1;
        final canManage = role == 'Admin' || (isCreator && isWithin1Hour);
        final canCheck = role != 'Viewer';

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
                        _showDeleteConfirmation('Delete "${group.title}" group permanently?', () {
                          _hubService.deleteTodoGroup(festivalId: widget.festival.id, groupId: group.id);
                        });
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

  void _toggleTodoItem(TodoGroupModel group, TodoItemModel item) async {
    final currentUserName = await _authService.getCurrentUserName();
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

    _hubService.updateTodoGroupItems(
      festivalId: widget.festival.id,
      groupId: group.id,
      items: updatedItems,
    );
  }

  void _toggleEntireGroup(TodoGroupModel group, bool canCheck) async {
    if (!canCheck) return;
    final currentUserName = await _authService.getCurrentUserName();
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

    _hubService.updateTodoGroupItems(
      festivalId: widget.festival.id,
      groupId: group.id,
      items: updatedItems,
    );
  }

  void _removeTodoItem(TodoGroupModel group, TodoItemModel item) {
    final updatedItems = group.items.where((i) => i.id != item.id).toList();
    _hubService.updateTodoGroupItems(
      festivalId: widget.festival.id,
      groupId: group.id,
      items: updatedItems,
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
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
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
          TextButton(
            onPressed: () async {
              if (titleController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                final userName = await _authService.getCurrentUserName();
                
                final rawItems = itemsController.text
                    .split('\n')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .map((e) => e.length > 30 ? e.substring(0, 30) : e)
                    .toList();

                final newItems = rawItems.map((text) => TodoItemModel(
                  id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                  text: text,
                  createdBy: user?.uid ?? '',
                  creatorName: userName,
                  createdAt: DateTime.now(),
                )).toList();
                
                _hubService.addTodoGroup(
                  festivalId: widget.festival.id,
                  group: TodoGroupModel(
                    id: '',
                    title: titleController.text.trim(),
                    items: newItems,
                    createdBy: user?.uid ?? '',
                    creatorName: userName,
                    createdAt: DateTime.now(),
                  ),
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Create'),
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
          TextButton(
            onPressed: () async {
              if (itemsController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                final userName = await _authService.getCurrentUserName();
                final rawItems = itemsController.text
                    .split('\n')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .map((e) => e.length > 30 ? e.substring(0, 30) : e)
                    .toList();
                
                final newItems = rawItems.map((text) => TodoItemModel(
                  id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                  text: text,
                  createdBy: user?.uid ?? '',
                  creatorName: userName,
                  createdAt: DateTime.now(),
                )).toList();

                final updatedItems = [...group.items, ...newItems];
                
                _hubService.updateTodoGroupItems(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  items: updatedItems,
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add'),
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
          inputFormatters: [LengthLimitingTextInputFormatter(30)],
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (titleController.text.trim().isNotEmpty) {
                _hubService.updateTodoGroupTitle(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  title: titleController.text.trim(),
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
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
                            trailing: StreamBuilder<String>(
                              stream: _authService.getUserRoleStream(),
                              builder: (context, snapshot) {
                                final role = snapshot.data ?? 'Viewer';
                                final user = _authService.getCurrentUser();
                                final canManage = role == 'Admin' || (user?.uid == note.createdBy && DateTime.now().difference(note.createdAt).inHours <= 1);
                                
                                if (!canManage) return const SizedBox.shrink();

                                return PopupMenuButton<String>(
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _showEditNoteDialog(note);
                                    } else if (val == 'delete') {
                                      _showDeleteConfirmation('Delete "${note.title}"?', () {
                                        _hubService.deleteNote(festivalId: widget.festival.id, noteId: note.id);
                                      });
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
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              if (titleController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                final userName = await _authService.getCurrentUserName();
                _hubService.addNote(
                  festivalId: widget.festival.id,
                  note: NoteModel(
                    id: '',
                    title: titleController.text.trim(),
                    content: contentController.text.trim(),
                    createdBy: user?.uid ?? '',
                    creatorName: userName,
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                  ),
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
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
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (titleController.text.trim().isNotEmpty) {
                _hubService.updateNote(
                  festivalId: widget.festival.id,
                  noteId: note.id,
                  data: {
                    'title': titleController.text.trim(),
                    'content': contentController.text.trim(),
                  },
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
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
                  return _buildGlobalVendorCard(allVendors[index]);
                },
              );
            },
          ),
        ),
        _buildAddButton('Add Vendor', () => _showAddVendorDialog()),
      ],
    );
  }

  Widget _buildGlobalVendorCard(VendorModel vendor) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(Icons.person, color: Theme.of(context).colorScheme.onPrimaryContainer),
        ),
        title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('📞 ${vendor.phone}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.phone, color: Colors.green),
              tooltip: 'Call',
              onPressed: () => _launchUrl('tel:${vendor.phone}'),
            ),
            IconButton(
              icon: const Icon(Icons.chat, color: Colors.teal),
              tooltip: 'WhatsApp',
              onPressed: () => _launchUrl('https://wa.me/91${vendor.phone}'),
            ),
            _buildVendorPopupMenu(vendor),
          ],
        ),
        onTap: () => _showVendorDetailDialog(vendor),
      ),
    );
  }

  void _showVendorDetailDialog(VendorModel vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(vendor.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Phone: ${vendor.phone}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (vendor.notes.isNotEmpty) ...[
              const Text('Notes:', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(vendor.notes),
              const SizedBox(height: 8),
            ],
            Text('Added by: ${vendor.creatorName}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _buildVendorPopupMenu(VendorModel vendor) {
    return StreamBuilder<String>(
      stream: _authService.getUserRoleStream(),
      builder: (context, snapshot) {
        final role = snapshot.data ?? 'Viewer';
        final user = _authService.getCurrentUser();
        final canDelete = role == 'Admin' || (user?.uid == vendor.createdBy && DateTime.now().difference(vendor.createdAt).inHours <= 1);

        if (!canDelete) return const SizedBox.shrink();

        return PopupMenuButton<String>(
          onSelected: (val) {
             if (val == 'delete' && canDelete) {
              _showDeleteConfirmation('Delete "${vendor.name}"?', () {
                _hubService.deleteVendor(vendor.id);
              });
            } else if (val == 'delete' && !canDelete) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only Admin or Creator within 1 hour can delete')));
            }
          },
          itemBuilder: (context) => [
            if (canDelete)
              const PopupMenuItem(value: 'delete', child: Text('Delete Vendor', style: TextStyle(color: Colors.red))),
          ],
        );
      }
    );
  }

  void _showAddVendorDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Vendor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Vendor Name',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.contact_phone),
                    tooltip: 'Import from Contacts',
                    onPressed: () async {
                      if (kIsWeb) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact picker not available on Web')));
                        return;
                      }

                      final hasPerm = await FlutterContacts.permissions.has(PermissionType.read);
                      if (!hasPerm) {
                        final status = await FlutterContacts.permissions.request(PermissionType.read);
                        if (status.name != 'granted' && status.name != 'limited') {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contacts permission denied')));
                          }
                          return;
                        }
                      }
                      
                      try {
                        final contact = await FlutterContacts.native.showPicker(properties: {ContactProperty.phone});
                        if (contact != null && context.mounted) {
                          setState(() {
                            nameController.text = (contact.displayName ?? '').length > 30 ? (contact.displayName ?? '').substring(0, 30) : (contact.displayName ?? '');
                            if (contact.phones.isNotEmpty) {
                              String p = contact.phones.first.number.replaceAll(RegExp(r'[^0-9]'), '');
                              if (p.length > 10) p = p.substring(p.length - 10);
                              phoneController.text = p;
                            }
                          });
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to pick contact: $e')));
                        }
                      }
                    },
                  )
                ),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone Number (10 digits)'),
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final phone = phoneController.text.trim();
              if (name.isEmpty || phone.isEmpty) return;

              Future<void> saveVendor() async {
                final user = _authService.getCurrentUser();
                final userName = await _authService.getCurrentUserName();
                _hubService.addGlobalVendor(
                  VendorModel(
                    id: '',
                    name: name,
                    phone: phone,
                    notes: '',
                    createdBy: user?.uid ?? '',
                    creatorName: userName,
                    createdAt: DateTime.now(),
                  ),
                );
                if (mounted) Navigator.pop(ctx);
              }

              if (phone.length < 10) {
                showDialog(
                  context: context,
                  builder: (confirmCtx) => AlertDialog(
                    title: const Text('Short Phone Number'),
                    content: const Text('This phone number is less than 10 digits. Are you sure you want to save it?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(confirmCtx), child: const Text('Cancel')),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(confirmCtx);
                          saveVendor();
                        },
                        child: const Text('Yes, Save'),
                      ),
                    ],
                  )
                );
              } else {
                saveVendor();
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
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
                  Text('${memories.length} / ${HubService.maxMemories} Photos',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  StreamBuilder<String>(
                    stream: _authService.getUserRoleStream(),
                    builder: (context, snapshot) {
                      final role = snapshot.data ?? 'Viewer';
                      if (role == 'Viewer' || memories.length >= HubService.maxMemories) {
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
                                      child: StreamBuilder<String>(
                                        stream: _authService.getUserRoleStream(),
                                        builder: (context, snapshot) {
                                          final role = snapshot.data ?? 'Viewer';
                                          final user = _authService.getCurrentUser();
                                          final canDelete = role == 'Admin' || (user?.uid == memory.createdBy && DateTime.now().difference(memory.createdAt).inHours <= 1);
                                          
                                          if (!canDelete) return const SizedBox.shrink();
      
                                          return GestureDetector(
                                            onTap: () => _showDeleteConfirmation('Delete this memory photo permanently?', () {
                                              _hubService.deleteMemory(festivalId: widget.festival.id, memoryId: memory.id);
                                            }),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withOpacity(0.6),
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

    final pickedFile = await StorageService().pickMemoryImage();
    if (pickedFile == null) return;

    // Show caption dialog
    if (!mounted) return;
    final captionController = TextEditingController();
    final captionResult = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Caption (optional)'),
        content: TextField(
          controller: captionController,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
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

    setState(() {
      _isUploadingMemory = true;
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Uploading memory photo...')),
    );

    try {
      final imageUrl = await StorageService().uploadMemoryImage(
        pickedFile,
        'memory_${widget.festival.id}_${DateTime.now().millisecondsSinceEpoch}',
      );

      final user = _authService.getCurrentUser();
      final userName = await _authService.getCurrentUserName();
      await _hubService.addMemory(
        festivalId: widget.festival.id,
        memory: MemoryModel(
          id: '',
          imageUrl: imageUrl,
          caption: caption,
          createdBy: user?.uid ?? '',
          creatorName: userName,
          createdAt: DateTime.now(),
        ),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Memory photo saved!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to upload: $e')),
        );
      }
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
    return StreamBuilder<String>(
      stream: _authService.getUserRoleStream(),
      builder: (context, snapshot) {
        final role = snapshot.data ?? 'Viewer';
        if (role == 'Viewer') return const SizedBox.shrink();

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

  void _showDeleteConfirmation(String message, VoidCallback onConfirm) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () {
              onConfirm();
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
