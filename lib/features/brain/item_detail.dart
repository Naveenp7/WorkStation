import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/brain_store.dart';
import '../../stores/work_store.dart';
import 'brain_common.dart';
import 'capture.dart';

class BrainItemScreen extends StatefulWidget {
  final String itemId;
  const BrainItemScreen({super.key, required this.itemId});
  @override
  State<BrainItemScreen> createState() => _BrainItemScreenState();
}

class _BrainItemScreenState extends State<BrainItemScreen> {
  String? _extra;
  String _extraTitle = '';
  bool _busy = false;
  bool _showExtracted = false;

  Future<void> _ai(String title, Future<String> Function() f) async {
    setState(() => _busy = true);
    try {
      final r = await f();
      setState(() {
        _extra = r;
        _extraTitle = title;
      });
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _process(BrainItem item) async {
    try {
      await context.read<BrainStore>().process(item);
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, 'AI processing failed: $e', error: true);
    }
  }

  String _bestText(BrainItem i) => [i.content, i.extracted, i.aiSummary].where((s) => s.trim().isNotEmpty).join('\n\n');

  @override
  Widget build(BuildContext context) {
    final brain = context.watch<BrainStore>();
    final item = brain.byId(widget.itemId);
    if (item == null) return const Scaffold(body: Center(child: Text('Item deleted')));
    final t = brainType(item.type);
    final hasKey = context.read<GeminiService>().ready;
    final path = brain.filePathOf(item);
    final fileExists = path != null && File(path).existsSync();
    final project = context.read<WorkStore>().projectById(item.projectId);

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: item.pinned ? 'Unpin' : 'Pin',
            icon: Icon(item.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
            onPressed: () => brain.togglePin(item),
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () {
              if (fileExists) {
                SharePlus.instance.share(ShareParams(files: [XFile(path)], text: item.displayTitle));
              } else {
                SharePlus.instance.share(ShareParams(text: [item.displayTitle, item.url, item.content, item.aiSummary].where((s) => s.isNotEmpty).join('\n\n')));
              }
            },
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'edit') {
                if (['note', 'code', 'research', 'link'].contains(item.type)) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => BrainEditorScreen(type: item.type, item: item)));
                } else {
                  _editMeta(item);
                }
              } else if (v == 'delete') {
                if (await confirmDialog(context, 'Delete item?', '"${item.displayTitle}" and its file will be removed.')) {
                  await brain.delete(item);
                  if (context.mounted) Navigator.pop(context);
                }
              } else if (v == 'copy') {
                Clipboard.setData(ClipboardData(text: _bestText(item)));
                toast(context, 'Copied');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'copy', child: Text('Copy text')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          Row(children: [
            Pill(t.label, color: t.color, icon: t.icon),
            const SizedBox(width: 8),
            if (item.collection.isNotEmpty) Pill(item.collection, color: AppColors.info),
            if (project != null) ...[const SizedBox(width: 8), Pill(project.name, color: Color(project.color))],
            const Spacer(),
            Text(fmtDate(item.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          Text(item.displayTitle, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2)),
          const SizedBox(height: 14),

          // ─── Type-specific body ───
          if (item.type == 'image' && fileExists)
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _ImageViewer(path))),
              child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.file(File(path), fit: BoxFit.contain)),
            ),
          if (item.type == 'voice' && fileExists) _AudioPlayerCard(path),
          if ((item.type == 'pdf' || item.type == 'file') && path != null)
            AppCard(
              onTap: fileExists ? () => SharePlus.instance.share(ShareParams(files: [XFile(path)])) : null,
              child: Row(children: [
                IconBadge(t.icon, color: t.color, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(path.split(Platform.pathSeparator).last, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(fileExists ? '${fmtBytes(File(path).lengthSync())} · tap to open with…' : 'File missing',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ]),
                ),
                const Icon(Icons.open_in_new_rounded, color: AppColors.muted),
              ]),
            ),
          if (item.type == 'link' && item.url.isNotEmpty)
            AppCard(
              onTap: () => launchUrl(Uri.parse(item.url.startsWith('http') ? item.url : 'https://${item.url}'), mode: LaunchMode.externalApplication),
              child: Row(children: [
                const IconBadge(Icons.public_rounded, color: AppColors.info),
                const SizedBox(width: 12),
                Expanded(child: Text(item.url, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.info))),
                const Icon(Icons.open_in_new_rounded, color: AppColors.muted),
              ]),
            ),
          if (item.type == 'code' && item.content.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text(item.language.isEmpty ? 'code' : item.language, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: item.content));
                      toast(context, 'Code copied');
                    },
                    child: const Row(children: [
                      Icon(Icons.copy_rounded, size: 14, color: Colors.white70),
                      SizedBox(width: 4),
                      Text('Copy', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SelectableText(item.content,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: Color(0xFFE2E8F0), height: 1.45)),
                ),
              ]),
            )
          else if (item.content.isNotEmpty && item.type != 'voice')
            Padding(
              padding: EdgeInsets.only(top: item.type == 'link' ? 12 : 0),
              child: AppCard(child: MarkdownView(item.content)),
            ),

          // ─── AI ───
          const SizedBox(height: 14),
          if (item.aiStatus == 'processing')
            const AppCard(
              child: Row(children: [
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Text('AI is reading, summarizing and tagging…'),
              ]),
            )
          else if (item.aiSummary.isNotEmpty)
            AiResultCard(title: 'AI summary', text: item.aiSummary)
          else if (hasKey)
            AiButton(
              label: item.aiStatus == 'error' ? 'Retry AI processing' : (item.type == 'voice' ? 'Transcribe & summarize' : 'Summarize & tag with AI'),
              onPressed: () => _process(item),
            ),
          if (item.aiStatus == 'error' && item.aiSummary.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Last AI attempt failed — check your connection or API key.', style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
            ),
          if (item.extracted.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ListTile(
                  leading: Icon(item.type == 'voice' ? Icons.record_voice_over_rounded : Icons.text_snippet_outlined),
                  title: Text(switch (item.type) {
                    'voice' => 'Transcript',
                    'image' => 'Text in image',
                    'link' => 'Page text',
                    _ => 'Extracted content',
                  }),
                  trailing: Icon(_showExtracted ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                  onTap: () => setState(() => _showExtracted = !_showExtracted),
                ),
                if (_showExtracted || item.type == 'voice')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SelectableText(
                      _showExtracted ? item.extracted : truncate(item.extracted, 600),
                      style: const TextStyle(height: 1.5, fontSize: 14),
                    ),
                  ),
              ]),
            ),
          ],
          if (item.tags.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final tag in item.tags)
                InputChip(
                  label: Text('#$tag'),
                  onDeleted: () {
                    item.tags.remove(tag);
                    brain.save(item, touch: false);
                  },
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Tag'),
                onPressed: () async {
                  final v = await promptText(context, 'Add tags', hint: 'comma separated');
                  if (v != null) {
                    item.tags = {...item.tags, ...parseTags(v)}.toList();
                    brain.save(item, touch: false);
                  }
                },
              ),
            ]),
          ],
          if (hasKey && item.aiStatus != 'processing') ...[
            const SectionHeader('Do more with AI'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              AiButton(
                compact: true,
                label: 'Ask about this',
                icon: Icons.forum_rounded,
                onPressed: _busy
                    ? null
                    : () async {
                        final q = await promptText(context, 'Ask about this item', maxLines: 3, action: 'Ask');
                        if (q == null || q.trim().isEmpty || !context.mounted) return;
                        _ai(q, () => context.read<GeminiService>().ask('${brain.itemContext(item, max: 12000)}\n\nQuestion: $q',
                            system: 'Answer using the saved item. Be concise; use markdown.'));
                      },
              ),
              AiButton(
                compact: true,
                label: 'Find connections',
                icon: Icons.hub_rounded,
                onPressed: _busy ? null : () => _ai('Connections', () => brain.aiRelated(item)),
              ),
              AiButton(
                compact: true,
                label: 'Extract tasks',
                icon: Icons.add_task_rounded,
                onPressed: _busy
                    ? null
                    : () => _ai('Tasks created', () async {
                          final ts = await context.read<WorkStore>().aiExtractTasks(_bestText(item), projectId: item.projectId);
                          return ts.isEmpty ? 'No actionable tasks found.' : ts.map((t) => '- ✅ ${t.title}').join('\n');
                        }),
              ),
              if (item.aiSummary.isNotEmpty)
                AiButton(compact: true, label: 'Re-process', icon: Icons.refresh_rounded, onPressed: _busy ? null : () => _process(item)),
            ]),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          ],
          if (_extra != null) ...[
            const SizedBox(height: 12),
            AiResultCard(title: _extraTitle, text: _extra!, onClose: () => setState(() => _extra = null)),
          ],
          const SizedBox(height: 16),
          Text('Updated ${fmtFull(item.updatedAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 12), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Future<void> _editMeta(BrainItem item) async {
    final brain = context.read<BrainStore>();
    final title = TextEditingController(text: item.title);
    final note = TextEditingController(text: item.content);
    final col = TextEditingController(text: item.collection);
    await showAppSheet(
      context,
      SheetScaffold(
        title: 'Edit details',
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 10),
            TextField(controller: note, maxLines: 4, minLines: 2, decoration: const InputDecoration(labelText: 'Note')),
            const SizedBox(height: 10),
            TextField(controller: col, decoration: const InputDecoration(labelText: 'Collection')),
            const SizedBox(height: 16),
            Builder(
              builder: (ctx) => FilledButton(
                onPressed: () {
                  item
                    ..title = title.text.trim()
                    ..content = note.text.trim()
                    ..collection = col.text.trim();
                  brain.save(item);
                  Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ImageViewer extends StatelessWidget {
  final String path;
  const _ImageViewer(this.path);
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: InteractiveViewer(maxScale: 6, child: Center(child: Image.file(File(path)))),
      );
}

class _AudioPlayerCard extends StatefulWidget {
  final String path;
  const _AudioPlayerCard(this.path);
  @override
  State<_AudioPlayerCard> createState() => _AudioPlayerCardState();
}

class _AudioPlayerCardState extends State<_AudioPlayerCard> {
  final _player = AudioPlayer();
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  bool _playing = false;
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _subs.add(_player.onPositionChanged.listen((p) => setState(() => _pos = p)));
    _subs.add(_player.onDurationChanged.listen((d) => setState(() => _dur = d)));
    _subs.add(_player.onPlayerStateChanged.listen((s) => setState(() => _playing = s == PlayerState.playing)));
    _subs.add(_player.onPlayerComplete.listen((_) => setState(() => _pos = Duration.zero)));
    _player.setSourceDeviceFile(widget.path);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  String _f(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final max = _dur.inMilliseconds.toDouble();
    return AppCard(
      child: Row(children: [
        IconButton.filled(
          style: IconButton.styleFrom(backgroundColor: AppColors.pink),
          onPressed: () => _playing ? _player.pause() : _player.play(DeviceFileSource(widget.path), position: _pos),
          icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        Expanded(
          child: Slider(
            value: max <= 0 ? 0 : _pos.inMilliseconds.clamp(0, max.toInt()).toDouble(),
            max: max <= 0 ? 1 : max,
            activeColor: AppColors.pink,
            onChanged: max <= 0 ? null : (v) => _player.seek(Duration(milliseconds: v.toInt())),
          ),
        ),
        Text('${_f(_pos)} / ${_f(_dur)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
    );
  }
}
