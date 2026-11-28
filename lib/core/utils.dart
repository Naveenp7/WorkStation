import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'mascot.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
DateTime get today => dateOnly(DateTime.now());

String fmtDay(DateTime d) {
  final t = today;
  final x = dateOnly(d);
  final diff = x.difference(t).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (diff > 1 && diff < 7) return DateFormat('EEEE').format(d);
  if (d.year == t.year) return DateFormat('d MMM').format(d);
  return DateFormat('d MMM y').format(d);
}

String fmtTime(DateTime d) => DateFormat('h:mm a').format(d);
String fmtDayTime(DateTime d, {bool withTime = true}) => withTime ? '${fmtDay(d)}, ${fmtTime(d)}' : fmtDay(d);
String fmtFull(DateTime d) => DateFormat('EEE, d MMM y · h:mm a').format(d);
String fmtDate(DateTime d) => DateFormat('EEE, d MMM y').format(d);

String timeAgo(DateTime d) {
  final s = DateTime.now().difference(d);
  if (s.inSeconds < 60) return 'just now';
  if (s.inMinutes < 60) return '${s.inMinutes}m ago';
  if (s.inHours < 24) return '${s.inHours}h ago';
  if (s.inDays < 7) return '${s.inDays}d ago';
  return fmtDay(d);
}

String fmtBytes(num bytes, {int digits = 1}) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  final i = min((log(bytes) / log(1024)).floor(), units.length - 1);
  return '${(bytes / pow(1024, i)).toStringAsFixed(i == 0 ? 0 : digits)} ${units[i]}';
}

String fmtRate(num bytesPerSec) => '${fmtBytes(bytesPerSec)}/s';

String fmtDuration(int seconds) {
  final d = seconds ~/ 86400;
  final h = (seconds % 86400) ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (d > 0) return '${d}d ${h}h';
  if (h > 0) return '${h}h ${m}m';
  return '${m}m';
}

String fmtMinutes(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(
    padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
    content: Row(children: [
      Mascot(mood: error ? Mood.sad : Mood.happy, size: 40),
      const SizedBox(width: 8),
      Expanded(child: Text(msg, style: error ? const TextStyle(color: Colors.white) : null)),
    ]),
    backgroundColor: error ? const Color(0xFFD13438) : null,
  ));
}

List<String> parseTags(String s) => s
    .split(RegExp(r'[,\s]+'))
    .map((e) => e.replaceAll('#', '').trim().toLowerCase())
    .where((e) => e.isNotEmpty)
    .toSet()
    .toList();

// ─────────────── Offline natural language task parser ───────────────

class ParsedTask {
  String title;
  DateTime? due;
  bool hasTime;
  int? priority;
  List<String> tags;
  String? projectName;
  String recurrence;
  ParsedTask(this.title, {this.due, this.hasTime = false, this.priority, List<String>? tags, this.projectName, this.recurrence = 'none'})
      : tags = tags ?? [];
}

