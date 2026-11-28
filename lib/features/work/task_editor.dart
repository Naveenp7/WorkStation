import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';
import 'focus_screen.dart';

class TaskEditorScreen extends StatefulWidget {
  final TaskItem? task;
  final String? projectId;
  final DateTime? initialDue;
  const TaskEditorScreen({super.key, this.task, this.projectId, this.initialDue});
  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  late TextEditingController _title;
  late TextEditingController _notes;
  late TextEditingController _tags;
  late int _priority;
  late String _status;
  DateTime? _due;
  bool _hasTime = false;
  int? _remind; // minutes before due; -1 = none
  late String _recurrence;
  String? _projectId;
  int? _estimate;
  late List<SubTask> _subs;
  final _subC = TextEditingController();
  bool _aiBusy = false;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? '');
    _notes = TextEditingController(text: t?.notes ?? '');
    _tags = TextEditingController(text: t?.tags.join(', ') ?? '');
    _priority = t?.priority ?? 3;
    _status = t?.status ?? 'todo';
    _due = t?.due ?? widget.initialDue;
    _hasTime = t?.hasTime ?? false;
    if (t?.reminderAt != null && t?.due != null) {
      _remind = t!.due!.difference(t.reminderAt!).inMinutes;
    } else if (t?.reminderAt != null) {
      _remind = 0;
    }
    _recurrence = t?.recurrence ?? 'none';
    _projectId = t?.projectId ?? widget.projectId;
    _estimate = t?.estimateMin;
    _subs = t?.subtasks.map((s) => SubTask(id: s.id, title: s.title, done: s.done)).toList() ?? [];
  }

  TaskItem _build() {
    final t = widget.task ?? TaskItem(title: '');
    t
      ..title = _title.text.trim()
      ..notes = _notes.text.trim()
      ..tags = parseTags(_tags.text)
      ..priority = _priority
      ..due = _due
      ..hasTime = _due != null && _hasTime
      ..recurrence = _recurrence
      ..projectId = _projectId
      ..estimateMin = _estimate
      ..subtasks = _subs;
    t.reminderAt = (_remind != null && _due != null)
        ? (_hasTime ? _due!.subtract(Duration(minutes: _remind!)) : DateTime(_due!.year, _due!.month, _due!.day, 9))
        : null;
    return t;
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      toast(context, 'Give the task a title', error: true);
      return;
    }
    final work = context.read<WorkStore>();
    final t = _build();
    final wasDone = widget.task?.isDone ?? false;
    if (_status == 'done' && !wasDone) {
      await work.saveTask(t);
      await work.toggleDone(t);
    } else {
      if (_status != 'done') t.completedAt = null;
      t.status = _status;
      await work.saveTask(t);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (d == null) return;
    setState(() {
      _due = DateTime(d.year, d.month, d.day, _due?.hour ?? 0, _due?.minute ?? 0);
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _due != null && _hasTime ? TimeOfDay.fromDateTime(_due!) : const TimeOfDay(hour: 10, minute: 0),
    );
    if (t == null) return;
    final base = _due ?? today;
    setState(() {
      _due = DateTime(base.year, base.month, base.day, t.hour, t.minute);
      _hasTime = true;
      _remind ??= 10;
    });
  }

  Future<void> _aiBreakdown() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _aiBusy = true);
    try {
      final work = context.read<WorkStore>();
      final t = _build();
      t.status = _status;
      if (_isNew) {
        // breakdown needs a stored task
        await work.saveTask(t);
      }
      await work.aiBreakdown(t);
      setState(() {
        _subs = t.subtasks;
        _estimate = t.estimateMin;
      });
      if (mounted && _isNew) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(task: t)));
      }
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New task' : 'Task'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await confirmDialog(context, 'Delete task?', 'This cannot be undone.')) {
                  await work.deleteTask(widget.task!);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(
            controller: _title,
            autofocus: _isNew,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(hintText: 'What needs to be done?'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: null,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Notes, links, acceptance criteria…'),
          ),
          const SectionHeader('Status'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'todo', label: Text('To do'), icon: Icon(Icons.radio_button_unchecked, size: 16)),
              ButtonSegment(value: 'doing', label: Text('Doing'), icon: Icon(Icons.timelapse_rounded, size: 16)),
              ButtonSegment(value: 'done', label: Text('Done'), icon: Icon(Icons.check_circle_outline, size: 16)),
            ],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
          const SectionHeader('Priority'),
          Row(
            children: [
              for (final p in [1, 2, 3, 4])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: p < 4 ? 8 : 0),
                    child: _ChoiceBox(
                      label: const ['Urgent', 'High', 'Normal', 'Low'][p - 1],
                      color: AppColors.priority(p),
                      selected: _priority == p,
                      onTap: () => setState(() => _priority = p),
                    ),
                  ),
                ),
            ],
          ),
          const SectionHeader('When'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_rounded),
                  title: Text(_due == null ? 'No due date' : fmtDate(_due!)),
                  trailing: _due == null
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() {
                                _due = null;
                                _hasTime = false;
                                _remind = null;
                              })),
                  onTap: _pickDate,
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.schedule_rounded),
                  title: Text(_due != null && _hasTime ? fmtTime(_due!) : 'No time'),
                  trailing: _hasTime
                      ? IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => _hasTime = false))
                      : null,
                  onTap: _pickTime,
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.notifications_none_rounded),
                  title: const Text('Reminder'),
                  trailing: DropdownButton<int?>(
                    value: _remind,
                    underline: const SizedBox(),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      DropdownMenuItem(value: 0, child: Text(_hasTime ? 'At time' : 'Morning (9:00)')),
                      if (_hasTime) ...[
                        const DropdownMenuItem(value: 5, child: Text('5 min before')),
                        const DropdownMenuItem(value: 10, child: Text('10 min before')),
                        const DropdownMenuItem(value: 30, child: Text('30 min before')),
                        const DropdownMenuItem(value: 60, child: Text('1 hour before')),
                        const DropdownMenuItem(value: 1440, child: Text('1 day before')),
                      ],
                    ],
                    onChanged: _due == null
                        ? null
                        : (v) => setState(() => _remind = v),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.repeat_rounded),
                  title: const Text('Repeat'),
                  trailing: DropdownButton<String>(
                    value: _recurrence,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'none', child: Text('Never')),
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(value: 'weekdays', child: Text('Weekdays')),
                      DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                      DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    ],
                    onChanged: (v) => setState(() {
                      _recurrence = v ?? 'none';
                      if (_recurrence != 'none') _due ??= today;
                    }),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.hourglass_empty_rounded),
                  title: const Text('Estimate'),
                  trailing: DropdownButton<int?>(
                    value: _estimate != null && [15, 30, 45, 60, 90, 120, 180, 240, 480].contains(_estimate) ? _estimate : null,
                    hint: Text(_estimate != null ? fmtMinutes(_estimate!) : 'None'),
                    underline: const SizedBox(),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      for (final m in [15, 30, 45, 60, 90, 120, 180, 240, 480])
                        DropdownMenuItem(value: m, child: Text(fmtMinutes(m))),
                    ],
                    onChanged: (v) => setState(() => _estimate = v),
                  ),
                ),
              ],
            ),
          ),
          const SectionHeader('Organize'),
          DropdownButtonFormField<String?>(
            initialValue: work.projectById(_projectId) == null ? null : _projectId,
            decoration: const InputDecoration(labelText: 'Project', prefixIcon: Icon(Icons.folder_outlined)),
            items: [
              const DropdownMenuItem(value: null, child: Text('No project')),
              for (final p in work.projects)
                DropdownMenuItem(
                  value: p.id,
                  child: Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(p.color), shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Text(p.name),
                  ]),
                ),
            ],
            onChanged: (v) => setState(() => _projectId = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tags,
            decoration: const InputDecoration(labelText: 'Tags', hintText: 'bug, backend, review', prefixIcon: Icon(Icons.tag_rounded)),
          ),
          SectionHeader(
            'Subtasks${_subs.isEmpty ? '' : ' · ${_subs.where((s) => s.done).length}/${_subs.length}'}',
            trailing: hasKey
                ? AiButton(label: 'Break down', compact: true, loading: _aiBusy, onPressed: _aiBreakdown)
                : null,
          ),
          if (_subs.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (a, b) => setState(() {
                  if (b > a) b--;
                  _subs.insert(b, _subs.removeAt(a));
                }),
                children: [
                  for (var i = 0; i < _subs.length; i++)
                    ListTile(
                      key: ValueKey(_subs[i].id),
                      dense: true,
                      leading: Checkbox(
                        value: _subs[i].done,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                        onChanged: (v) => setState(() => _subs[i].done = v ?? false),
                      ),
                      title: Text(_subs[i].title,
                          style: TextStyle(
                              fontSize: 14,
                              decoration: _subs[i].done ? TextDecoration.lineThrough : null,
                              color: _subs[i].done ? AppColors.muted : null)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _subs.removeAt(i))),
                        ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle_rounded, color: AppColors.muted)),
                      ]),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _subC,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Add subtask', prefixIcon: Icon(Icons.add_rounded)),
            onSubmitted: (v) {
              if (v.trim().isEmpty) return;
              setState(() => _subs.add(SubTask(title: v.trim())));
              _subC.clear();
            },
          ),
          if (!_isNew) ...[
            const SectionHeader('Activity'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _info(Icons.add_circle_outline_rounded, 'Created ${fmtFull(widget.task!.createdAt)}'),
                  if (widget.task!.completedAt != null)
                    _info(Icons.check_circle_outline_rounded, 'Completed ${fmtFull(widget.task!.completedAt!)}'),
                  _info(Icons.timer_outlined, 'Focused ${fmtMinutes(widget.task!.focusMinutes)}'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => FocusScreen(task: widget.task))),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start focus session'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _info(IconData i, String s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(i, size: 16, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(s, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
        ]),
      );
}

class _ChoiceBox extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _ChoiceBox({required this.label, required this.color, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.12) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : AppColors.border, width: selected ? 1.6 : 1),
          ),
          child: Column(children: [
            Icon(Icons.flag_rounded, size: 18, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? color : AppColors.text)),
          ]),
        ),
      );
}
