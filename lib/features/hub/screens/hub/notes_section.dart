// lib/features/hub/screens/hub/notes_section.dart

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
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/features/hub/models/note_model.dart';

/// Festival notes: list, add, edit, delete, and a detail sheet.
class NotesSection extends StatefulWidget {
  const NotesSection({
    super.key,
    required this.festival,
    required this.isLocked,
    required this.stream,
  });

  final FestivalModel festival;

  /// The festival is locked (T10): its write controls are hidden.
  final bool isLocked;
  final Stream<List<NoteModel>> stream;

  @override
  State<NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends State<NotesSection> with HubSectionHelpers<NotesSection> {
  final HubService _hubService = HubService();

  bool get _locked => widget.isLocked;

  @override
  bool get isHubLocked => _locked;

  // ==========================================
  // 📝 NOTES & ANNOUNCEMENTS
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<NoteModel>>(
      stream: widget.stream,
      builder: (context, snapshot) {
        final notes = snapshot.data ?? [];
        return Column(
          children: [
            Expanded(
              child: notes.isEmpty
                  ? buildEmptyState(Icons.note_alt_outlined, 'No notes yet')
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
                                final canManage = !_locked && PermissionService.canManageHubItem(
                                  createdBy: note.createdBy,
                                  createdAt: note.createdAt,
                                  currentUserUid: user.uidOrEmpty,
                                  currentUserRole: user.role,
                                );

                                if (!canManage) return const SizedBox.shrink();

                                return OnlineOnly(child: PopupMenuButton<String>(
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _showEditNoteDialog(note);
                                    } else if (val == 'delete') {
                                      showDeleteConfirmation('Delete "${note.title}"?',
                                          () => _hubService.deleteNote(festivalId: widget.festival.id, noteId: note.id));
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                                  ],
                                ));
                              },
                            ),
                            onTap: () => _showNoteDetailSheet(note),
                          ),
                        );
                      },
                    ),
            ),
            buildAddButton('Add Note', () => _showAddNoteDialog()),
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
                showValidation(ctx, 'Please enter a title.');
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
                showValidation(ctx, 'Please enter a title.');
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
}
