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
        final groups = snapshot.data ?? [];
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
                  ? _buildEmptyState(Icons.checklist, 'No checklists yet', 'Tap + to create a To-Do or To-Buy group')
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
        trailing: PopupMenuButton<String>(
          onSelected: (val) {
            if (val == 'add_item') {
              _showAddTodoItemDialog(group);
            } else if (val == 'delete') {
              _showDeleteConfirmation('Delete "${group.title}" group?', () {
                _hubService.deleteTodoGroup(festivalId: widget.festival.id, groupId: group.id);
              });
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'add_item', child: Text('Add Item')),
            const PopupMenuItem(value: 'delete', child: Text('Delete Group', style: TextStyle(color: Colors.red))),
          ],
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
            trailing: IconButton(
              icon: const Icon(Icons.close, size: 18, color: Colors.red),
              onPressed: () => _removeTodoItem(group, item),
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
        return TodoItemModel(id: i.id, text: i.text, isDone: !i.isDone);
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
      return TodoItemModel(id: i.id, text: i.text, isDone: !allDone);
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
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Checklist Group'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Group Name'),
          autofocus: true,
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                _hubService.addTodoGroup(
                  festivalId: widget.festival.id,
                  group: TodoGroupModel(
                    id: '',
                    title: controller.text.trim(),
                    items: [],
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
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add to "${group.title}"'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Item'),
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                final updatedItems = [
                  ...group.items,
                  TodoItemModel(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    text: controller.text.trim(),
                  ),
                ];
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
                  ? _buildEmptyState(Icons.note_alt_outlined, 'No notes yet', 'Save important announcements and tips for future committees')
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
  // 📞 VENDOR DIRECTORY
  // ==========================================
  Widget _buildVendorsSection() {
    return StreamBuilder<List<VendorModel>>(
      stream: _hubService.getVendorsStream(widget.festival.id),
      builder: (context, snapshot) {
        final vendors = snapshot.data ?? [];
        return Column(
          children: [
            Expanded(
              child: vendors.isEmpty
                  ? _buildEmptyState(Icons.phone, 'No vendors yet', 'Save Pandal, Sound, Dhol, and Caterer contacts')
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: vendors.length,
                      itemBuilder: (context, index) {
                        final vendor = vendors[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                              child: Icon(_getVendorIcon(vendor.serviceType),
                                color: Theme.of(context).colorScheme.onPrimaryContainer),
                            ),
                            title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(vendor.serviceType, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
                                if (vendor.notes.isNotEmpty)
                                  Text(vendor.notes, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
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
                                PopupMenuButton<String>(
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _showEditVendorDialog(vendor);
                                    } else if (val == 'delete') {
                                      _showDeleteConfirmation('Delete "${vendor.name}"?', () {
                                        _hubService.deleteVendor(festivalId: widget.festival.id, vendorId: vendor.id);
                                      });
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                                  ],
                                ),
                              ],
                            ),
                            isThreeLine: vendor.notes.isNotEmpty,
                          ),
                        );
                      },
                    ),
            ),
            _buildAddButton('Add Vendor', () => _showAddVendorDialog()),
          ],
        );
      },
    );
  }

  IconData _getVendorIcon(String serviceType) {
    switch (serviceType) {
      case 'Pandal':
        return Icons.home_work;
      case 'Sound/Light':
        return Icons.speaker;
      case 'Dhol':
        return Icons.music_note;
      case 'Banjo':
        return Icons.music_note;
      case 'Caterer':
        return Icons.restaurant;
      case 'Electrician':
        return Icons.electrical_services;
      case 'Decoration':
        return Icons.palette;
      default:
        return Icons.person;
    }
  }

  static const List<String> _serviceTypes = [
    'Pandal', 'Sound/Light', 'Dhol', 'Banjo', 'Caterer',
    'Electrician', 'Decoration', 'General',
  ];

  void _showAddVendorDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final notesController = TextEditingController();
    String selectedType = 'General';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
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
                DropdownButtonFormField<String>(
                  value: selectedType,
                  decoration: const InputDecoration(labelText: 'Service Type'),
                  items: _serviceTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedType = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(labelText: 'Notes / Rate (optional)'),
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
                  _hubService.addVendor(
                    festivalId: widget.festival.id,
                    vendor: VendorModel(
                      id: '',
                      name: nameController.text.trim(),
                      phone: phoneController.text.trim(),
                      serviceType: selectedType,
                      notes: notesController.text.trim(),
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
      ),
    );
  }

  void _showEditVendorDialog(VendorModel vendor) {
    final nameController = TextEditingController(text: vendor.name);
    final phoneController = TextEditingController(text: vendor.phone);
    final notesController = TextEditingController(text: vendor.notes);
    String selectedType = vendor.serviceType;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Vendor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Vendor Name'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneController,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selectedType,
                  decoration: const InputDecoration(labelText: 'Service Type'),
                  items: _serviceTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedType = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(labelText: 'Notes / Rate (optional)'),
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
                  _hubService.updateVendor(
                    festivalId: widget.festival.id,
                    vendorId: vendor.id,
                    data: {
                      'name': nameController.text.trim(),
                      'phone': phoneController.text.trim(),
                      'serviceType': selectedType,
                      'notes': notesController.text.trim(),
                    },
                  );
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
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
                  ? _buildEmptyState(Icons.photo_library_outlined, 'No memories yet', 'Upload up to 3 group photos as festival memories')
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
                                    if (role == 'Viewer') return const SizedBox.shrink();
                                    return GestureDetector(
                                      onTap: () => _showDeleteConfirmation('Delete this memory photo?', () {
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
  Widget _buildEmptyState(IconData icon, String title, String subtitle) {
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
            const SizedBox(height: 8),
            Text(subtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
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
