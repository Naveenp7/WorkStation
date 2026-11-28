import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/db.dart';
import '../core/gemini.dart';
import '../core/models.dart';
import '../core/settings.dart';
import '../core/utils.dart';
import 'brain_store.dart';
import 'ops_store.dart';
import 'work_store.dart';

/// The central assistant. It can read and act on Work, BrainVault and
/// PocketOps through Gemini function calling.
class ChatStore extends ChangeNotifier {
  final GeminiService ai;
  final SettingsStore settings;
  final WorkStore work;
  final BrainStore brain;
  final OpsStore ops;
  ChatStore(this.ai, this.settings, this.work, this.brain, this.ops);

  final _db = LocalDb.instance;
  List<Conversation> conversations = [];
  String? currentId;
  bool busy = false;
  String status = '';

  /// UI hook used to confirm anything that changes the desktop.
  Future<bool> Function(String title, String detail)? confirm;

  Conversation? get current {
    for (final c in conversations) {
      if (c.id == currentId) return c;
    }
    return null;
  }

  Future<void> load() async {
    conversations = (await _db.all('chats')).map(Conversation.fromJson).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
  }

  void newChat() {
    currentId = null;
    notifyListeners();
  }

  void open(Conversation c) {
    currentId = c.id;
    notifyListeners();
  }

  Future<void> deleteChat(Conversation c) async {
    conversations.remove(c);
    await _db.remove('chats', c.id);
    if (currentId == c.id) currentId = null;
    notifyListeners();
  }

  Future<void> clearAll() async {
    for (final c in conversations) {
      await _db.remove('chats', c.id);
    }
    conversations.clear();
    currentId = null;
    notifyListeners();
  }

  Future<void> _persist(Conversation c) async {
    c.updatedAt = DateTime.now();
    conversations.remove(c);
    conversations.insert(0, c);
    await _db.put('chats', c.id, c.toJson());
  }

  Future<void> send(String text) async {
    if (text.trim().isEmpty || busy) return;
    var c = current;
    if (c == null) {
      c = Conversation(title: truncate(text.trim().replaceAll('\n', ' '), 48));
      conversations.insert(0, c);
      currentId = c.id;
    }
    c.messages.add(ChatMessage(role: 'user', text: text.trim()));
    busy = true;
    status = 'Thinking…';
    notifyListeners();
    await _persist(c);

    final actions = <String>[];
    try {
      final history = <Map<String, dynamic>>[];
      final prior = c.messages.where((m) => !m.error).toList();
      var start = prior.length > 21 ? prior.length - 21 : 0;
      while (start < prior.length - 1 && prior[start].role != 'user') {
        start++;
      }
      for (final m in prior.sublist(start)) {
        history.add({
          'role': m.role,
          'parts': [
            {'text': m.text}
          ]
        });
      }
      var reply = '';
      for (var step = 0; step < 8; step++) {
        final r = await ai.generate(contents: history, system: _systemPrompt(), functions: _tools, temperature: 0.5);
        if (r.calls.isEmpty) {
          reply = r.text;
          break;
        }
        history.add(r.rawContent);
        final responses = <Map<String, dynamic>>[];
        for (final call in r.calls) {
          status = _statusFor(call.name);
          notifyListeners();
          Map<String, dynamic> result;
          try {
            result = await _execute(call.name, call.args, actions);
          } catch (e) {
            result = {'error': e.toString()};
          }
          responses.add({
            'functionResponse': {'name': call.name, 'response': result, if (call.id != null) 'id': call.id}
          });
        }
        history.add({'role': 'user', 'parts': responses});
        if (step == 7) reply = r.text.isNotEmpty ? r.text : 'Done.';
      }
      if (reply.trim().isEmpty) reply = actions.isNotEmpty ? 'Done ✅' : 'I could not produce an answer. Please rephrase.';
      c.messages.add(ChatMessage(role: 'model', text: reply, actions: actions));
    } catch (e) {
      c.messages.add(ChatMessage(role: 'model', text: e.toString(), actions: actions, error: true));
    } finally {
      busy = false;
      status = '';
      await _persist(c);
      notifyListeners();
    }
  }

  String _statusFor(String name) => switch (name) {
        'list_tasks' => 'Checking your tasks…',
        'create_task' => 'Creating task…',
        'update_task' || 'complete_task' => 'Updating task…',
        'search_brain' => 'Searching your BrainVault…',
        'save_to_brain' => 'Saving to BrainVault…',
        'get_desktop_status' => 'Checking your desktop…',
        'run_desktop_command' => 'Running on desktop…',
        'list_dev_servers' || 'control_dev_server' => 'Working with dev servers…',
        'create_event' || 'list_schedule' => 'Checking schedule…',
        _ => 'Working…',
      };