/// Understands: today, tomorrow, tonight, mon..sun, next week, in N days,
/// 5pm / 17:30 / at 9, p1..p4 / !1..!4 / urgent / high, #tag, @project,
/// every day / daily / weekly / every monday.
ParsedTask parseQuickTask(String input) {
  var s = ' ${input.trim()} ';
  DateTime? date;
  int? hour;
  int? minute;
  int? priority;
  String recurrence = 'none';
  final tags = <String>[];
  String? project;

  String cut(RegExp r, void Function(RegExpMatch m) on) {
    final m = r.firstMatch(s);
    if (m != null) {
      on(m);
      s = s.replaceRange(m.start, m.end, ' ');
    }
    return s;
  }

  for (final m in RegExp(r'\s#([\w\-]+)').allMatches(s).toList()) {
    tags.add(m.group(1)!.toLowerCase());
  }
  s = s.replaceAll(RegExp(r'\s#[\w\-]+'), ' ');
  cut(RegExp(r'\s@([\w\-]+)'), (m) => project = m.group(1));

  cut(RegExp(r'\s(?:p|!)([1-4])\b', caseSensitive: false), (m) => priority = int.parse(m.group(1)!));
  cut(RegExp(r'\s(urgent|asap|critical)\b', caseSensitive: false), (m) => priority ??= 1);
  cut(RegExp(r'\s(high priority|important|high)\b', caseSensitive: false), (m) => priority ??= 2);
  cut(RegExp(r'\s(low priority|low)\b', caseSensitive: false), (m) => priority ??= 4);

  cut(RegExp(r'\s(every ?day|daily)\b', caseSensitive: false), (m) => recurrence = 'daily');
  cut(RegExp(r'\s(every weekday|weekdays)\b', caseSensitive: false), (m) => recurrence = 'weekdays');
  cut(RegExp(r'\s(every week|weekly)\b', caseSensitive: false), (m) => recurrence = 'weekly');
  cut(RegExp(r'\s(every month|monthly)\b', caseSensitive: false), (m) => recurrence = 'monthly');

  final now = DateTime.now();
  final t0 = dateOnly(now);
  cut(RegExp(r'\s(today|tod)\b', caseSensitive: false), (m) => date = t0);
  cut(RegExp(r'\s(tonight)\b', caseSensitive: false), (m) {
    date = t0;
    hour ??= 20;
    minute ??= 0;
  });
  cut(RegExp(r'\s(tomorrow|tmrw|tmr)\b', caseSensitive: false), (m) => date = t0.add(const Duration(days: 1)));
  cut(RegExp(r'\snext week\b', caseSensitive: false), (m) => date = t0.add(Duration(days: 8 - t0.weekday)));
  cut(RegExp(r'\sin (\d+) (day|days|week|weeks)\b', caseSensitive: false), (m) {
    final n = int.parse(m.group(1)!);
    date = t0.add(Duration(days: m.group(2)!.startsWith('week') ? n * 7 : n));
  });
  const days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  cut(RegExp(r'\s(?:on |every |next )?(mon|tue|wed|thu|fri|sat|sun)[a-z]*\b', caseSensitive: false), (m) {
    final target = days.indexOf(m.group(1)!.toLowerCase()) + 1;
    var diff = (target - t0.weekday) % 7;
    if (diff == 0) diff = 7;
    date = t0.add(Duration(days: diff));
    if (m.group(0)!.toLowerCase().contains('every')) recurrence = 'weekly';
  });

  cut(RegExp(r'\s(?:at )?(\d{1,2})(?::(\d{2}))?\s?(am|pm)\b', caseSensitive: false), (m) {
    var h = int.parse(m.group(1)!);
    final ap = m.group(3)!.toLowerCase();
    if (ap == 'pm' && h < 12) h += 12;
    if (ap == 'am' && h == 12) h = 0;
    hour = h;
    minute = int.tryParse(m.group(2) ?? '0') ?? 0;
  });
  if (hour == null) {
    cut(RegExp(r'\s(?:at )?([01]?\d|2[0-3]):([0-5]\d)\b'), (m) {
      hour = int.parse(m.group(1)!);
      minute = int.parse(m.group(2)!);
    });
  }
  if (hour == null) {
    cut(RegExp(r'\sat (\d{1,2})\b', caseSensitive: false), (m) {
      var h = int.parse(m.group(1)!);
      if (h >= 1 && h <= 7) h += 12; // "at 5" usually means 5pm
      hour = h;
      minute = 0;
    });
  }
  cut(RegExp(r'\s(morning)\b', caseSensitive: false), (m) {
    hour ??= 9;
    minute ??= 0;
  });
  cut(RegExp(r'\s(evening)\b', caseSensitive: false), (m) {
    hour ??= 18;
    minute ??= 0;
  });

  if (hour != null) {
    date ??= t0;
    var d = DateTime(date!.year, date!.month, date!.day, hour!, minute ?? 0);
    if (d.isBefore(now) && sameDay(date!, t0) && !RegExp(r'today', caseSensitive: false).hasMatch(input)) {
      d = d.add(const Duration(days: 1));
    }
    date = d;
  }
  if (recurrence != 'none' && date == null) date = t0;
  if (recurrence == 'weekdays' && date != null) {
    while (date!.weekday > 5) {
      date = date!.add(const Duration(days: 1));
    }
  }

  final title = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return ParsedTask(title.isEmpty ? input.trim() : title,
      due: date, hasTime: hour != null, priority: priority, tags: tags, projectName: project, recurrence: recurrence);
}

