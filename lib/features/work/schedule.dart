import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

class ScheduleTab extends StatefulWidget {
  const ScheduleTab({super.key});
  @override
  State<ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<ScheduleTab> {
  DateTime _day = today;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final weekStart = _day.subtract(Duration(days: _day.weekday - 1));
    final events = work.eventsOn(_day);
    final dueTasks = work.tasks.where((t) => t.due != null && sameDay(t.due!, _day)).toList();
    final timed = dueTasks.where((t) => t.hasTime).toList();
    final allDay = dueTasks.where((t) => !t.hasTime).toList();

    final items = <(DateTime, Widget)>[
      for (final e in events) (e.start, _EventCard(e)),
      for (final t in timed) (t.due!, _TimedTask(t)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Row(children: [
          Text(DateFormat('MMMM y').format(_day), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 7)))),
          TextButton(onPressed: () => setState(() => _day = today), child: const Text('Today')),
          IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => setState(() => _day = _day.add(const Duration(days: 7)))),
        ]),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: _dayCell(work, weekStart.add(Duration(days: i)))),
          ],
        ),
        SectionHeader(fmtDate(_day), action: 'Pick date', onAction: () async {
          final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
          if (d != null) setState(() => _day = d);
        }),
        if (allDay.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 6),
            child: Text('ALL DAY', style: TextStyle(fontSize: 11, letterSpacing: 1, color: AppColors.muted, fontWeight: FontWeight.w700)),
          ),
          for (final t in allDay) TaskTile(task: t),
          const SizedBox(height: 8),
        ],
        if (items.isEmpty && allDay.isEmpty)
          EmptyState(
            icon: Icons.calendar_today_rounded,
            title: 'Free day',
            message: 'Add time blocks, meetings or tasks with a time to build your schedule.',
            actionLabel: 'Add time block',
            onAction: () => openEventEditor(context, date: _day),
          )
        else
          for (final it in items) it.$2,
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => openEventEditor(context, date: _day),
              icon: const Icon(Icons.more_time_rounded),
              label: const Text('Time block'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => TaskEditorScreen(initialDue: _day))),
              icon: const Icon(Icons.add_task_rounded),
              label: const Text('Task'),
            ),
          ),
        ]),
      ],
    );
  }

  Widget _dayCell(WorkStore work, DateTime d) {
    final selected = sameDay(d, _day);
    final isToday = sameDay(d, DateTime.now());
    final hasItems = work.eventsOn(d).isNotEmpty || work.tasks.any((t) => !t.isDone && t.due != null && sameDay(t.due!, d));
    return GestureDetector(
      onTap: () => setState(() => _day = d),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.primary : (isToday ? AppColors.primary.withValues(alpha: 0.4) : AppColors.border)),
        ),
        child: Column(children: [
          Text(DateFormat('E').format(d).substring(0, 2),
              style: TextStyle(fontSize: 11.5, color: selected ? Colors.white70 : AppColors.muted)),
          const SizedBox(height: 4),
          Text('${d.day}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: selected ? Colors.white : AppColors.text)),
          const SizedBox(height: 4),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: hasItems ? (selected ? Colors.white : AppColors.primary) : Colors.transparent),
          ),
        ]),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final ScheduleEvent e;
  const _EventCard(this.e);
  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    final p = work.projectById(e.projectId);
    final color = p != null ? Color(p.color) : AppColors.info;
    final now = DateTime.now();
    final live = now.isAfter(e.start) && now.isBefore(e.end);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 58,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtTime(e.start), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
              Text(fmtTime(e.end), style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
            ]),
          ),
          Expanded(
            child: AppCard(
              color: color.withValues(alpha: 0.06),
              borderColor: color.withValues(alpha: 0.3),
              padding: const EdgeInsets.all(12),
              onTap: () => openEventEditor(context, event: e),
              child: Row(children: [
                Container(width: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                      if (live) const Pill('Now', color: AppColors.success, filled: true),
                    ]),
                    Text('${e.end.difference(e.start).inMinutes} min${p != null ? ' · ${p.name}' : ''}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    if (e.notes.isNotEmpty)
                      Text(e.notes, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _TimedTask extends StatelessWidget {
  final TaskItem t;
  const _TimedTask(this.t);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 58,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(fmtTime(t.due!), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
        ),
        Expanded(child: TaskTile(task: t)),
      ]);
}

Future<void> openEventEditor(BuildContext context, {ScheduleEvent? event, DateTime? date}) {
  return showAppSheet(context, _EventEditor(event: event, date: date));
}

class _EventEditor extends StatefulWidget {
  final ScheduleEvent? event;
  final DateTime? date;
  const _EventEditor({this.event, this.date});
  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late final _notes = TextEditingController(text: widget.event?.notes ?? '');
  late DateTime _start;
  late DateTime _end;
  late int? _remind = widget.event?.remindBefore ?? 10;
  late String? _project = widget.event?.projectId;

  @override
  void initState() {
    super.initState();
    if (widget.event != null) {
      _start = widget.event!.start;
      _end = widget.event!.end;
    } else {
      final base = widget.date ?? today;
      final now = DateTime.now();
      final h = sameDay(base, now) ? now.hour + 1 : 10;
      _start = DateTime(base.year, base.month, base.day, h.clamp(0, 23));
      _end = _start.add(const Duration(hours: 1));
    }
  }

  Future<void> _pick(bool start) async {
    final cur = start ? _start : _end;
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    final v = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    setState(() {
      if (start) {
        final dur = _end.difference(_start);
        _start = v;
        _end = v.add(dur);
      } else {
        _end = v.isAfter(_start) ? v : _start.add(const Duration(minutes: 30));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    return SheetScaffold(
      title: widget.event == null ? 'New time block' : 'Edit time block',
      actions: [
        if (widget.event != null)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await work.deleteEvent(widget.event!);
              if (context.mounted) Navigator.pop(context);
            },
          ),
      ],
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
              controller: _title,
              autofocus: widget.event == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Deep work, standup, code review…')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _timeBox('Starts', _start, () => _pick(true))),
            const SizedBox(width: 10),
            Expanded(child: _timeBox('Ends', _end, () => _pick(false))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final m in [15, 30, 60, 90, 120])
              ActionChip(
                label: Text(fmtMinutes(m)),
                onPressed: () => setState(() => _end = _start.add(Duration(minutes: m))),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<int?>(
                initialValue: _remind,
                decoration: const InputDecoration(labelText: 'Reminder'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('None')),
                  DropdownMenuItem(value: 0, child: Text('At start')),
                  DropdownMenuItem(value: 5, child: Text('5 min before')),
                  DropdownMenuItem(value: 10, child: Text('10 min before')),
                  DropdownMenuItem(value: 30, child: Text('30 min before')),
                ],
                onChanged: (v) => setState(() => _remind = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: work.projectById(_project) == null ? null : _project,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Project'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('None')),
                  for (final p in work.projects) DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _project = v),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(controller: _notes, maxLines: 3, minLines: 1, decoration: const InputDecoration(hintText: 'Notes')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (_title.text.trim().isEmpty) {
                toast(context, 'Add a title', error: true);
                return;
              }
              final e = widget.event ?? ScheduleEvent(title: '', start: _start, end: _end);
              e
                ..title = _title.text.trim()
                ..start = _start
                ..end = _end
                ..notes = _notes.text.trim()
                ..remindBefore = _remind
                ..projectId = _project;
              await work.saveEvent(e);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ]),
      ),
    );
  }

  Widget _timeBox(String label, DateTime v, VoidCallback onTap) => AppCard(
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 2),
          Text(fmtTime(v), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          Text(fmtDay(v), style: const TextStyle(fontSize: 12)),
        ]),
      );
}
