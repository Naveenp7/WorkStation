import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/work_store.dart';
import 'task_editor.dart';

class TaskCheck extends StatelessWidget {
  final TaskItem task;
  final VoidCallback onTap;
  const TaskCheck({super.key, required this.task, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final strong = task.priority <= 2 && !task.isDone;
    final c = strong ? AppColors.priority(task.priority) : AppColors.faint;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: task.isDone ? AppColors.ink : Colors.transparent,
            border: Border.all(color: task.isDone ? AppColors.ink : c, width: 1.6),
          ),
          child: task.isDone
              ? Icon(Ic.check, size: 13, color: AppColors.onInk)
              : task.status == 'doing'
                  ? Center(child: Dot(c == AppColors.faint ? AppColors.accent : c, size: 8))
                  : null,
        ),
      ),
    );
  }
}

/// A list of tasks rendered inside one grouped card.
class TaskList extends StatelessWidget {
  final List<TaskItem> tasks;
  final bool showProject;
  const TaskList(this.tasks, {super.key, this.showProject = true});
  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < tasks.length; i++) ...[
          TaskTile(task: tasks[i], showProject: showProject),
          if (i < tasks.length - 1) Divider(indent: 50, color: AppColors.border),
        ],
      ]),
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
          null,
          fmtDayTime(task.due!, withTime: task.hasTime),
          task.isDone
              ? AppColors.faint
              : task.isOverdue
                  ? AppColors.danger
                  : (sameDay(task.due!, DateTime.now()) ? AppColors.accent : AppColors.muted),
        ),
      if (task.recurrence != 'none') _Meta(Ic.repeat, '', AppColors.muted),
      if (task.reminderAt != null && !task.isDone) _Meta(Ic.bell, '', AppColors.muted),
      if (task.subtasks.isNotEmpty) _Meta(Ic.subtasks, '$subsDone/${task.subtasks.length}', AppColors.muted),
      if (p != null)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Dot(Color(p.color), size: 7),
          const SizedBox(width: 5),
          Text(p.name, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ]),
      for (final t in task.tags.take(2)) Text('#$t', style: TextStyle(fontSize: 12.5, color: AppColors.faint)),
    ];
    return Dismissible(
      key: ValueKey(task.id),
      background: _swipeBg(Alignment.centerLeft, AppColors.success, task.isDone ? Ic.undo : Ic.check, task.isDone ? 'Reopen' : 'Done'),
      secondaryBackground: _swipeBg(Alignment.centerRight, AppColors.danger, Ic.trash, 'Delete'),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await work.toggleDone(task);
          return false;
        }
        return confirmDialog(context, 'Delete task?', '“${task.title}” will be removed.');
      },
      onDismissed: (_) => work.deleteTask(task),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(task: task))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TaskCheck(
                task: task,
                onTap: () async {
                  final completing = !task.isDone;
                  await work.toggleDone(task);
                  if (completing && context.mounted) toast(context, _cheer(task.title));
                },
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          letterSpacing: -0.1,
                          decoration: task.isDone ? TextDecoration.lineThrough : null,
                          decorationColor: AppColors.faint,
                          color: task.isDone ? AppColors.faint : AppColors.text,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(spacing: 10, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: meta),
                      ],
                    ],
                  ),
                ),
              ),
              if (task.priority <= 2 && !task.isDone)
                Padding(
                  padding: const EdgeInsets.only(top: 7, left: 8),
                  child: Icon(Ic.flagFill, size: 15, color: AppColors.priority(task.priority)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swipeBg(Alignment a, Color c, IconData i, String label) => Container(
        color: c,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: a,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ]),
      );
}

String _cheer(String title) {
  const lines = ['Nice work', 'Done and dusted', 'One less thing', 'Crushed it', 'Look at you go'];
  return '${lines[title.length % lines.length]} — “${title.length > 28 ? '${title.substring(0, 28)}…' : title}”';
}

class _Meta extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color color;
  const _Meta(this.icon, this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, size: 13, color: color),
          if (icon != null && text.isNotEmpty) const SizedBox(width: 3),
          if (text.isNotEmpty) Text(text, style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w500)),
        ],
      );
}

/// Inline natural-language quick add.
class QuickAddBar extends StatefulWidget {
  final String? projectId;
  final String hint;
  const QuickAddBar({super.key, this.projectId, this.hint = 'Add a task'});
  @override
  State<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends State<QuickAddBar> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  ParsedTask? _preview;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _c.addListener(() {
      final v = _c.text;
      final p = v.trim().isEmpty ? null : parseQuickTask(v);
      if (mounted && (p?.title != _preview?.title || p?.due != _preview?.due || (v.isEmpty != (_preview == null)))) setState(() => _preview = p);
    });
  }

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
    HapticFeedback.lightImpact();
    if (mounted) {
      toast(context, 'Added “${t.title}”${t.due != null ? ' · ${fmtDayTime(t.due!, withTime: t.hasTime)}' : ''}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final hasChips = p != null && (p.due != null || p.priority != null || p.tags.isNotEmpty || p.recurrence != 'none' || p.projectName != null);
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
          onEditingComplete: () {}, // keep the keyboard open for rapid entry
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: Icon(Ic.add, size: 20, color: AppColors.muted),
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              MicButton(controller: _c),
              if (_c.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: AppColors.ink, foregroundColor: AppColors.onInk),
                    icon: const Icon(Ic.send, size: 18),
                    onPressed: _submit,
                  ),
                ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          child: hasChips
              ? Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    if (p.due != null) Pill(fmtDayTime(p.due!, withTime: p.hasTime), icon: Ic.calendar),
                    if (p.priority != null) Pill(AppColors.priorityLabel(p.priority!), color: AppColors.priority(p.priority!), icon: Ic.flagFill),
                    if (p.recurrence != 'none') Pill(p.recurrence, icon: Ic.repeat),
                    for (final t in p.tags) Pill('#$t'),
                    if (p.projectName != null) Pill('@${p.projectName}', icon: Ic.folder),
                  ]),
                )
              : (_focus.hasFocus && _c.text.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8, left: 6),
                      child: Text('Try “Review PR tomorrow 10am high #backend”',
                          style: TextStyle(fontSize: 12.5, color: AppColors.faint)),
                    )
                  : const SizedBox(width: double.infinity)),
        ),
      ],
    );
  }
}
