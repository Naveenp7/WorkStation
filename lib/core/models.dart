import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v as String);
String? _iso(DateTime? d) => d?.toIso8601String();
List<String> _strList(dynamic v) => v == null ? <String>[] : List<String>.from(v as List);

// ───────────────────────────── WORK ─────────────────────────────

class SubTask {
  String id;
  String title;
  bool done;
  SubTask({String? id, required this.title, this.done = false}) : id = id ?? newId();
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};
  factory SubTask.fromJson(Map<String, dynamic> j) =>
      SubTask(id: j['id'], title: j['title'] ?? '', done: j['done'] ?? false);
}

class TaskItem {
  String id;
  String title;
  String notes;
  int priority; // 1 = urgent … 4 = low
  String status; // todo | doing | done
  DateTime? due;
  bool hasTime;
  DateTime? reminderAt;
  String? projectId;
  List<String> tags;
  List<SubTask> subtasks;
  String recurrence; // none | daily | weekdays | weekly | monthly
  int? estimateMin;
  int focusMinutes;
  DateTime createdAt;
  DateTime? completedAt;

  TaskItem({
    String? id,
    required this.title,
    this.notes = '',
    this.priority = 3,
    this.status = 'todo',
    this.due,
    this.hasTime = false,
    this.reminderAt,
    this.projectId,
    List<String>? tags,
    List<SubTask>? subtasks,
    this.recurrence = 'none',
    this.estimateMin,
    this.focusMinutes = 0,
    DateTime? createdAt,
    this.completedAt,
  })  : id = id ?? newId(),
        tags = tags ?? [],
        subtasks = subtasks ?? [],
        createdAt = createdAt ?? DateTime.now();

  bool get isDone => status == 'done';

  bool get isOverdue {
    if (isDone || due == null) return false;
    final now = DateTime.now();
    if (hasTime) return due!.isBefore(now);
    final today = DateTime(now.year, now.month, now.day);
    return due!.isBefore(today);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'priority': priority,
        'status': status,
        'due': _iso(due),
        'hasTime': hasTime,
        'reminderAt': _iso(reminderAt),
        'projectId': projectId,
        'tags': tags,
        'subtasks': subtasks.map((s) => s.toJson()).toList(),
        'recurrence': recurrence,
        'estimateMin': estimateMin,
        'focusMinutes': focusMinutes,
        'createdAt': _iso(createdAt),
        'completedAt': _iso(completedAt),
      };

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: j['id'],
        title: j['title'] ?? '',
        notes: j['notes'] ?? '',
        priority: j['priority'] ?? 3,
        status: j['status'] ?? 'todo',
        due: _dt(j['due']),
        hasTime: j['hasTime'] ?? false,
        reminderAt: _dt(j['reminderAt']),
        projectId: j['projectId'],
        tags: _strList(j['tags']),
        subtasks: ((j['subtasks'] as List?) ?? [])
            .map((e) => SubTask.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        recurrence: j['recurrence'] ?? 'none',
        estimateMin: j['estimateMin'],
        focusMinutes: j['focusMinutes'] ?? 0,
        createdAt: _dt(j['createdAt']),
        completedAt: _dt(j['completedAt']),
      );
}

class Project {
  String id;
  String name;
  String description;
  int color;
  String status; // active | paused | completed
  String context; // long-lived AI context: stack, goals, decisions
  String link;
  DateTime? deadline;
  DateTime createdAt;

  Project({
    String? id,
    required this.name,
    this.description = '',
    this.color = 0xFF5B5BD6,
    this.status = 'active',
    this.context = '',
    this.link = '',
    this.deadline,
    DateTime? createdAt,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'color': color,
        'status': status,
        'context': context,
        'link': link,
        'deadline': _iso(deadline),
        'createdAt': _iso(createdAt),
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'],
        name: j['name'] ?? '',
        description: j['description'] ?? '',
        color: j['color'] ?? 0xFF5B5BD6,
        status: j['status'] ?? 'active',
        context: j['context'] ?? '',
        link: j['link'] ?? '',
        deadline: _dt(j['deadline']),
        createdAt: _dt(j['createdAt']),
      );
}

class ScheduleEvent {
  String id;
  String title;
  DateTime start;
  DateTime end;
  String notes;
  String? projectId;
  int? remindBefore; // minutes
  ScheduleEvent({
    String? id,
    required this.title,
    required this.start,
    required this.end,
    this.notes = '',
    this.projectId,
    this.remindBefore,
  }) : id = id ?? newId();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'start': _iso(start),
        'end': _iso(end),
        'notes': notes,
        'projectId': projectId,
        'remindBefore': remindBefore,
      };

