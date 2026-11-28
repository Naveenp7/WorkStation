import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/db.dart';
import '../core/gemini.dart';
import '../core/models.dart';
import '../core/notifications.dart';
import '../core/settings.dart';
import '../core/utils.dart';

class WorkStore extends ChangeNotifier {
  final GeminiService ai;
  final SettingsStore settings;
  WorkStore(this.ai, this.settings);

  final _db = LocalDb.instance;
  List<TaskItem> tasks = [];
  List<Project> projects = [];
  List<ScheduleEvent> events = [];
  List<Idea> ideas = [];
  List<JournalEntry> journal = [];
  List<FocusSession> focus = [];
  String dailyPlan = '';
  DateTime? dailyPlanDate;

  Future<void> load() async {
    tasks = (await _db.all('tasks')).map(TaskItem.fromJson).toList();
    projects = (await _db.all('projects')).map(Project.fromJson).toList();
    events = (await _db.all('events')).map(ScheduleEvent.fromJson).toList();
    ideas = (await _db.all('ideas')).map(Idea.fromJson).toList();
    journal = (await _db.all('journal')).map(JournalEntry.fromJson).toList();
    focus = (await _db.all('focus')).map(FocusSession.fromJson).toList();
    final plan = await _db.all('meta_plan');
    if (plan.isNotEmpty) {
      dailyPlan = plan.first['text'] ?? '';
      dailyPlanDate = DateTime.tryParse(plan.first['date'] ?? '');
    }
    projects.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    journal.sort((a, b) => b.date.compareTo(a.date));
    notifyListeners();
  }

  // ───────── Tasks ─────────

