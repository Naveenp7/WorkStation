import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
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
  int? _remind;
  late String _recurrence;
  String? _projectId;
  int? _estimate;
  late List<SubTask> _subs;
  final _subC = TextEditingController();
  bool _aiBusy = false;

  bool get _isNew => widget.task == null;

  static const _recurrenceLabels = {'none': 'Never', 'daily': 'Every day', 'weekdays': 'Weekdays', 'weekly': 'Every week', 'monthly': 'Every month'};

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
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _due ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 5));
    if (d == null) return;
    setState(() => _due = DateTime(d.year, d.month, d.day, _due?.hour ?? 0, _due?.minute ?? 0));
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
    if (_title.text.trim().isEmpty) {
      toast(context, 'Add a title first', error: true);
      return;
    }
    setState(() => _aiBusy = true);
    try {
      final work = context.read<WorkStore>();
      final t = _build();
      t.status = _status;
      if (_isNew) await work.saveTask(t);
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

  String _remindLabel() {
    if (_remind == null) return 'None';
    if (_remind == 0) return _hasTime ? 'At time' : 'Morning, 9:00';
    if (_remind == 1440) return '1 day before';
    if (_remind == 60) return '1 hour before';
    return '$_remind min before';
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    final project = work.projectById(_projectId);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New task' : 'Task'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Ic.trash, size: 21),
              onPressed: () async {
                if (await confirmDialog(context, 'Delete task?', 'This can’t be undone.')) {
                  await work.deleteTask(widget.task!);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: _save, child: const Text('Save')),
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
            maxLines: null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: AppColors.text),
            decoration: InputDecoration(suffixIcon: MicButton(controller: _title), 
              hintText: 'What needs doing?',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            ),
          ),
          TextField(
            controller: _notes,
            maxLines: null,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.5),
            decoration: InputDecoration(suffixIcon: MicButton(controller: _notes), 
              hintText: 'Add notes',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'todo', label: Text('To do')),
                ButtonSegment(value: 'doing', label: Text('In progress')),
                ButtonSegment(value: 'done', label: Text('Done')),
              ],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
          ),
          const SectionHeader('Priority'),
          Row(
            children: [
              for (final p in [1, 2, 3, 4])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: p < 4 ? 8 : 0),
                    child: _PriorityBox(p: p, selected: _priority == p, onTap: () => setState(() => _priority = p)),
                  ),
                ),
            ],
          ),
          const SectionHeader('When'),
          ListGroup(children: [
            ListRow(
              icon: Ic.calendar,
              title: 'Date',
              value: _due == null ? 'None' : fmtDate(_due!),
              trailing: _due == null ? null : _clear(() => setState(() {
                    _due = null;
                    _hasTime = false;
                    _remind = null;
                  })),
              onTap: _pickDate,
            ),
            ListRow(
              icon: Ic.clock,
              title: 'Time',
              value: _due != null && _hasTime ? fmtTime(_due!) : 'None',
              trailing: _hasTime ? _clear(() => setState(() => _hasTime = false)) : null,
              onTap: _pickTime,
            ),
            ListRow(
              icon: Ic.bell,
              title: 'Reminder',
              value: _remindLabel(),
              chevron: true,
              onTap: _due == null
                  ? () => toast(context, 'Set a date first')
                  : () async {
                      final r = await pickOption<int?>(context, 'Reminder', [
                        (null, 'None'),
                        (0, _hasTime ? 'At time' : 'Morning, 9:00'),
                        if (_hasTime) ...[(5, '5 min before'), (10, '10 min before'), (30, '30 min before'), (60, '1 hour before'), (1440, '1 day before')],
                      ], _remind);
                      if (r != null) setState(() => _remind = r.value);
                    },
            ),
            ListRow(
              icon: Ic.repeat,
              title: 'Repeat',
              value: _recurrenceLabels[_recurrence],
              chevron: true,
              onTap: () async {
                final r = await pickOption<String>(context, 'Repeat', [for (final e in _recurrenceLabels.entries) (e.key, e.value)], _recurrence);
                if (r != null) {
                  setState(() {
                    _recurrence = r.value;
                    if (_recurrence != 'none') _due ??= today;
                  });
                }
              },
            ),
            ListRow(
              icon: Ic.hourglass,
              title: 'Estimate',
              value: _estimate == null ? 'None' : fmtMinutes(_estimate!),
              chevron: true,
              onTap: () async {
                final r = await pickOption<int?>(context, 'Estimate', [
                  (null, 'None'),
                  for (final m in [15, 30, 45, 60, 90, 120, 180, 240, 480]) (m, fmtMinutes(m)),
                ], _estimate);
                if (r != null) setState(() => _estimate = r.value);
              },
            ),
          ]),
          const SectionHeader('Organize'),
          ListGroup(children: [
            ListRow(
              icon: Ic.folder,
              title: 'Project',
              value: project?.name ?? 'None',
              chevron: true,
              onTap: () async {
                final r = await pickOption<String?>(context, 'Project', [
                  (null, 'No project'),
                  for (final p in work.projects) (p.id, p.name),
                ], _projectId);
                if (r != null) setState(() => _projectId = r.value);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
              child: Row(children: [
                Icon(Ic.tag, size: 21, color: AppColors.muted),
                const SizedBox(width: 15),
                Expanded(
                  child: TextField(
                    controller: _tags,
                    decoration: InputDecoration(suffixIcon: MicButton(controller: _tags), 
                      hintText: 'Tags — bug, backend',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
          SectionHeader(
            _subs.isEmpty ? 'Subtasks' : 'Subtasks  ${_subs.where((s) => s.done).length}/${_subs.length}',
            trailing: hasKey ? AiButton(label: 'Break down', compact: true, loading: _aiBusy, onPressed: _aiBreakdown, icon: Ic.subtasks) : null,
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              if (_subs.isNotEmpty)
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
                  onReorderItem: (a, b) => setState(() => _subs.insert(b, _subs.removeAt(a))),
                  children: [
                    for (var i = 0; i < _subs.length; i++)
                      Container(
                        key: ValueKey(_subs[i].id),
                        color: AppColors.surface,
                        padding: const EdgeInsets.only(left: 4, right: 8),
                        child: Row(children: [
                          Checkbox(value: _subs[i].done, onChanged: (v) => setState(() => _subs[i].done = v ?? false)),
                          Expanded(
                            child: Text(_subs[i].title,
                                style: TextStyle(
                                    fontSize: 14.5,
                                    decoration: _subs[i].done ? TextDecoration.lineThrough : null,
                                    color: _subs[i].done ? AppColors.faint : AppColors.text)),
                          ),
                          IconButton(icon: Icon(Ic.close, size: 16, color: AppColors.faint), onPressed: () => setState(() => _subs.removeAt(i))),
                          ReorderableDragStartListener(index: i, child: Icon(Ic.drag, size: 18, color: AppColors.faint)),
                        ]),
                      ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                child: Row(children: [
                  Icon(Ic.add, size: 18, color: AppColors.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _subC,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(suffixIcon: MicButton(controller: _subC), 
                        hintText: 'Add a step',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onSubmitted: (v) {
                        if (v.trim().isEmpty) return;
                        setState(() => _subs.add(SubTask(title: v.trim())));
                        _subC.clear();
                      },
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          if (!_isNew) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FocusScreen(task: widget.task))),
              icon: const Icon(Ic.play, size: 16),
              label: const Text('Start a focus session'),
            ),
            const SizedBox(height: 18),
            Text(
              'Created ${fmtFull(widget.task!.createdAt)}'
              '${widget.task!.completedAt != null ? '\nCompleted ${fmtFull(widget.task!.completedAt!)}' : ''}'
              '${widget.task!.focusMinutes > 0 ? '\nFocused ${fmtMinutes(widget.task!.focusMinutes)}' : ''}',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.faint, fontSize: 12.5, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }

  Widget _clear(VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: Icon(Ic.close, size: 16, color: AppColors.faint)),
      );
}

class _PriorityBox extends StatelessWidget {
  final int p;
  final bool selected;
  final VoidCallback onTap;
  const _PriorityBox({required this.p, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final color = AppColors.priority(p);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.ink : AppColors.border),
        ),
        child: Column(children: [
          Icon(Ic.flagFill, size: 16, color: selected && p >= 3 ? AppColors.onInk : color),
          const SizedBox(height: 4),
          Text(AppColors.priorityLabel(p),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: selected ? AppColors.onInk : AppColors.text)),
        ]),
      ),
    );
  }
}
