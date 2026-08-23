import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
import 'package:image_picker/image_picker.dart';

class HubTab extends StatefulWidget {
  final FestivalModel festival;

  const HubTab({super.key, required this.festival});

  @override
  State<HubTab> createState() => _HubTabState();
}

class _HubTabState extends State<HubTab> {
  final HubService _hubService = HubService();
  final AuthService _authService = AuthService();
  int _selectedChipIndex = 0; // Default: To-Do

  static const List<String> _chipLabels = ['To-Do', 'Notes', 'Vendors', 'Memories'];
  static const List<IconData> _chipIcons = [
    Icons.checklist,
    Icons.note_alt_outlined,
    Icons.phone,
    Icons.photo_library_outlined,
  ];

  @override
  Widget build(BuildContext context) {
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
      stream: _hubService.getTodoGroupsStream(widget.festival.id),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        initiallyExpanded: !group.isAllDone,
        leading: Checkbox(
          value: group.isAllDone && group.items.isNotEmpty,
          tristate: true,
          onChanged: (val) => _toggleEntireGroup(group),
        ),
        title: Text(
          group.title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            decoration: group.isAllDone && group.items.isNotEmpty ? TextDecoration.lineThrough : null,
            color: group.isAllDone && group.items.isNotEmpty ? Colors.grey : null,
          ),
        ),
        subtitle: Text('${group.completedCount} / ${group.items.length} done'),
        trailing: StreamBuilder<String>(
          stream: _authService.getUserRoleStream(),
          builder: (context, snapshot) {
            final role = snapshot.data ?? 'Viewer';
            final user = _authService.getCurrentUser();
            final canManage = role == 'Admin' || (user?.uid == group.createdBy && DateTime.now().difference(group.createdAt).inHours <= 1);

            return PopupMenuButton<String>(
              onSelected: (val) {
                if (val == 'add_item') {
                  _showAddTodoItemDialog(group);
                } else if (val == 'delete' && canManage) {
                  _showDeleteConfirmation('Delete "${group.title}" group permanently?', () {
                    _hubService.deleteTodoGroup(festivalId: widget.festival.id, groupId: group.id);
                  });
                } else if (val == 'delete' && !canManage) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only Admin or Creator within 1 hour can delete')));
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'add_item', child: Text('Add Items')),
                if (canManage)
                  const PopupMenuItem(value: 'delete', child: Text('Delete Group', style: TextStyle(color: Colors.red))),
              ],
            );
          }
        ),
        children: group.items.map((item) {
          return ListTile(
            leading: Checkbox(
              value: item.isDone,
              onChanged: (val) => _toggleTodoItem(group, item),
            ),
            title: Text(
              item.text,
              style: TextStyle(
                decoration: item.isDone ? TextDecoration.lineThrough : null,
                color: item.isDone ? Colors.grey : null,
              ),
            ),
            trailing: StreamBuilder<String>(
              stream: _authService.getUserRoleStream(),
              builder: (context, snapshot) {
                final role = snapshot.data ?? 'Viewer';
                final user = _authService.getCurrentUser();
                final canManage = role == 'Admin' || (user?.uid == item.createdBy && DateTime.now().difference(item.createdAt).inHours <= 1);
                
                if (!canManage) return const SizedBox.shrink();

                return PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (val) {
                    if (val == 'edit') {
                      _showEditTodoItemDialog(group, item);
                    } else if (val == 'delete') {
                      _showDeleteConfirmation('Delete item permanently?', () {
                        _removeTodoItem(group, item);
                      });
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                  ],
                );
              }
            ),
            dense: true,
          );
        }).toList(),
      ),
    );
  }

  void _toggleTodoItem(TodoGroupModel group, TodoItemModel item) {
    final updatedItems = group.items.map((i) {
      if (i.id == item.id) {
        return TodoItemModel(id: i.id, text: i.text, isDone: !i.isDone, createdBy: i.createdBy, createdAt: i.createdAt);
      }
      return i;
    }).toList();
    _hubService.updateTodoGroupItems(
      festivalId: widget.festival.id,
      groupId: group.id,
      items: updatedItems,
    );
  }

  void _toggleEntireGroup(TodoGroupModel group) {
    final allDone = group.isAllDone;
    final updatedItems = group.items.map((i) {
      return TodoItemModel(id: i.id, text: i.text, isDone: !allDone, createdBy: i.createdBy, createdAt: i.createdAt);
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
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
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
            onPressed: () {
              if (titleController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                
                final rawItems = itemsController.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                final newItems = rawItems.map((text) => TodoItemModel(
                  id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                  text: text,
                  createdBy: user?.uid ?? '',
                  createdAt: DateTime.now(),
                )).toList();
                
                _hubService.addTodoGroup(
                  festivalId: widget.festival.id,
                  group: TodoGroupModel(
                    id: '',
                    title: titleController.text.trim(),
                    items: newItems,
                    createdBy: user?.uid ?? '',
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
            onPressed: () {
              if (itemsController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                final rawItems = itemsController.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                
                final newItems = rawItems.map((text) => TodoItemModel(
                  id: DateTime.now().millisecondsSinceEpoch.toString() + '_' + text.hashCode.toString(),
                  text: text,
                  createdBy: user?.uid ?? '',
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

  void _showEditTodoItemDialog(TodoGroupModel group, TodoItemModel item) {
    final textController = TextEditingController(text: item.text);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Task'),
        content: TextField(
          controller: textController,
          decoration: const InputDecoration(labelText: 'Task'),
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (textController.text.trim().isNotEmpty) {
                final updatedItems = group.items.map((i) {
                  if (i.id == item.id) {
                    return TodoItemModel(id: i.id, text: textController.text.trim(), isDone: i.isDone, createdBy: i.createdBy, createdAt: i.createdAt);
                  }
                  return i;
                }).toList();
                _hubService.updateTodoGroupItems(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  items: updatedItems,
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
      stream: _hubService.getNotesStream(widget.festival.id),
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
                            subtitle: Text(
                              note.content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: PopupMenuButton<String>(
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
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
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
                final user = _authService.getCurrentUser();
                _hubService.addNote(
                  festivalId: widget.festival.id,
                  note: NoteModel(
                    id: '',
                    title: titleController.text.trim(),
                    content: contentController.text.trim(),
                    createdBy: user?.uid ?? '',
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
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 4,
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
                Text(DateFormat.yMMMd().format(note.updatedAt),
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
    return StreamBuilder<List<VendorModel>>(
      stream: _hubService.getGlobalVendorsStream(),
      builder: (context, snapshot) {
        final allVendors = snapshot.data ?? [];
        
        final currentFestivalId = widget.festival.id;
        
        // Tier 1: Primary (Only mapped to this festival)
        final primaryVendors = allVendors.where((v) => v.festivalIds.length == 1 && v.festivalIds.contains(currentFestivalId)).toList();
        
        // Tier 2: Shared (Mapped to this festival AND others)
        final sharedVendors = allVendors.where((v) => v.festivalIds.length > 1 && v.festivalIds.contains(currentFestivalId)).toList();
        
        // Tier 3: Global (Not mapped to this festival)
        final globalVendors = allVendors.where((v) => !v.festivalIds.contains(currentFestivalId)).toList();

        return Column(
          children: [
            Expanded(
              child: allVendors.isEmpty
                  ? _buildEmptyState(Icons.phone, 'No vendors yet')
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        if (primaryVendors.isNotEmpty) ...[
                          _buildVendorGroupHeader('📌 MAPPED TO ${widget.festival.name.toUpperCase()}'),
                          ...primaryVendors.map((v) => _buildVendorCard(v, isMapped: true)),
                          const SizedBox(height: 16),
                        ],
                        if (sharedVendors.isNotEmpty) ...[
                          _buildVendorGroupHeader('🌐 SHARED VENDORS'),
                          ...sharedVendors.map((v) => _buildVendorCard(v, isMapped: true)),
                          const SizedBox(height: 16),
                        ],
                        if (globalVendors.isNotEmpty) ...[
                          _buildVendorGroupHeader('───────── GLOBAL BUILDING DIRECTORY ─────────', isCentered: true),
                          ...globalVendors.map((v) => _buildVendorCard(v, isMapped: false)),
                        ]
                      ],
                    ),
            ),
            _buildAddButton('Add Vendor', () => _showAddVendorDialog()),
          ],
        );
      },
    );
  }

  Widget _buildVendorGroupHeader(String title, {bool isCentered = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 4.0),
      child: Text(
        title,
        textAlign: isCentered ? TextAlign.center : TextAlign.left,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildVendorCard(VendorModel vendor, {required bool isMapped}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isMapped ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Icon(Icons.person,
            color: isMapped ? Theme.of(context).colorScheme.onPrimaryContainer : Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (vendor.notes.isNotEmpty)
              Text(vendor.notes, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        trailing: isMapped
            ? Row(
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
              )
            : TextButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: Text('Link to ${widget.festival.name}'),
                onPressed: () {
                  _hubService.linkVendorToFestival(vendor.id, widget.festival.id);
                },
              ),
        isThreeLine: vendor.notes.isNotEmpty,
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

        return PopupMenuButton<String>(
          onSelected: (val) {
            if (val == 'info') {
              _showVendorAuditLog(vendor);
            } else if (val == 'unlink') {
               _hubService.unlinkVendorFromFestival(vendor.id, widget.festival.id);
            } else if (val == 'delete' && canDelete) {
              _showDeleteConfirmation('Delete "${vendor.name}" globally from all festivals?', () {
                _hubService.deleteVendor(vendor.id);
              });
            } else if (val == 'delete' && !canDelete) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only Admin or Creator within 1 hour can delete')));
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'info', child: Text('View Log / Info')),
            const PopupMenuItem(value: 'unlink', child: Text('Unlink from Festival')),
            if (canDelete)
              const PopupMenuItem(value: 'delete', child: Text('Delete Globally', style: TextStyle(color: Colors.red))),
          ],
        );
      }
    );
  }

  void _showVendorAuditLog(VendorModel vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vendor Info'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Name: ${vendor.name}'),
            Text('Phone: ${vendor.phone}'),
            const SizedBox(height: 12),
            const Text('Audit Log', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Added By: ${vendor.createdBy}'), // We'd ideally resolve this to a name, but uid is fine for now
            Text('Added On: ${DateFormat.yMMMd().add_jm().format(vendor.createdAt)}'),
            if (vendor.originFestivalName != null)
              Text('Originally Created In: ${vendor.originFestivalName} ${vendor.originYear}'),
            const SizedBox(height: 12),
            Text('Linked Festivals: ${vendor.festivalIds.length}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showAddVendorDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final notesController = TextEditingController();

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
                decoration: const InputDecoration(labelText: 'Vendor Name'),
                autofocus: true,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone Number'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty && phoneController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                _hubService.addGlobalVendor(
                  VendorModel(
                    id: '',
                    name: nameController.text.trim(),
                    phone: phoneController.text.trim(),
                    notes: notesController.text.trim(),
                    festivalIds: [widget.festival.id], // Map immediately to current festival
                    originFestivalName: widget.festival.name,
                    originYear: widget.festival.year,
                    createdBy: user?.uid ?? '',
                    createdAt: DateTime.now(),
                  ),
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
      stream: _hubService.getMemoriesStream(widget.festival.id),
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
                  if (memories.length < HubService.maxMemories)
                    TextButton.icon(
                      onPressed: () => _pickAndUploadMemory(),
                      icon: const Icon(Icons.add_a_photo, size: 18),
                      label: const Text('Add Photo'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: memories.isEmpty
                  ? _buildEmptyState(Icons.photo_library_outlined, 'No memories yet')
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: memories.length,
                      itemBuilder: (context, index) {
                        final memory = memories[index];
                        return GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FullscreenImageScreen(imageUrl: memory.imageUrl),
                              ),
                            );
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  StorageService.getOptimizedImageUrl(memory.imageUrl, maxWidth: 400),
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return const Center(child: CircularProgressIndicator());
                                  },
                                  errorBuilder: (_, __, ___) => Container(
                                    color: Colors.grey[300],
                                    child: const Icon(Icons.broken_image, size: 40),
                                  ),
                                ),
                              ),
                              // Caption overlay
                              if (memory.caption.isNotEmpty)
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    child: Text(memory.caption,
                                      style: const TextStyle(color: Colors.white, fontSize: 12),
                                      maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              // Delete button
                              Positioned(
                                top: 4,
                                right: 4,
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
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.5),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.close, color: Colors.white, size: 16),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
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
    final canAdd = await _hubService.canAddMemory(widget.festival.id);
    if (!canAdd) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maximum 3 memory photos allowed per festival')),
        );
      }
      return;
    }

    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 70);
    if (pickedFile == null) return;

    // Show caption dialog
    if (!mounted) return;
    final captionController = TextEditingController();
    final caption = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Caption (optional)'),
        content: TextField(
          controller: captionController,
          decoration: const InputDecoration(hintText: 'Holi 2026 Group Photo'),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Skip')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, captionController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (caption == null) return;

    // Upload to Cloudinary
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Uploading memory photo...')),
    );

    try {
      final imageUrl = await StorageService().uploadReceiptImage(
        pickedFile,
        'memory_${widget.festival.id}_${DateTime.now().millisecondsSinceEpoch}',
      );

      final user = _authService.getCurrentUser();
      await _hubService.addMemory(
        festivalId: widget.festival.id,
        memory: MemoryModel(
          id: '',
          imageUrl: imageUrl,
          caption: caption,
          createdBy: user?.uid ?? '',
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