  Project? projectById(String? id) {
    if (id == null) return null;
    for (final p in projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  TaskItem? taskById(String? id) {
    if (id == null) return null;
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  int _cmpTask(TaskItem a, TaskItem b) {
    if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
    if (a.status == 'doing' && b.status != 'doing') return -1;
    if (b.status == 'doing' && a.status != 'doing') return 1;
    final ad = a.due, bd = b.due;
    if (ad != null && bd != null && !sameDay(ad, bd)) return ad.compareTo(bd);
    if (ad != null && bd == null) return -1;
    if (ad == null && bd != null) return 1;
    if (a.priority != b.priority) return a.priority.compareTo(b.priority);
    if (ad != null && bd != null) return ad.compareTo(bd);
    return b.createdAt.compareTo(a.createdAt);
  }

  List<TaskItem> get openTasks => tasks.where((t) => !t.isDone).toList()..sort(_cmpTask);

  List<TaskItem> get todayTasks {
    final end = today.add(const Duration(days: 1));
    return tasks.where((t) => !t.isDone && t.due != null && t.due!.isBefore(end)).toList()..sort(_cmpTask);
  }

  List<TaskItem> get overdueTasks => tasks.where((t) => t.isOverdue).toList()..sort(_cmpTask);

  List<TaskItem> get upcomingTasks {
    final end = today.add(const Duration(days: 1));
    return tasks.where((t) => !t.isDone && t.due != null && !t.due!.isBefore(end)).toList()..sort(_cmpTask);
  }

  List<TaskItem> get inboxTasks => tasks.where((t) => !t.isDone && t.due == null).toList()..sort(_cmpTask);

  List<TaskItem> get doneTasks =>
      tasks.where((t) => t.isDone).toList()..sort((a, b) => (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt));

  List<TaskItem> completedOn(DateTime day) =>
      tasks.where((t) => t.isDone && t.completedAt != null && sameDay(t.completedAt!, day)).toList();

  List<TaskItem> tasksForProject(String id) => tasks.where((t) => t.projectId == id).toList()..sort(_cmpTask);

  double projectProgress(String id) {
    final list = tasks.where((t) => t.projectId == id).toList();
    if (list.isEmpty) return 0;
    return list.where((t) => t.isDone).length / list.length;
  }

  Future<void> saveTask(TaskItem t) async {
    final i = tasks.indexWhere((x) => x.id == t.id);
    if (i >= 0) {
      tasks[i] = t;
    } else {
      tasks.add(t);
    }
    await _db.put('tasks', t.id, t.toJson());
    await _syncReminder(t);
    notifyListeners();
  }

  Future<void> _syncReminder(TaskItem t) async {
    if (!settings.notifications || t.isDone || t.reminderAt == null) {
      await Notifier.instance.cancel('task-${t.id}');
      return;
    }
    final when = t.reminderAt!;
    final body = t.due != null ? 'Due ${fmtDayTime(t.due!, withTime: t.hasTime)}' : 'Task reminder';
    await Notifier.instance.schedule('task-${t.id}', t.title, body, when);
  }

  Future<void> deleteTask(TaskItem t) async {
    tasks.removeWhere((x) => x.id == t.id);
    await _db.remove('tasks', t.id);
    await Notifier.instance.cancel('task-${t.id}');
    notifyListeners();
  }

  Future<void> toggleDone(TaskItem t) async {
    if (t.isDone) {
      t.status = 'todo';
      t.completedAt = null;
      await saveTask(t);
      return;
    }
    t.status = 'done';
    t.completedAt = DateTime.now();
    await saveTask(t);
    if (t.recurrence != 'none') {
      final base = t.due ?? DateTime.now();
      final nextDue = nextOccurrence(base, t.recurrence);
      final next = TaskItem(
        title: t.title,
        notes: t.notes,
        priority: t.priority,
        due: nextDue,
        hasTime: t.hasTime,
        reminderAt: t.reminderAt == null ? null : nextDue.subtract(base.difference(t.reminderAt!)),
        projectId: t.projectId,
        tags: List.of(t.tags),
        subtasks: t.subtasks.map((s) => SubTask(title: s.title)).toList(),
        recurrence: t.recurrence,
        estimateMin: t.estimateMin,
      );
      await saveTask(next);
    }
  }

  Future<void> setStatus(TaskItem t, String status) async {
    if (status == 'done') return toggleDone(t);
    t.status = status;
    t.completedAt = null;
    await saveTask(t);
  }

  /// Offline quick-add with natural language parsing.
  Future<TaskItem> quickAdd(String input, {String? projectId}) async {
    final p = parseQuickTask(input);
    String? pid = projectId;
    if (p.projectName != null) {
      final match = projects.where((x) => x.name.toLowerCase().replaceAll(' ', '').startsWith(p.projectName!.toLowerCase()));
      if (match.isNotEmpty) pid = match.first.id;
    }
    final t = TaskItem(
      title: p.title,
      due: p.due,
      hasTime: p.hasTime,
      priority: p.priority ?? 3,
      tags: p.tags,
      projectId: pid,
      recurrence: p.recurrence,
      reminderAt: p.hasTime ? p.due!.subtract(const Duration(minutes: 10)) : null,
    );
    await saveTask(t);
    return t;
  }

  // ───────── Projects ─────────

  Future<void> saveProject(Project p) async {
    final i = projects.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      projects[i] = p;
    } else {
      projects.add(p);
    }
    await _db.put('projects', p.id, p.toJson());
    notifyListeners();
  }

  Future<void> deleteProject(Project p) async {
    projects.removeWhere((x) => x.id == p.id);
    await _db.remove('projects', p.id);
    for (final t in tasks.where((t) => t.projectId == p.id).toList()) {
      t.projectId = null;
      await _db.put('tasks', t.id, t.toJson());
    }
    notifyListeners();
  }

  // ───────── Events ─────────

  List<ScheduleEvent> eventsOn(DateTime day) =>
      events.where((e) => sameDay(e.start, day)).toList()..sort((a, b) => a.start.compareTo(b.start));

  Future<void> saveEvent(ScheduleEvent e) async {
    final i = events.indexWhere((x) => x.id == e.id);
    if (i >= 0) {
      events[i] = e;
    } else {
      events.add(e);
    }
    await _db.put('events', e.id, e.toJson());
    if (settings.notifications && e.remindBefore != null) {
      await Notifier.instance.schedule('event-${e.id}', e.title,
          'Starts at ${fmtTime(e.start)}', e.start.subtract(Duration(minutes: e.remindBefore!)));
    } else {
      await Notifier.instance.cancel('event-${e.id}');
    }
    notifyListeners();
  }

  Future<void> deleteEvent(ScheduleEvent e) async {
    events.removeWhere((x) => x.id == e.id);
    await _db.remove('events', e.id);
    await Notifier.instance.cancel('event-${e.id}');
    notifyListeners();
  }

  // ───────── Ideas ─────────

  Future<void> saveIdea(Idea i) async {
    final idx = ideas.indexWhere((x) => x.id == i.id);
    if (idx >= 0) {
      ideas[idx] = i;
    } else {
      ideas.insert(0, i);
    }
    await _db.put('ideas', i.id, i.toJson());
    notifyListeners();
  }

  Future<void> deleteIdea(Idea i) async {
    ideas.removeWhere((x) => x.id == i.id);
    await _db.remove('ideas', i.id);
    notifyListeners();
  }

  // ───────── Journal ─────────

  JournalEntry? entryFor(DateTime day) {
    for (final j in journal) {
      if (sameDay(j.date, day)) return j;
    }
    return null;
  }

  Future<void> saveJournal(JournalEntry j) async {
    j.updatedAt = DateTime.now();
    final i = journal.indexWhere((x) => x.id == j.id);
    if (i >= 0) {
      journal[i] = j;
    } else {
      journal.add(j);
    }
    journal.sort((a, b) => b.date.compareTo(a.date));
    await _db.put('journal', j.id, j.toJson());
    notifyListeners();
  }

  Future<void> deleteJournal(JournalEntry j) async {
    journal.removeWhere((x) => x.id == j.id);
    await _db.remove('journal', j.id);
    notifyListeners();
  }

  // ───────── Focus ─────────

  Future<void> logFocus(FocusSession s) async {
    focus.add(s);
    await _db.put('focus', s.id, s.toJson());
    final t = taskById(s.taskId);
    if (t != null) {
      t.focusMinutes += s.minutes;
      await _db.put('tasks', t.id, t.toJson());
    }
    notifyListeners();
  }

  int focusMinutesOn(DateTime day) =>
      focus.where((f) => sameDay(f.start, day)).fold(0, (a, b) => a + b.minutes);

  /// Consecutive days (ending today or yesterday) with at least one completed task or focus session.
  int get streak {
    var d = today;
    bool active(DateTime x) => completedOn(x).isNotEmpty || focusMinutesOn(x) > 0;
    if (!active(d)) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (active(d)) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  // ───────── AI context ─────────

  String _taskLine(TaskItem t) {
    final p = projectById(t.projectId);
    final parts = <String>[
      '- [${t.isDone ? 'x' : (t.status == 'doing' ? '~' : ' ')}] ${t.title}',
      'P${t.priority}',
      if (t.due != null) 'due ${DateFormat('EEE d MMM${t.hasTime ? ' HH:mm' : ''}').format(t.due!)}',
      if (t.isOverdue) 'OVERDUE',
      if (p != null) 'project:${p.name}',
      if (t.estimateMin != null) '~${t.estimateMin}min',
      if (t.tags.isNotEmpty) t.tags.map((e) => '#$e').join(' '),
      if (t.subtasks.isNotEmpty) 'subtasks ${t.subtasks.where((s) => s.done).length}/${t.subtasks.length}',
      'id:${t.id.substring(0, 8)}',
    ];
    return parts.join(' · ');
  }

  String workContext({int maxTasks = 60}) {
    final now = DateTime.now();
    final b = StringBuffer();
    b.writeln('Now: ${DateFormat('EEEE d MMMM y, HH:mm').format(now)}');
    b.writeln('Work hours: ${settings.workStartHour}:00–${settings.workEndHour}:00');
    if (projects.isNotEmpty) {
      b.writeln('\nPROJECTS:');
      for (final p in projects) {
        b.writeln('- ${p.name} [${p.status}] progress ${(projectProgress(p.id) * 100).round()}%'
            '${p.deadline != null ? ' deadline ${DateFormat('d MMM').format(p.deadline!)}' : ''}'
            '${p.description.isNotEmpty ? ' — ${truncate(p.description, 120)}' : ''}');
      }
    }
    final open = openTasks;
    b.writeln('\nOPEN TASKS (${open.length}):');
    for (final t in open.take(maxTasks)) {
      b.writeln(_taskLine(t));
    }
    final todayEvents = eventsOn(now);
    if (todayEvents.isNotEmpty) {
      b.writeln('\nTODAY\'S SCHEDULE:');
      for (final e in todayEvents) {
        b.writeln('- ${fmtTime(e.start)}–${fmtTime(e.end)} ${e.title}');
      }
    }
    final doneToday = completedOn(now);
    b.writeln('\nCOMPLETED TODAY (${doneToday.length}): ${doneToday.map((t) => t.title).join('; ')}');
    b.writeln('Focus minutes today: ${focusMinutesOn(now)}');
    return b.toString();
  }

  // ───────── AI features ─────────

  static const _coachSystem =
      'You are a sharp, practical productivity coach for a software developer. Be concise, specific and actionable. '
      'Use short markdown sections and bullet points. Never invent tasks that are not in the data unless asked to suggest.';

  Future<String> generateDailyPlan() async {
    final ctx = workContext();
    final r = await ai.ask(
      '$ctx\n\nCreate my plan for the rest of today. Include:\n'
      '1. **Top 3 priorities** (why each matters)\n'
      '2. **Time-blocked schedule** from now until end of work hours, fitting around existing events, with focus blocks and breaks\n'
      '3. **Quick wins** (small tasks to batch)\n'
      '4. **Defer** — what can safely wait\n'
      'Account for overdue items first. Keep it under 250 words.',
      system: _coachSystem,
    );
    dailyPlan = r;
    dailyPlanDate = DateTime.now();
    await _db.put('meta_plan', 'plan', {'id': 'plan', 'text': r, 'date': dailyPlanDate!.toIso8601String()});
    notifyListeners();
    return r;
  }

  /// AI re-prioritizes open tasks and applies priorities.
  Future<int> aiPrioritize() async {
    final open = openTasks.take(80).toList();
    if (open.isEmpty) return 0;
    final list = open.map((t) => {
          'id': t.id,
          'title': t.title,
          'priority': t.priority,
          'due': t.due?.toIso8601String(),
          'project': projectById(t.projectId)?.name,
          'notes': truncate(t.notes, 200),
        });
    final res = await ai.askJson(
      'Today is ${DateFormat('EEEE d MMMM y').format(DateTime.now())}. Re-prioritize these developer tasks using urgency (due dates, overdue), '
      'impact and dependencies. Priority 1=urgent, 2=high, 3=normal, 4=low. Be realistic — at most ~20% may be P1.\n'
      'Tasks: ${list.toList()}',
      {
        'type': 'object',
        'properties': {
          'items': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'id': {'type': 'string'},
                'priority': {'type': 'integer'},
              },
              'required': ['id', 'priority'],
            }
          }
        },
        'required': ['items'],
      },
    );
    var changed = 0;
    for (final it in (res['items'] as List)) {
      final t = taskById(it['id']);
      final p = (it['priority'] as num).toInt().clamp(1, 4);
      if (t != null && t.priority != p) {
        t.priority = p;
        await _db.put('tasks', t.id, t.toJson());
        changed++;
      }
    }
    notifyListeners();
    return changed;
  }

