import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';
import 'task_editor.dart';

class TaskCheck extends StatelessWidget {
  final TaskItem task;
  final VoidCallback onTap;
  const TaskCheck({super.key, required this.task, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = AppColors.priority(task.priority);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: task.isDone ? AppColors.success : (task.status == 'doing' ? c.withValues(alpha: 0.15) : Colors.transparent),
            border: Border.all(color: task.isDone ? AppColors.success : c, width: 2),
          ),
          child: task.isDone
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : task.status == 'doing'
                  ? Icon(Icons.more_horiz_rounded, size: 14, color: c)
                  : null,
        ),
      ),
    );
  }
}

class TaskTile extends StatelessWidget {
  final TaskItem task;
  final bool showProject;
  const TaskTile({super.key, required this.task, this.showProject = true});

  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    final p = showProject ? work.projectById(task.projectId) : null;
    final subsDone = task.subtasks.where((s) => s.done).length;
    final meta = <Widget>[
      if (task.due != null)
        _Meta(
          Icons.event_rounded,
          fmtDayTime(task.due!, withTime: task.hasTime),
          task.isOverdue ? AppColors.danger : (sameDay(task.due!, DateTime.now()) ? AppColors.primary : AppColors.muted),
        ),
      if (task.recurrence != 'none') const _Meta(Icons.repeat_rounded, '', AppColors.muted),
      if (task.reminderAt != null && !task.isDone) const _Meta(Icons.notifications_none_rounded, '', AppColors.muted),
      if (task.subtasks.isNotEmpty) _Meta(Icons.checklist_rounded, '$subsDone/${task.subtasks.length}', AppColors.muted),
      if (p != null)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(p.color), shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(p.name, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      for (final t in task.tags.take(3)) Text('#$t', style: const TextStyle(fontSize: 12, color: AppColors.violet)),
    ];
    return Dismissible(
      key: ValueKey(task.id),
      background: _swipeBg(Alignment.centerLeft, AppColors.success, task.isDone ? Icons.undo_rounded : Icons.check_rounded),
      secondaryBackground: _swipeBg(Alignment.centerRight, AppColors.danger, Icons.delete_outline_rounded),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await work.toggleDone(task);
          return false;
        }
        return confirmDialog(context, 'Delete task?', '"${task.title}" will be removed.');
      },
      onDismissed: (_) => work.deleteTask(task),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppCard(
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(task: task))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TaskCheck(task: task, onTap: () => work.toggleDone(task)),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          decoration: task.isDone ? TextDecoration.lineThrough : null,
                          color: task.isDone ? AppColors.muted : AppColors.text,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: meta),
                      ],
                    ],
                  ),
                ),
              ),
              if (task.priority <= 2 && !task.isDone)
                Padding(
                  padding: const EdgeInsets.only(top: 3, left: 6),
                  child: Pill(task.priority == 1 ? 'Urgent' : 'High', color: AppColors.priority(task.priority)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swipeBg(Alignment a, Color c, IconData i) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: a,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(18)),
        child: Icon(i, color: Colors.white),
      );
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Meta(this.icon, this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          if (text.isNotEmpty) ...[
            const SizedBox(width: 3),
            Text(text, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w500)),
          ],
        ],
      );
}

/// Inline natural-language quick add.
class QuickAddBar extends StatefulWidget {
  final String? projectId;
  final String hint;
  const QuickAddBar({super.key, this.projectId, this.hint = 'Add task… e.g. "Fix login bug tomorrow 5pm p1 #auth"'});
  @override
  State<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends State<QuickAddBar> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  ParsedTask? _preview;

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    final t = await context.read<WorkStore>().quickAdd(text, projectId: widget.projectId);
    _c.clear();
    setState(() => _preview = null);
    if (mounted) {
      toast(context, 'Added "${t.title}"${t.due != null ? ' · ${fmtDayTime(t.due!, withTime: t.hasTime)}' : ''}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _c,
          focusNode: _focus,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => setState(() => _preview = v.trim().isEmpty ? null : parseQuickTask(v)),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: const TextStyle(fontSize: 13.5, color: AppColors.muted),
            prefixIcon: const Icon(Icons.add_rounded, color: AppColors.primary),
            suffixIcon: _c.text.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.arrow_upward_rounded, color: AppColors.primary), onPressed: _submit),
          ),
        ),
        if (_preview != null && (_preview!.due != null || _preview!.priority != null || _preview!.tags.isNotEmpty || _preview!.recurrence != 'none'))
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              if (_preview!.due != null)
                Pill(fmtDayTime(_preview!.due!, withTime: _preview!.hasTime), icon: Icons.event_rounded),
              if (_preview!.priority != null)
                Pill('P${_preview!.priority}', color: AppColors.priority(_preview!.priority!), icon: Icons.flag_rounded),
              if (_preview!.recurrence != 'none') Pill(_preview!.recurrence, color: AppColors.teal, icon: Icons.repeat_rounded),
              for (final t in _preview!.tags) Pill('#$t', color: AppColors.violet),
              if (_preview!.projectName != null) Pill('@${_preview!.projectName}', color: AppColors.info),
            ]),
          ),
      ],
    );
  }
}