  factory ScheduleEvent.fromJson(Map<String, dynamic> j) => ScheduleEvent(
        id: j['id'],
        title: j['title'] ?? '',
        start: _dt(j['start']) ?? DateTime.now(),
        end: _dt(j['end']) ?? DateTime.now(),
        notes: j['notes'] ?? '',
        projectId: j['projectId'],
        remindBefore: j['remindBefore'],
      );
}

class Idea {
  String id;
  String title;
  String body;
  List<String> tags;
  String status; // spark | exploring | building | shelved
  String? projectId;
  String aiExpansion;
  DateTime createdAt;
  Idea({
    String? id,
    required this.title,
    this.body = '',
    List<String>? tags,
    this.status = 'spark',
    this.projectId,
    this.aiExpansion = '',
    DateTime? createdAt,
  })  : id = id ?? newId(),
        tags = tags ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'tags': tags,
        'status': status,
        'projectId': projectId,
        'aiExpansion': aiExpansion,
        'createdAt': _iso(createdAt),
      };

  factory Idea.fromJson(Map<String, dynamic> j) => Idea(
        id: j['id'],
        title: j['title'] ?? '',
        body: j['body'] ?? '',
        tags: _strList(j['tags']),
        status: j['status'] ?? 'spark',
        projectId: j['projectId'],
        aiExpansion: j['aiExpansion'] ?? '',
        createdAt: _dt(j['createdAt']),
      );
}

class JournalEntry {
  String id;
  DateTime date;
  String content;
  String wins;
  String blockers;
  String learned;
  int mood; // 1..5
  int energy; // 1..5
  String aiSummary;
  String? projectId;
  DateTime updatedAt;
  JournalEntry({
    String? id,
    required this.date,
    this.content = '',
    this.wins = '',
    this.blockers = '',
    this.learned = '',
    this.mood = 3,
    this.energy = 3,
    this.aiSummary = '',
    this.projectId,
    DateTime? updatedAt,
  })  : id = id ?? newId(),
        updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': _iso(date),
        'content': content,
        'wins': wins,
        'blockers': blockers,
        'learned': learned,
        'mood': mood,
        'energy': energy,
        'aiSummary': aiSummary,
        'projectId': projectId,
        'updatedAt': _iso(updatedAt),
      };

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        id: j['id'],
        date: _dt(j['date']) ?? DateTime.now(),
        content: j['content'] ?? '',
        wins: j['wins'] ?? '',
        blockers: j['blockers'] ?? '',
        learned: j['learned'] ?? '',
        mood: j['mood'] ?? 3,
        energy: j['energy'] ?? 3,
        aiSummary: j['aiSummary'] ?? '',
        projectId: j['projectId'],
        updatedAt: _dt(j['updatedAt']),
      );
}

class FocusSession {
  String id;
  String? taskId;
  String label;
  DateTime start;
  int minutes;
  FocusSession({String? id, this.taskId, this.label = '', required this.start, required this.minutes})
      : id = id ?? newId();
  Map<String, dynamic> toJson() =>
      {'id': id, 'taskId': taskId, 'label': label, 'start': _iso(start), 'minutes': minutes};
  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        id: j['id'],
        taskId: j['taskId'],
        label: j['label'] ?? '',
        start: _dt(j['start']) ?? DateTime.now(),
        minutes: j['minutes'] ?? 0,
      );
}

// ───────────────────────────── BRAIN ─────────────────────────────

class BrainItem {
  String id;
  String type; // note | voice | image | link | pdf | file | code | research
  String title;
  String content;
  String url;
  String? filePath;
  String? mimeType;
  String language;
  List<String> tags;
  String collection;
  bool pinned;
  String aiSummary;
  String extracted; // transcript / OCR / extracted page text
  String aiStatus; // none | processing | done | error
  String? projectId;
  DateTime createdAt;
  DateTime updatedAt;

