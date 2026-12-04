// lib/features/hub/screens/hub/todo_section.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/hub/screens/hub/hub_section_helpers.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:flutter/services.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';

/// To-do checklists: groups of items, tap to tick (T07, D30).
class TodoSection extends StatefulWidget {
  const TodoSection({
    super.key,
    required this.festival,
    required this.isLocked,
    required this.stream,
  });

  final FestivalModel festival;

  /// The festival is locked (T10): its write controls are hidden.
  final bool isLocked;
  final Stream<List<TodoGroupModel>> stream;

  @override
  State<TodoSection> createState() => _TodoSectionState();
}

class _TodoSectionState extends State<TodoSection> with HubSectionHelpers<TodoSection> {
  final HubService _hubService = HubService();

  bool get _locked => widget.isLocked;

  @override
  bool get isHubLocked => _locked;

  // ==========================================
  // ☑️ TO-DO / TO-BUY GROUPED CHECKLIST
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TodoGroupModel>>(
      stream: widget.stream,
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
                  ? buildEmptyState(Icons.checklist, 'No checklists yet')
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: groups.length,
                      itemBuilder: (context, index) => _buildTodoGroupCard(groups[index]),
                    ),
            ),

            // Add group FAB
            buildAddButton('Add Group', () => _showAddTodoGroupDialog()),
          ],
        );
      },
    );
  }

  Widget _buildTodoGroupCard(TodoGroupModel group) {
    return Builder(
      builder: (context) {
        final user = context.watch<CurrentUserProvider>();
        final canManage = !_locked && PermissionService.canManageHubItem(
          createdBy: group.createdBy,
          createdAt: group.createdAt,
          currentUserUid: user.uidOrEmpty,
          currentUserRole: user.role,
        );
        // Ticking writes too, so it needs internet (T05).
        final canCheck = !_locked && user.canWrite && !isOfflineOf(context);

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
                ? OnlineOnly(child: PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'add_item') {
                        _showAddTodoItemDialog(group);
                      } else if (val == 'rename') {
                        _showRenameTodoGroupDialog(group);
                      } else if (val == 'delete') {
                        showDeleteConfirmation('Delete "${group.title}" group permanently?',
                            () => _hubService.deleteTodoGroup(festivalId: widget.festival.id, groupId: group.id));
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'add_item', child: Text('Add Items')),
                      const PopupMenuItem(value: 'rename', child: Text('Rename Group')),
                      const PopupMenuItem(value: 'delete', child: Text('Delete Group', style: TextStyle(color: Colors.red))),
                    ],
                  ))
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
                    ? Row(
                        children: [
                          Icon(Icons.check, size: 12, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text('by ${item.completedByName}',
                                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 11)),
                          ),
                        ],
                      )
                    : null,
                dense: true,
              );
            }).toList(),
          ),
        );
      },
    );
  }

  // To-do changes touch only the items they change (T07, D30): tap to tick,
  // no undo, no confirmation. Usernames come from the provider (no reads).

  void _toggleTodoItem(TodoGroupModel group, TodoItemModel item) {
    // Read now: the section may be switched away before the save runs (T11).
    final username = context.read<CurrentUserProvider>().username;
    runSafeSave(
      context,
      () => _hubService.setTodoItemDone(
        festivalId: widget.festival.id,
        groupId: group.id,
        itemId: item.id,
        isDone: !item.isDone,
        username: username,
      ),
    );
  }

  void _toggleEntireGroup(TodoGroupModel group, bool canCheck) {
    if (!canCheck) return;
    // Read now: the section may be switched away before the save runs (T11).
    final username = context.read<CurrentUserProvider>().username;
    runSafeSave(
      context,
      () => _hubService.setAllTodoItemsDone(
        festivalId: widget.festival.id,
        groupId: group.id,
        isDone: !group.isAllDone,
        username: username,
      ),
    );
  }

  void _removeTodoItem(TodoGroupModel group, TodoItemModel item) {
    runSafeSave(
      context,
      () => _hubService.removeTodoItem(
        festivalId: widget.festival.id,
        groupId: group.id,
        itemId: item.id,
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
                showValidation(ctx, 'Please enter a group name.');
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

              var order = 0;
              final newItems = rawItems.map((text) => TodoItemModel(
                id: _hubService.newTodoItemId(),
                text: text,
                createdBy: user.uidOrEmpty,
                creatorName: userName,
                createdAt: DateTime.now(), // not stored: server time is written
                order: order++,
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
                showValidation(ctx, 'Please enter at least one task.');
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
              
              final ok = await runSafeSave(
                ctx,
                () => _hubService.addTodoItems(
                  festivalId: widget.festival.id,
                  groupId: group.id,
                  texts: rawItems,
                  createdBy: user.uidOrEmpty,
                  creatorName: userName,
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
                showValidation(ctx, 'Please enter a group name.');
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
}