  String _systemPrompt() {
    final now = DateTime.now();
    final name = settings.userName.isNotEmpty ? settings.userName : 'the user';
    return '''
You are "Workstation", the personal AI assistant of $name, a software developer. You run inside a local-first mobile app
with three modules: WORK (tasks, projects, schedule, journal, ideas, focus), BRAINVAULT (personal knowledge base)
and POCKETOPS (live monitoring/control of their Windows desktop).

Current local time: ${DateFormat('EEEE d MMMM y, HH:mm').format(now)} (timezone offset ${now.timeZoneOffset.inHours}h).
Desktop: ${ops.active == null ? 'none paired' : '${ops.active!.name} is ${ops.online ? 'ONLINE' : 'offline'}'}.
BrainVault items: ${brain.items.length}.

Rules:
- Use the tools to read or change data. Never claim you created/changed something unless a tool succeeded.
- When the user mentions a date/time, convert it to ISO 8601 local time (e.g. 2026-03-14T17:00:00).
- For questions about their saved knowledge, call search_brain first and cite item titles.
- For desktop questions call get_desktop_status. Only run desktop commands when the user explicitly asks.
- Be concise, warm and practical. Use markdown (short headers, bullets). No filler.

Snapshot of work data:
${work.workContext(maxTasks: 40)}
''';
  }

  // ───────────────────────── tools ─────────────────────────