  BrainItem({
    String? id,
    required this.type,
    this.title = '',
    this.content = '',
    this.url = '',
    this.filePath,
    this.mimeType,
    this.language = '',
    List<String>? tags,
    this.collection = '',
    this.pinned = false,
    this.aiSummary = '',
    this.extracted = '',
    this.aiStatus = 'none',
    this.projectId,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? newId(),
        tags = tags ?? [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    if (content.trim().isNotEmpty) {
      final first = content.trim().split('\n').first;
      return first.length > 60 ? '${first.substring(0, 60)}…' : first;
    }
    if (url.isNotEmpty) return url;
    return 'Untitled ${type}';
  }

  /// Text used for local search and AI retrieval.
  String get searchableText =>
      [title, content, url, aiSummary, extracted, tags.join(' '), collection, language].join('\n');

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'content': content,
        'url': url,
        'filePath': filePath,
        'mimeType': mimeType,
        'language': language,
        'tags': tags,
        'collection': collection,
        'pinned': pinned,
        'aiSummary': aiSummary,
        'extracted': extracted,
        'aiStatus': aiStatus,
        'projectId': projectId,
        'createdAt': _iso(createdAt),
        'updatedAt': _iso(updatedAt),
      };

  factory BrainItem.fromJson(Map<String, dynamic> j) => BrainItem(
        id: j['id'],
        type: j['type'] ?? 'note',
        title: j['title'] ?? '',
        content: j['content'] ?? '',
        url: j['url'] ?? '',
        filePath: j['filePath'],
        mimeType: j['mimeType'],
        language: j['language'] ?? '',
        tags: _strList(j['tags']),
        collection: j['collection'] ?? '',
        pinned: j['pinned'] ?? false,
        aiSummary: j['aiSummary'] ?? '',
        extracted: j['extracted'] ?? '',
        aiStatus: j['aiStatus'] ?? 'none',
        projectId: j['projectId'],
        createdAt: _dt(j['createdAt']),
        updatedAt: _dt(j['updatedAt']),
      );
}

// ───────────────────────────── OPS ─────────────────────────────

class Device {
  String id;
  String name;
  String host;
  int port;
  String token;
  DateTime? lastSeen;
  Device({String? id, required this.name, required this.host, this.port = 47800, required this.token, this.lastSeen})
      : id = id ?? newId();
  String get baseUrl => 'http://$host:$port';
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'host': host, 'port': port, 'token': token, 'lastSeen': _iso(lastSeen)};
  factory Device.fromJson(Map<String, dynamic> j) => Device(
        id: j['id'],
        name: j['name'] ?? 'Desktop',
        host: j['host'] ?? '',
        port: j['port'] ?? 47800,
        token: j['token'] ?? '',
        lastSeen: _dt(j['lastSeen']),
      );
}

class CommandSnippet {
  String id;
  String name;
  String command;
  String cwd;
  CommandSnippet({String? id, required this.name, required this.command, this.cwd = ''}) : id = id ?? newId();
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'command': command, 'cwd': cwd};
  factory CommandSnippet.fromJson(Map<String, dynamic> j) =>
      CommandSnippet(id: j['id'], name: j['name'] ?? '', command: j['command'] ?? '', cwd: j['cwd'] ?? '');
}

// ───────────────────────────── ASSISTANT ─────────────────────────────

class ChatMessage {
  String role; // user | model
  String text;
  List<String> actions; // human readable log of tool calls made
  DateTime at;
  bool error;
  ChatMessage({required this.role, required this.text, List<String>? actions, DateTime? at, this.error = false})
      : actions = actions ?? [],
        at = at ?? DateTime.now();
  Map<String, dynamic> toJson() =>
      {'role': role, 'text': text, 'actions': actions, 'at': _iso(at), 'error': error};
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role'] ?? 'user',
        text: j['text'] ?? '',
        actions: _strList(j['actions']),
        at: _dt(j['at']),
        error: j['error'] ?? false,
      );
}

class Conversation {
  String id;
  String title;
  List<ChatMessage> messages;
  DateTime updatedAt;
  Conversation({String? id, this.title = 'New chat', List<ChatMessage>? messages, DateTime? updatedAt})
      : id = id ?? newId(),
        messages = messages ?? [],
        updatedAt = updatedAt ?? DateTime.now();
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'messages': messages.map((m) => m.toJson()).toList(),
        'updatedAt': _iso(updatedAt),
      };
  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'],
        title: j['title'] ?? 'Chat',
        messages: ((j['messages'] as List?) ?? [])
            .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        updatedAt: _dt(j['updatedAt']),
      );
}