  Future<List<String>> aiBreakdown(TaskItem t) async {
    final p = projectById(t.projectId);
    final res = await ai.askJson(
      'Break this developer task into 3-8 concrete, ordered subtasks (each under 12 words, starting with a verb).\n'
      'Task: ${t.title}\nNotes: ${t.notes}\n${p != null ? 'Project: ${p.name}\nProject context: ${truncate(p.context, 1500)}' : ''}',
      {
        'type': 'object',
        'properties': {
          'subtasks': {'type': 'array', 'items': {'type': 'string'}},
          'estimateMinutes': {'type': 'integer'},
        },
        'required': ['subtasks'],
      },
    );
    final subs = List<String>.from(res['subtasks'] ?? []);
    final est = res['estimateMinutes'];
    t.subtasks.addAll(subs.map((s) => SubTask(title: s)));
    if (t.estimateMin == null && est is num) t.estimateMin = est.toInt();
    await saveTask(t);
    return subs;
  }

  /// AI converts free-form text (e.g. meeting notes) into multiple tasks.
  Future<List<TaskItem>> aiExtractTasks(String text, {String? projectId}) async {
    final res = await ai.askJson(
      'Today is ${DateFormat('EEEE d MMMM y, HH:mm').format(DateTime.now())}. Extract actionable tasks from the text below. '
      'Use ISO 8601 local datetime for due when a date/time is mentioned (omit otherwise). priority 1-4 (1 urgent).\n\nTEXT:\n$text',
      {
        'type': 'object',
        'properties': {
          'tasks': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'title': {'type': 'string'},
                'notes': {'type': 'string'},
                'priority': {'type': 'integer'},
                'due': {'type': 'string'},
                'hasTime': {'type': 'boolean'},
                'tags': {'type': 'array', 'items': {'type': 'string'}},
              },
              'required': ['title'],
            }
          }
        },
        'required': ['tasks'],
      },
    );
    final out = <TaskItem>[];
    for (final m in (res['tasks'] as List)) {
      final due = m['due'] is String ? DateTime.tryParse(m['due']) : null;
      final t = TaskItem(
        title: m['title'] ?? '',
        notes: m['notes'] ?? '',
        priority: ((m['priority'] ?? 3) as num).toInt().clamp(1, 4),
        due: due,
        hasTime: due != null && (m['hasTime'] ?? false),
        tags: List<String>.from(m['tags'] ?? []).map((e) => e.toLowerCase()).toList(),
        projectId: projectId,
      );
      if (t.title.trim().isEmpty) continue;
      await saveTask(t);
      out.add(t);
    }
    return out;
  }

  Future<String> aiSummarizeDay(DateTime day) async {
    final done = completedOn(day);
    final j = entryFor(day);
    final evs = eventsOn(day);
    final prompt = StringBuffer()
      ..writeln('Date: ${fmtDate(day)}')
      ..writeln('Completed tasks: ${done.map((t) => '${t.title}${t.projectId != null ? ' (${projectById(t.projectId)?.name})' : ''}').join('; ')}')
      ..writeln('Focus minutes: ${focusMinutesOn(day)}')
      ..writeln('Events: ${evs.map((e) => e.title).join('; ')}');
    if (j != null) {
      prompt
        ..writeln('Journal: ${j.content}')
        ..writeln('Wins: ${j.wins}')
        ..writeln('Blockers: ${j.blockers}')
        ..writeln('Learned: ${j.learned}')
        ..writeln('Mood ${j.mood}/5, energy ${j.energy}/5');
    }
    prompt.writeln('\nWrite a crisp work summary for this day (stand-up style): **Done**, **In progress / blockers**, **Learned**, '
        'and one **Suggestion for tomorrow**. Max 150 words.');
    return ai.ask(prompt.toString(), system: _coachSystem);
  }

  Future<String> aiWeeklyReview() async {
    final b = StringBuffer();
    for (var i = 6; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      final done = completedOn(d);
      final j = entryFor(d);
      b.writeln('${DateFormat('EEE d MMM').format(d)}: ${done.length} done (${done.map((t) => t.title).join('; ')}), '
          'focus ${focusMinutesOn(d)}m${j != null ? ', mood ${j.mood}/5 energy ${j.energy}/5, blockers: ${j.blockers}, notes: ${truncate(j.content, 300)}' : ''}');
    }
    b.writeln('\nOpen tasks: ${openTasks.length}, overdue: ${overdueTasks.length}');
    return ai.ask(
      'My last 7 days:\n$b\nWrite a weekly review: **Highlights**, **Patterns** (productivity, focus, mood & energy, how I think and work), '
      '**Blockers to address**, **Focus for next week** (3 bullets). Be honest and specific. Max 250 words.',
      system: _coachSystem,
    );
  }

  Future<String> aiProjectSummary(Project p) async {
    final ts = tasksForProject(p.id);
    final ideasFor = ideas.where((i) => i.projectId == p.id);
    return ai.ask(
      'Project: ${p.name}\nStatus: ${p.status}\nDescription: ${p.description}\nContext: ${p.context}\n'
      '${p.deadline != null ? 'Deadline: ${fmtDate(p.deadline!)}\n' : ''}'
      'Tasks:\n${ts.map(_taskLine).join('\n')}\nIdeas: ${ideasFor.map((i) => i.title).join('; ')}\n\n'
      'Give a project status report: **Status**, **Progress**, **Risks**, **Next 3 actions**. Max 200 words.',
      system: _coachSystem,
    );
  }

  Future<String> aiExpandIdea(Idea i) async {
    final r = await ai.ask(
      'Idea: ${i.title}\n${i.body}\n\nExpand this idea for a developer: **Concept**, **Why it could matter**, '
      '**MVP scope** (bullets), **Tech approach**, **Risks / open questions**, **First 3 steps**. Max 250 words.',
      system: 'You are a thoughtful product and engineering partner.',
    );
    i.aiExpansion = r;
    await saveIdea(i);
    return r;
  }

  Future<String> aiJournalReflect(JournalEntry j) async {
    return ai.ask(
      'Journal for ${fmtDate(j.date)}:\n${j.content}\nWins: ${j.wins}\nBlockers: ${j.blockers}\nLearned: ${j.learned}\n'
      'Mood ${j.mood}/5, Energy ${j.energy}/5.\n\nReflect back briefly: what went well, what patterns you notice in how I think, '
      'one gentle suggestion. Max 120 words.',
      system: 'You are a supportive, insightful reflection partner. Be warm but concise.',
    );
  }
}