DateTime nextOccurrence(DateTime from, String recurrence) {
  switch (recurrence) {
    case 'daily':
      return from.add(const Duration(days: 1));
    case 'weekdays':
      var d = from.add(const Duration(days: 1));
      while (d.weekday > 5) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    case 'weekly':
      return from.add(const Duration(days: 7));
    case 'monthly':
      return DateTime(from.year, from.month + 1, from.day, from.hour, from.minute);
    default:
      return from;
  }
}

// ─────────────── Local retrieval (BM25-lite) ───────────────

final _stop = {
  'the', 'a', 'an', 'and', 'or', 'of', 'to', 'in', 'on', 'for', 'is', 'are', 'was', 'what', 'how', 'my',
  'i', 'me', 'do', 'did', 'with', 'about', 'that', 'this', 'it', 'be', 'at', 'from', 'by', 'as', 'can',
  'you', 'your', 'have', 'has', 'any', 'which', 'when', 'where', 'who', 'why', 'all', 'saved', 'tell',
};

List<String> tokenize(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9_\.\+#]+'))
    .where((w) => w.length > 1 && !_stop.contains(w))
    .toList();

/// Scores documents against a query. Returns indices sorted by relevance.
List<MapEntry<int, double>> rankDocuments(String query, List<String> docs) {
  final q = tokenize(query).toSet();
  if (q.isEmpty) return [];
  final tokenized = docs.map(tokenize).toList();
  final n = docs.length;
  final avgLen = tokenized.isEmpty ? 1 : tokenized.fold<int>(0, (a, b) => a + b.length) / n;
  final df = <String, int>{};
  for (final t in tokenized) {
    for (final w in t.toSet()) {
      if (q.contains(w)) df[w] = (df[w] ?? 0) + 1;
    }
  }
  final scores = <MapEntry<int, double>>[];
  for (var i = 0; i < n; i++) {
    final t = tokenized[i];
    if (t.isEmpty) continue;
    final tf = <String, int>{};
    for (final w in t) {
      if (q.contains(w)) tf[w] = (tf[w] ?? 0) + 1;
    }
    double score = 0;
    tf.forEach((w, f) {
      final idf = log(1 + (n - df[w]! + 0.5) / (df[w]! + 0.5));
      score += idf * (f * 2.2) / (f + 1.2 * (0.25 + 0.75 * t.length / avgLen));
    });
    // prefix / substring bonus for partial words
    final lower = docs[i].toLowerCase();
    for (final w in q) {
      if (!tf.containsKey(w) && w.length > 3 && lower.contains(w)) score += 0.4;
    }
    if (score > 0) scores.add(MapEntry(i, score));
  }
  scores.sort((a, b) => b.value.compareTo(a.value));
  return scores;
}

String truncate(String s, int max) => s.length <= max ? s : '${s.substring(0, max)}…';

String mimeFor(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'm4a' || 'aac' => 'audio/aac',
    'mp3' => 'audio/mp3',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    'flac' => 'audio/flac',
    'txt' || 'md' || 'log' => 'text/plain',
    'csv' => 'text/csv',
    'json' => 'application/json',
    'html' || 'htm' => 'text/html',
    'mp4' => 'video/mp4',
    _ => 'application/octet-stream',
  };
}

bool aiReadableMime(String mime) =>
    mime.startsWith('image/') ||
    mime.startsWith('audio/') ||
    mime.startsWith('video/') ||
    mime.startsWith('text/') ||
    mime == 'application/pdf' ||
    mime == 'application/json';
