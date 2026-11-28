import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/db.dart';
import '../core/gemini.dart';
import '../core/models.dart';
import '../core/settings.dart';
import '../core/utils.dart';

class BrainAnswer {
  final String answer;
  final List<BrainItem> sources;
  BrainAnswer(this.answer, this.sources);
}

class BrainStore extends ChangeNotifier {
  final GeminiService ai;
  final SettingsStore settings;
  BrainStore(this.ai, this.settings);

  final _db = LocalDb.instance;
  List<BrainItem> items = [];

  static const types = ['note', 'voice', 'image', 'link', 'pdf', 'file', 'code', 'research'];

  Future<void> load() async {
    items = (await _db.all('brain')).map(BrainItem.fromJson).toList();
    // items left "processing" by an app kill should be retryable
    for (final i in items.where((i) => i.aiStatus == 'processing')) {
      i.aiStatus = 'error';
    }
    _sort();
    notifyListeners();
  }

  void _sort() => items.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });

  BrainItem? byId(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<String> get allTags {
    final m = <String, int>{};
    for (final i in items) {
      for (final t in i.tags) {
        m[t] = (m[t] ?? 0) + 1;
      }
    }
    final l = m.keys.toList()..sort((a, b) => m[b]!.compareTo(m[a]!));
    return l;
  }

  List<String> get collections {
    final s = items.map((i) => i.collection).where((c) => c.isNotEmpty).toSet().toList()..sort();
    return s;
  }

  int countOf(String type) => items.where((i) => i.type == type).length;

  Future<void> save(BrainItem item, {bool touch = true}) async {
    if (touch) item.updatedAt = DateTime.now();
    final i = items.indexWhere((x) => x.id == item.id);
    if (i >= 0) {
      items[i] = item;
    } else {
      items.add(item);
    }
    _sort();
    await _db.put('brain', item.id, item.toJson());
    notifyListeners();
  }

  /// Saves a new item and kicks off AI processing in the background if enabled.
  Future<BrainItem> add(BrainItem item) async {
    await save(item);
    if (settings.autoAi && ai.ready) {
      // fire and forget; UI listens to aiStatus
      process(item).catchError((_) => item);
    }
    return item;
  }

  Future<void> delete(BrainItem item) async {
    items.removeWhere((x) => x.id == item.id);
    await _db.remove('brain', item.id);
    if (item.filePath != null) {
      try {
        final f = File(_db.resolveMedia(item.filePath!));
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> togglePin(BrainItem item) async {
    item.pinned = !item.pinned;
    await save(item, touch: false);
  }

  String? filePathOf(BrainItem i) => i.filePath == null ? null : _db.resolveMedia(i.filePath!);

  // ───────── Search ─────────

  List<BrainItem> search(String query, {String? type, String? tag, String? collection}) {
    var list = items.where((i) =>
        (type == null || i.type == type) &&
        (tag == null || i.tags.contains(tag)) &&
        (collection == null || i.collection == collection));
    final q = query.trim();
    if (q.isEmpty) return list.toList();
    final pool = list.toList();
    final lower = q.toLowerCase();
    final direct = pool.where((i) => i.searchableText.toLowerCase().contains(lower)).toList();
    final ranked = rankDocuments(q, pool.map((i) => i.searchableText).toList());
    final out = <BrainItem>[...direct];
    for (final r in ranked) {
      final it = pool[r.key];
      if (!out.contains(it)) out.add(it);
    }
    return out;
  }

  List<BrainItem> retrieve(String query, {int limit = 8}) {
    final ranked = rankDocuments(query, items.map((i) => i.searchableText).toList());
    return ranked.take(limit).map((e) => items[e.key]).toList();
  }

  // ───────── AI processing ─────────

  static final _meta = {
    'type': 'object',
    'properties': {
      'title': {'type': 'string', 'description': 'short descriptive title, max 8 words'},
      'summary': {'type': 'string', 'description': 'concise markdown summary with key points'},
      'tags': {'type': 'array', 'items': {'type': 'string'}, 'description': '3-6 lowercase single-word or hyphenated tags'},
      'extracted': {'type': 'string', 'description': 'transcript / visible text / extracted content'},
      'collection': {'type': 'string', 'description': 'a broad category such as Work, Learning, Dev, Personal, Research, Ideas'},
    },
    'required': ['title', 'summary', 'tags'],
  };

  Future<BrainItem> process(BrainItem item) async {
    item.aiStatus = 'processing';
    await save(item, touch: false);
    try {
      Map<String, dynamic> r;
      final existingCollections = collections.join(', ');
      final colHint = existingCollections.isEmpty
          ? ''
          : '\nPrefer one of these existing collections if it fits: $existingCollections.';
      switch (item.type) {
        case 'voice':
          r = await ai.askJsonWithFile(
              'Transcribe this voice recording accurately into "extracted" (clean up filler words). '
              'Then write a summary with key points and any action items, a title, and tags.$colHint',
              filePathOf(item)!, item.mimeType ?? 'audio/aac', _meta);
        case 'image':
          r = await ai.askJsonWithFile(
              'Analyse this image/screenshot. Put ALL readable text (OCR, code, error messages) into "extracted". '
              'Write a summary describing what it shows and why it might be useful to a developer. Give a title and tags.$colHint',
              filePathOf(item)!, item.mimeType ?? 'image/png', _meta);
        case 'pdf':
        case 'file':
          final mime = item.mimeType ?? mimeFor(item.filePath ?? '');
          if (item.filePath != null && aiReadableMime(mime)) {
            r = await ai.askJsonWithFile(
                'Read this document. Put the most important content (up to ~1500 words, preserving key facts, numbers, code) into "extracted". '
                'Write a structured summary with key points, a title and tags.$colHint',
                filePathOf(item)!, mime, _meta);
          } else {
            r = await ai.askJson(
                'A file named "${item.title}" was saved with note: ${item.content}. Suggest a title, a one-line summary and tags.$colHint',
                _meta);
          }
        case 'link':
          if (item.extracted.isEmpty) {
            final page = await fetchPage(item.url);
            if (page != null) {
              item.extracted = truncate(page.$2, 12000);
              if (item.title.isEmpty) item.title = page.$1;
            }
          }
          r = await ai.askJson(
              'Summarize this saved web page for my knowledge base. URL: ${item.url}\nTitle: ${item.title}\n'
              'My note: ${item.content}\n\nPage text:\n${truncate(item.extracted, 12000)}\n\n'
              'Return the summary (key takeaways as bullets), a title and tags. Leave "extracted" empty.$colHint',
              _meta);
          r.remove('extracted');
        case 'code':
          r = await ai.askJson(
              'This is a saved code snippet${item.language.isNotEmpty ? ' (${item.language})' : ''}.\n```\n${truncate(item.content, 10000)}\n```\n'
              'Explain what it does in the summary (purpose, how to use, gotchas), give a title and tags (include the language). Leave "extracted" empty.$colHint',
              _meta);
          r.remove('extracted');
        default:
          r = await ai.askJson(
              'This is a ${item.type} in my personal knowledge base.\nTitle: ${item.title}\n\n${truncate(item.content, 12000)}\n\n'
              'Write a concise summary with key points, suggest a title and tags. Leave "extracted" empty.$colHint',
              _meta);
          r.remove('extracted');
      }
      if (item.title.trim().isEmpty && (r['title'] ?? '').toString().isNotEmpty) item.title = r['title'];
      item.aiSummary = (r['summary'] ?? '').toString();
      final newTags = List<String>.from(r['tags'] ?? []).map((e) => e.toLowerCase().replaceAll('#', '').trim());
      item.tags = {...item.tags, ...newTags.where((e) => e.isNotEmpty)}.toList();
      if ((r['extracted'] ?? '').toString().isNotEmpty) item.extracted = r['extracted'];
      if (item.collection.isEmpty && (r['collection'] ?? '').toString().isNotEmpty) item.collection = r['collection'];
      item.aiStatus = 'done';
      await save(item, touch: false);
    } catch (e) {
      item.aiStatus = 'error';
      await save(item, touch: false);
      rethrow;
    }
    return item;
  }

  /// Fetches a web page and returns (title, plain text).
  Future<(String, String)?> fetchPage(String url) async {
    try {
      final uri = Uri.parse(url.startsWith('http') ? url : 'https://$url');
      final res = await http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36',
        'Accept': 'text/html,application/xhtml+xml',
      }).timeout(const Duration(seconds: 20));
      if (res.statusCode >= 400) return null;
      final html = utf8.decode(res.bodyBytes, allowMalformed: true);
      final title = RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false).firstMatch(html)?.group(1)?.trim() ?? '';
      var text = html
          .replaceAll(RegExp(r'<(script|style|noscript|svg|nav|footer|header)[\s\S]*?</\1>', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'<br\s*/?>|</p>|</div>|</li>|</h\d>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), ' ');
      text = _decodeEntities(text)
          .replaceAll(RegExp(r'[ \t]+'), ' ')
          .replaceAll(RegExp(r'\n\s*\n+'), '\n\n')
          .trim();
      return (_decodeEntities(title), text);
    } catch (_) {
      return null;
    }
  }

  String _decodeEntities(String s) => s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));

  String itemContext(BrainItem i, {int max = 2500}) {
    final b = StringBuffer()
      ..writeln('Type: ${i.type} | Title: ${i.displayTitle} | Saved: ${fmtDate(i.createdAt)}')
      ..writeln(i.tags.isNotEmpty ? 'Tags: ${i.tags.join(', ')}' : '');
    if (i.url.isNotEmpty) b.writeln('URL: ${i.url}');
    if (i.content.isNotEmpty) b.writeln('Content: ${truncate(i.content, max)}');
    if (i.aiSummary.isNotEmpty) b.writeln('Summary: ${truncate(i.aiSummary, 800)}');
    if (i.extracted.isNotEmpty) b.writeln('Extracted: ${truncate(i.extracted, max)}');
    return b.toString();
  }

  /// Retrieval-augmented Q&A over the personal knowledge base.
  Future<BrainAnswer> ask(String question, {List<Map<String, dynamic>> history = const []}) async {
    var sources = retrieve(question, limit: 8);
    if (sources.isEmpty) {
      // fall back to most recent items so general questions still work
      sources = items.take(6).toList();
    }
    final ctx = StringBuffer();
    for (var k = 0; k < sources.length; k++) {
      ctx.writeln('[${k + 1}] ${itemContext(sources[k])}\n');
    }
    final contents = [
      ...history,
      GeminiService.userText('KNOWLEDGE BASE EXCERPTS:\n$ctx\n\nQUESTION: $question'),
    ];
    final r = await ai.generate(
      contents: contents,
      system: 'You answer questions about the user\'s Vault (their saved notes and files). Answer ONLY from the provided knowledge base excerpts. '
          'Cite sources inline like [1], [2]. If the answer is not in the excerpts, say so clearly and suggest what to save. '
          'Be concise and use markdown.',
      temperature: 0.3,
    );
    return BrainAnswer(r.text, sources);
  }

  Future<String> aiDigest() async {
    final recent = items.where((i) => DateTime.now().difference(i.createdAt).inDays < 7).take(40).toList();
    if (recent.isEmpty) return 'Nothing saved in the last 7 days.';
    final ctx = recent.map((i) => '- (${i.type}) ${i.displayTitle}: ${truncate(i.aiSummary.isNotEmpty ? i.aiSummary : i.content, 300)}').join('\n');
    return ai.ask(
      'These are the things I saved this week:\n$ctx\n\nWrite a weekly knowledge digest: **Themes** I am exploring, '
      '**Key insights**, **Connections** between items, **Suggested follow-ups**. Max 220 words.',
      system: 'You are an insightful research assistant.',
    );
  }

  Future<String> aiRelated(BrainItem item) async {
    final others = retrieve('${item.displayTitle} ${item.tags.join(' ')} ${truncate(item.aiSummary, 300)}', limit: 6)
        .where((i) => i.id != item.id)
        .toList();
    if (others.isEmpty) return 'No related items found yet.';
    return ai.ask(
      'Main item:\n${itemContext(item, max: 1200)}\n\nOther saved items:\n${others.map((o) => '- ${o.displayTitle}: ${truncate(o.aiSummary, 200)}').join('\n')}\n\n'
      'Briefly explain how the other items connect to the main one, and what insight emerges. Max 120 words.',
    );
  }
}