  static final List<Map<String, dynamic>> _tools = [
    {
      'name': 'list_tasks',
      'description': 'List tasks with a filter.',
      'parameters': {
        'type': 'object',
        'properties': {
          'filter': {
            'type': 'string',
            'enum': ['today', 'overdue', 'upcoming', 'open', 'inbox', 'done_today', 'done_week', 'all'],
          },
          'project': {'type': 'string', 'description': 'project name (optional)'},
        },
        'required': ['filter'],
      },
    },
    {
      'name': 'create_task',
      'description': 'Create a new task.',
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'notes': {'type': 'string'},
          'due': {'type': 'string', 'description': 'ISO 8601 local datetime or date'},
          'has_time': {'type': 'boolean', 'description': 'true if a specific time was given'},
          'priority': {'type': 'integer', 'description': '1 urgent, 2 high, 3 normal, 4 low'},
          'project': {'type': 'string', 'description': 'existing project name'},
          'tags': {'type': 'array', 'items': {'type': 'string'}},
          'remind_minutes_before': {'type': 'integer'},
          'recurrence': {'type': 'string', 'enum': ['none', 'daily', 'weekdays', 'weekly', 'monthly']},
          'subtasks': {'type': 'array', 'items': {'type': 'string'}},
        },
        'required': ['title'],
      },
    },
    {
      'name': 'update_task',
      'description': 'Update an existing task, found by id prefix or title text.',
      'parameters': {
        'type': 'object',
        'properties': {
          'task': {'type': 'string', 'description': 'task id prefix or part of the title'},
          'title': {'type': 'string'},
          'notes': {'type': 'string'},
          'due': {'type': 'string'},
          'has_time': {'type': 'boolean'},
          'priority': {'type': 'integer'},
          'status': {'type': 'string', 'enum': ['todo', 'doing', 'done']},
        },
        'required': ['task'],
      },
    },
    {
      'name': 'complete_task',
      'description': 'Mark a task done.',
      'parameters': {
        'type': 'object',
        'properties': {
          'task': {'type': 'string', 'description': 'task id prefix or part of the title'},
        },
        'required': ['task'],
      },
    },
    {
      'name': 'create_project',
      'description': 'Create a project.',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'description': {'type': 'string'},
          'context': {'type': 'string', 'description': 'tech stack, goals, constraints'},
        },
        'required': ['name'],
      },
    },
    {
      'name': 'list_schedule',
      'description': 'Get events and timed tasks for a date.',
      'parameters': {
        'type': 'object',
        'properties': {
          'date': {'type': 'string', 'description': 'ISO date'},
        },
        'required': ['date'],
      },
    },
    {
      'name': 'create_event',
      'description': 'Add a time block / meeting to the schedule.',
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'start': {'type': 'string', 'description': 'ISO 8601 local datetime'},
          'end': {'type': 'string', 'description': 'ISO 8601 local datetime'},
          'notes': {'type': 'string'},
          'remind_minutes_before': {'type': 'integer'},
        },
        'required': ['title', 'start', 'end'],
      },
    },
    {
      'name': 'add_journal',
      'description': 'Append to today\'s work journal.',
      'parameters': {
        'type': 'object',
        'properties': {
          'content': {'type': 'string'},
          'wins': {'type': 'string'},
          'blockers': {'type': 'string'},
          'learned': {'type': 'string'},
          'mood': {'type': 'integer', 'description': '1-5'},
          'energy': {'type': 'integer', 'description': '1-5'},
        },
      },
    },
    {
      'name': 'create_idea',
      'description': 'Capture an idea.',
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'body': {'type': 'string'},
          'tags': {'type': 'array', 'items': {'type': 'string'}},
        },
        'required': ['title'],
      },
    },
    {
      'name': 'get_productivity_stats',
      'description': 'Completed tasks, focus minutes, mood and energy per day.',
      'parameters': {
        'type': 'object',
        'properties': {
          'days': {'type': 'integer'},
        },
        'required': ['days'],
      },
    },
    {
      'name': 'search_brain',
      'description': 'Search the BrainVault knowledge base (notes, voice transcripts, screenshots, links, PDFs, code).',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
        },
        'required': ['query'],
      },
    },
    {
      'name': 'save_to_brain',
      'description': 'Save a note, code snippet or research to BrainVault.',
      'parameters': {
        'type': 'object',
        'properties': {
          'type': {'type': 'string', 'enum': ['note', 'code', 'research']},
          'title': {'type': 'string'},
          'content': {'type': 'string'},
          'language': {'type': 'string'},
          'tags': {'type': 'array', 'items': {'type': 'string'}},
        },
        'required': ['type', 'title', 'content'],
      },
    },
    {
      'name': 'get_desktop_status',
      'description': 'Live CPU, RAM, GPU, disk, network and top processes of the paired desktop.',
      'parameters': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'list_dev_servers',
      'description': 'Managed dev servers and listening ports on the desktop.',
      'parameters': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'control_dev_server',
      'description': 'Start, stop or restart a managed dev server by name.',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'action': {'type': 'string', 'enum': ['start', 'stop', 'restart']},
        },
        'required': ['name', 'action'],
      },
    },
    {
      'name': 'run_desktop_command',
      'description': 'Run a PowerShell command on the desktop (the user must confirm). Use only when explicitly asked.',
      'parameters': {
        'type': 'object',
        'properties': {
          'command': {'type': 'string'},
          'cwd': {'type': 'string'},
        },
        'required': ['command'],
      },
    },
  ];

  TaskItem? _findTask(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final t in work.tasks) {
      if (t.id.startsWith(s)) return t;
    }
    final open = work.tasks.where((t) => !t.isDone);
    for (final t in open) {
      if (t.title.toLowerCase() == s) return t;
    }
    for (final t in open) {
      if (t.title.toLowerCase().contains(s)) return t;
    }
    for (final t in work.tasks) {
      if (t.title.toLowerCase().contains(s)) return t;
    }
    return null;
  }

  Project? _findProject(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final s = name.toLowerCase();
    for (final p in work.projects) {
      if (p.name.toLowerCase() == s) return p;
    }
    for (final p in work.projects) {
      if (p.name.toLowerCase().contains(s) || s.contains(p.name.toLowerCase())) return p;
    }
    return null;
  }

  Map<String, dynamic> _taskJson(TaskItem t) => {
        'id': t.id.substring(0, 8),
        'title': t.title,
        'status': t.status,
        'priority': t.priority,
        if (t.due != null) 'due': t.due!.toIso8601String(),
        if (t.projectId != null) 'project': work.projectById(t.projectId)?.name,
        if (t.tags.isNotEmpty) 'tags': t.tags,
        if (t.notes.isNotEmpty) 'notes': truncate(t.notes, 200),
        if (t.subtasks.isNotEmpty) 'subtasks': t.subtasks.map((s) => '${s.done ? '[x]' : '[ ]'} ${s.title}').toList(),
      };

  Future<Map<String, dynamic>> _execute(String name, Map<String, dynamic> a, List<String> log) async {
    switch (name) {
      case 'list_tasks':
        final p = _findProject(a['project']);
        List<TaskItem> list = switch (a['filter']) {
          'today' => work.todayTasks,
          'overdue' => work.overdueTasks,
          'upcoming' => work.upcomingTasks,
          'inbox' => work.inboxTasks,
          'done_today' => work.completedOn(DateTime.now()),
          'done_week' => work.doneTasks.where((t) => t.completedAt != null && DateTime.now().difference(t.completedAt!).inDays < 7).toList(),
          'all' => work.tasks,
          _ => work.openTasks,
        };
        if (p != null) list = list.where((t) => t.projectId == p.id).toList();
        return {'count': list.length, 'tasks': list.take(50).map(_taskJson).toList()};

      case 'create_task':
        final due = a['due'] is String ? DateTime.tryParse(a['due']) : null;
        final hasTime = due != null && (a['has_time'] ?? (due.hour != 0 || due.minute != 0));
        final p = _findProject(a['project']);
        final remind = a['remind_minutes_before'];
        final t = TaskItem(
          title: a['title'] ?? 'Untitled',
          notes: a['notes'] ?? '',
          due: due,
          hasTime: hasTime == true,
          priority: ((a['priority'] ?? 3) as num).toInt().clamp(1, 4),
          projectId: p?.id,
          tags: List<String>.from(a['tags'] ?? []).map((e) => e.toLowerCase()).toList(),
          recurrence: a['recurrence'] ?? 'none',
          subtasks: List<String>.from(a['subtasks'] ?? []).map((s) => SubTask(title: s)).toList(),
          reminderAt: due != null && hasTime == true
              ? due.subtract(Duration(minutes: remind is num ? remind.toInt() : 10))
              : null,
        );
        await work.saveTask(t);
        log.add('Created task "${t.title}"');
        return {'ok': true, 'task': _taskJson(t)};

      case 'update_task':
        final t = _findTask(a['task'] ?? '');
        if (t == null) return {'error': 'Task not found'};
        if (a['title'] is String) t.title = a['title'];
        if (a['notes'] is String) t.notes = a['notes'];
        if (a['due'] is String) {
          t.due = DateTime.tryParse(a['due']);
          t.hasTime = a['has_time'] ?? (t.due != null && (t.due!.hour != 0 || t.due!.minute != 0));
          if (t.reminderAt != null && t.due != null && t.hasTime) t.reminderAt = t.due!.subtract(const Duration(minutes: 10));
        }
        if (a['priority'] is num) t.priority = (a['priority'] as num).toInt().clamp(1, 4);
        if (a['status'] is String) {
          await work.setStatus(t, a['status']);
        } else {
          await work.saveTask(t);
        }
        log.add('Updated task "${t.title}"');
        return {'ok': true, 'task': _taskJson(t)};

      case 'complete_task':
        final t = _findTask(a['task'] ?? '');
        if (t == null) return {'error': 'Task not found'};
        if (!t.isDone) await work.toggleDone(t);
        log.add('Completed "${t.title}"');
        return {'ok': true, 'task': _taskJson(t)};

      case 'create_project':
        final used = work.projects.map((p) => p.color).toSet();
        final color = const [0xFF4F46E5, 0xFF0EA5E9, 0xFF10B981, 0xFFF59E0B, 0xFFEF4444, 0xFF8B5CF6, 0xFFEC4899, 0xFF14B8A6]
            .firstWhere((c) => !used.contains(c), orElse: () => 0xFF4F46E5);
        final p = Project(name: a['name'], description: a['description'] ?? '', context: a['context'] ?? '', color: color);
        await work.saveProject(p);
        log.add('Created project "${p.name}"');
        return {'ok': true, 'project': p.name};

      case 'list_schedule':
        final d = DateTime.tryParse(a['date'] ?? '') ?? DateTime.now();
        final evs = work.eventsOn(d);
        final timed = work.tasks.where((t) => t.due != null && sameDay(t.due!, d)).toList();
        return {
          'date': DateFormat('EEEE d MMM y').format(d),
          'events': evs.map((e) => {'title': e.title, 'start': fmtTime(e.start), 'end': fmtTime(e.end)}).toList(),
          'tasks_due': timed.map(_taskJson).toList(),
        };

      case 'create_event':
        final s = DateTime.tryParse(a['start'] ?? '');
        var e = DateTime.tryParse(a['end'] ?? '');
        if (s == null) return {'error': 'Invalid start time'};
        if (e == null || !e.isAfter(s)) e = s.add(const Duration(hours: 1));
        final ev = ScheduleEvent(
            title: a['title'], start: s, end: e, notes: a['notes'] ?? '',
            remindBefore: (a['remind_minutes_before'] as num?)?.toInt() ?? 10);
        await work.saveEvent(ev);
        log.add('Scheduled "${ev.title}" ${fmtDayTime(s)}');
        return {'ok': true};

      case 'add_journal':
        final now = DateTime.now();
        final j = work.entryFor(now) ?? JournalEntry(date: dateOnly(now));
        String join(String old, dynamic add) =>
            add is String && add.trim().isNotEmpty ? (old.isEmpty ? add.trim() : '$old\n${add.trim()}') : old;
        j.content = join(j.content, a['content']);
        j.wins = join(j.wins, a['wins']);
        j.blockers = join(j.blockers, a['blockers']);
        j.learned = join(j.learned, a['learned']);
        if (a['mood'] is num) j.mood = (a['mood'] as num).toInt().clamp(1, 5);
        if (a['energy'] is num) j.energy = (a['energy'] as num).toInt().clamp(1, 5);
        await work.saveJournal(j);
        log.add('Updated today\'s journal');
        return {'ok': true};

      case 'create_idea':
        final i = Idea(title: a['title'], body: a['body'] ?? '', tags: List<String>.from(a['tags'] ?? []));
        await work.saveIdea(i);
        log.add('Captured idea "${i.title}"');
        return {'ok': true};

      case 'get_productivity_stats':
        final days = ((a['days'] ?? 7) as num).toInt().clamp(1, 60);
        final out = [];
        for (var k = days - 1; k >= 0; k--) {
          final d = today.subtract(Duration(days: k));
          final j = work.entryFor(d);
          out.add({
            'date': DateFormat('EEE d MMM').format(d),
            'completed': work.completedOn(d).length,
            'focus_minutes': work.focusMinutesOn(d),
            if (j != null) 'mood': j.mood,
            if (j != null) 'energy': j.energy,
          });
        }
        return {'days': out, 'open': work.openTasks.length, 'overdue': work.overdueTasks.length, 'streak': work.streak};

      case 'search_brain':
        final res = brain.search(a['query'] ?? '').take(8);
        return {
          'results': res
              .map((i) => {
                    'title': i.displayTitle,
                    'type': i.type,
                    'saved': fmtDate(i.createdAt),
                    'tags': i.tags,
                    if (i.url.isNotEmpty) 'url': i.url,
                    'summary': truncate(i.aiSummary, 500),
                    'content': truncate(i.content.isNotEmpty ? i.content : i.extracted, 1500),
                  })
              .toList()
        };

      case 'save_to_brain':
        final item = BrainItem(
          type: a['type'] ?? 'note',
          title: a['title'] ?? '',
          content: a['content'] ?? '',
          language: a['language'] ?? '',
          tags: List<String>.from(a['tags'] ?? []).map((e) => e.toLowerCase()).toList(),
        );
        await brain.add(item);
        log.add('Saved "${item.title}" to BrainVault');
        return {'ok': true};

      case 'get_desktop_status':
        if (ops.active == null) return {'error': 'No desktop paired. Pair one in the Ops tab.'};
        await ops.refreshNow();
        if (!ops.online) return {'error': 'Desktop is offline: ${ops.lastError ?? 'agent not reachable'}'};
        List<Map<String, dynamic>>? procs;
        try {
          procs = await ops.processes(limit: 12);
        } catch (_) {}
        return {'status': ops.statusSummary(procs: procs)};

      case 'list_dev_servers':
        if (!ops.online) return {'error': 'Desktop is not connected'};
        final servers = await ops.servers();
        final ports = await ops.ports();
        return {
          'managed_servers': servers
              .map((s) => {'name': s['name'], 'running': s['running'], 'port': s['port'], 'listening': s['listening'], 'health': s['health']})
              .toList(),
          'listening_dev_ports': ports.where((p) => p['dev'] == true).map((p) => '${p['port']} ${p['process']} ${p['kind']}').toList(),
        };

      case 'control_dev_server':
        if (!ops.online) return {'error': 'Desktop is not connected'};
        final servers = await ops.servers();
        final n = (a['name'] ?? '').toString().toLowerCase();
        final match = servers.where((s) => s['name'].toString().toLowerCase().contains(n)).toList();
        if (match.isEmpty) return {'error': 'No managed server named "$n"'};
        final ok = await (confirm?.call('${a['action']} ${match.first['name']}?', 'This will ${a['action']} the dev server on your desktop.') ??
            Future.value(false));
        if (!ok) return {'error': 'User cancelled'};
        final msg = await ops.serverAction(match.first['id'], a['action']);
        log.add(msg);
        return {'ok': true, 'message': msg};

      case 'run_desktop_command':
        if (!ops.online) return {'error': 'Desktop is not connected'};
        final cmd = (a['command'] ?? '').toString();
        final ok = await (confirm?.call('Run on desktop?', cmd) ?? Future.value(false));
        if (!ok) return {'error': 'User declined to run the command'};
        final r = await ops.exec(cmd, cwd: a['cwd']);
        log.add('Ran: ${truncate(cmd, 60)}');
        return {'exit_code': r['code'], 'stdout': truncate(r['stdout'] ?? '', 4000), 'stderr': truncate(r['stderr'] ?? '', 2000)};
    }
    return {'error': 'Unknown tool $name'};
  }
}
