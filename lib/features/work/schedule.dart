import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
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
      for (final e in events) (e.start, _EventRow(e)),
      for (final t in timed) (t.due!, _TimedTask(t)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
      children: [
        Row(children: [
          const SizedBox(width: 4),
          Text(DateFormat('MMMM y').format(_day), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: AppColors.text, letterSpacing: -0.3)),
          const Spacer(),
          IconButton(icon: const Icon(PhosphorCaretLeft.icon, size: 18), onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 7)))),
          TextButton(onPressed: () => setState(() => _day = today), child: const Text('Today')),
          IconButton(icon: const Icon(Ic.chevron, size: 18), onPressed: () => setState(() => _day = _day.add(const Duration(days: 7)))),
        ]),
        const SizedBox(height: 4),
        GestureDetector(
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() < 200) return;
            setState(() => _day = _day.add(Duration(days: v < 0 ? 7 : -7)));
          },
          child: Row(children: [for (var i = 0; i < 7; i++) Expanded(child: _dayCell(work, weekStart.add(Duration(days: i))))]),
        ),
        SectionHeader(sameDay(_day, DateTime.now()) ? 'Today · ${fmtDate(_day)}' : fmtDate(_day), action: 'Pick date', onAction: () async {
          final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
          if (d != null) setState(() => _day = d);
        }),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Column(
            key: ValueKey(_day),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (allDay.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text('All day', style: TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w600)),
                ),
                TaskList(allDay),
                const SizedBox(height: 16),
              ],
              if (items.isEmpty && allDay.isEmpty)
                EmptyState(
                  icon: Ic.calendar,
                  title: 'Nothing planned',
                  message: 'Block time for deep work, add meetings, or give tasks a time.',
                  actionLabel: 'Add time block',
                  onAction: () => openEventEditor(context, date: _day),
                )
              else
                ...staggered([for (final it in items) it.$2]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => openEventEditor(context, date: _day), icon: const Icon(Ic.clock, size: 18), label: const Text('Time block'))),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(initialDue: _day))),
              icon: const Icon(Ic.task, size: 18),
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
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2.5),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.ink : AppColors.border),
        ),
        child: Column(children: [
          Text(DateFormat('E').format(d).substring(0, 3),
              style: TextStyle(fontSize: 11.5, color: selected ? AppColors.onInk.withValues(alpha: 0.7) : AppColors.muted, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text('${d.day}',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: selected ? AppColors.onInk : (isToday ? AppColors.accent : AppColors.text))),
          const SizedBox(height: 5),
          Dot(hasItems ? (selected ? AppColors.onInk : AppColors.accent) : Colors.transparent, size: 4),
        ]),
      ),
    );
  }
}

/// Small helper so the left-caret icon lives with the others.
class PhosphorCaretLeft {
  static const icon = Ic.back;
}

class _EventRow extends StatelessWidget {
  final ScheduleEvent e;
  const _EventRow(this.e);
  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    final p = work.projectById(e.projectId);
    final color = p != null ? Color(p.color) : AppColors.info;
    final now = DateTime.now();
    final live = now.isAfter(e.start) && now.isBefore(e.end);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 62,
          child: Padding(
            padding: const EdgeInsets.only(top: 14, left: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtTime(e.start), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.text)),
              Text(fmtTime(e.end), style: TextStyle(color: AppColors.faint, fontSize: 11.5)),
            ]),
          ),
        ),
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            onTap: () => openEventEditor(context, event: e),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(width: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(e.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text))),
                      if (live) const PulseDot(AppColors.success, size: 7),
                    ]),
                    const SizedBox(height: 2),
                    Text('${fmtMinutes(e.end.difference(e.start).inMinutes)}${p != null ? ' · ${p.name}' : ''}', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    if (e.notes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(e.notes, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _TimedTask extends StatelessWidget {
  final TaskItem t;
  const _TimedTask(this.t);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 62,
            child: Padding(
              padding: const EdgeInsets.only(top: 16, left: 4),
              child: Text(fmtTime(t.due!), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.text)),
            ),
          ),
          Expanded(child: TaskList([t])),
        ]),
      );
}

Future<void> openEventEditor(BuildContext context, {ScheduleEvent? event, DateTime? date}) => showAppSheet(context, _EventEditor(event: event, date: date));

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

  String _remindLabel() => switch (_remind) {
        null => 'None',
        0 => 'At start',
        _ => '$_remind min before',
      };

  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    final dur = _end.difference(_start).inMinutes;
    return SheetScaffold(
      title: widget.event == null ? 'New time block' : 'Edit time block',
      actions: [
        if (widget.event != null)
          IconButton(
            icon: const Icon(Ic.trash, size: 20),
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
              decoration: const InputDecoration(hintText: 'Deep work, stand-up, code review…')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _timeBox('Starts', _start, () => _pick(true))),
            const SizedBox(width: 10),
            Expanded(child: _timeBox('Ends', _end, () => _pick(false))),
          ]),
          const SizedBox(height: 10),
          ChipRow(children: [
            for (final m in [15, 30, 60, 90, 120])
              SelectChip(label: fmtMinutes(m), selected: dur == m, onTap: () => setState(() => _end = _start.add(Duration(minutes: m)))),
          ]),
          const SizedBox(height: 10),
          ListGroup(children: [
            ListRow(
              icon: Ic.bell,
              title: 'Reminder',
              value: _remindLabel(),
              chevron: true,
              onTap: () async {
                final r = await pickOption<int?>(context, 'Reminder', const [(null, 'None'), (0, 'At start'), (5, '5 min before'), (10, '10 min before'), (30, '30 min before')], _remind);
                if (r != null) setState(() => _remind = r.value);
              },
            ),
            ListRow(
              icon: Ic.folder,
              title: 'Project',
              value: work.projectById(_project)?.name ?? 'None',
              chevron: true,
              onTap: () async {
                final r = await pickOption<String?>(context, 'Project', [(null, 'None'), for (final p in work.projects) (p.id, p.name)], _project);
                if (r != null) setState(() => _project = r.value);
              },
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
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(fmtTime(v), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18, color: AppColors.text, letterSpacing: -0.4)),
          Text(fmtDay(v), style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ]),
      );
}
