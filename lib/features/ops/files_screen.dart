import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/db.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/brain_store.dart';
import '../../stores/ops_store.dart';

/// Browse the paired PC's drives and folders, download files to the phone,
/// share them, add them to the Vault, or upload a phone file to the PC.
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  String _path = '';
  String? _parent;
  bool _writable = false;
  List<Map<String, dynamic>> _entries = [];
  List<Map<String, dynamic>> _places = [];
  bool _loading = true;
  String? _error;
  String _filter = '';
  String _sort = 'name';
  final _filterC = TextEditingController();

  @override
  void initState() {
    super.initState();
    _open('');
  }

  @override
  void dispose() {
    _filterC.dispose();
    super.dispose();
  }

  Future<void> _open(String path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await context.read<OpsStore>().listFiles(path);
      if (!mounted) return;
      setState(() {
        _path = r['path'] ?? '';
        _parent = r['parent'];
        _writable = r['writable'] == true;
        _entries = List<Map<String, dynamic>>.from(r['entries'] ?? []);
        if (r['places'] != null) _places = List<Map<String, dynamic>>.from(r['places']);
        _filter = '';
        _filterC.clear();
      });
    } on OpsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visible {
    var l = _entries.where((e) => _filter.isEmpty || (e['name'] as String).toLowerCase().contains(_filter.toLowerCase())).toList();
    int dirFirst(Map a, Map b) => (a['is_dir'] == true ? 0 : 1).compareTo(b['is_dir'] == true ? 0 : 1);
    switch (_sort) {
      case 'size':
        l.sort((a, b) => dirFirst(a, b) != 0 ? dirFirst(a, b) : ((b['size'] ?? 0) as num).compareTo((a['size'] ?? 0) as num));
      case 'date':
        l.sort((a, b) => dirFirst(a, b) != 0 ? dirFirst(a, b) : ((b['modified'] ?? 0) as num).compareTo((a['modified'] ?? 0) as num));
      default:
        break; // agent already sorts by name, folders first
    }
    return l;
  }

  List<(String, String)> get _crumbs {
    if (_path.isEmpty) return [];
    final parts = <(String, String)>[];
    var cur = _path;
    while (cur.isNotEmpty) {
      final name = p.windows.basename(cur);
      parts.insert(0, (name.isEmpty ? cur : name, cur));
      final parent = p.windows.dirname(cur);
      if (parent == cur) break;
      cur = parent;
    }
    return parts;
  }

  /// Downloads a PC file into the app cache (re-used if already there).
  Future<File> _fetch(Map<String, dynamic> e, {void Function(double)? onProgress}) async {
    final dir = await getTemporaryDirectory();
    final key = (e['path'] as String).hashCode.toUnsigned(32).toRadixString(16);
    final target = File(p.join(dir.path, 'pc_files', key, e['name'] as String));
    if (await target.exists() && await target.length() == ((e['size'] ?? -1) as num)) return target;
    await target.parent.create(recursive: true);
    if (!mounted) throw OpsException('Closed');
    return context.read<OpsStore>().downloadFile(e['path'], target, onProgress: onProgress);
  }

  static const _imageExt = ['.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp'];
  static const _textExt = ['.txt', '.md', '.log', '.json', '.csv', '.yaml', '.yml', '.xml', '.ini', '.cfg', '.toml', '.env', '.dart', '.py', '.js', '.ts', '.tsx',
    '.jsx', '.java', '.kt', '.cs', '.cpp', '.c', '.h', '.go', '.rs', '.rb', '.php', '.html', '.css', '.scss', '.sql', '.sh', '.ps1', '.bat', '.gradle', '.properties'];
  bool _isImage(Map e) => _imageExt.contains(p.extension(e['name'] as String).toLowerCase());
  bool _isText(Map e) => _textExt.contains(p.extension(e['name'] as String).toLowerCase()) && ((e['size'] ?? 0) as num) < 2 * 1024 * 1024;

  void _preview(Map<String, dynamic> e) {
    if (_isImage(e)) {
      final images = _visible.where((x) => x['is_dir'] != true && _isImage(x)).toList();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ImageViewer(
            images: images,
            initial: max(0, images.indexWhere((x) => x['path'] == e['path'])),
            fetch: _fetch,
            onMore: _fileSheet,
          ),
        ),
      );
    } else if (_isText(e)) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => _TextViewer(entry: e, fetch: _fetch, onMore: _fileSheet)));
    } else {
      _fileSheet(e);
    }
  }

  Future<File?> _download(Map<String, dynamic> e) async {
    final progress = ValueNotifier<double>(0);
    if (!mounted) return null;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Downloading'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e['name'], maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.text)),
            const SizedBox(height: 14),
            UsageBar(v, color: AppColors.ink),
            const SizedBox(height: 8),
            Text('${(v * 100).round()}% · ${fmtBytes(((e['size'] ?? 0) as num) * v)} of ${fmtBytes(e['size'] ?? 0)}',
                style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
      ),
    );
    try {
      return await _fetch(e, onProgress: (v) => progress.value = v);
    } on OpsException catch (err) {
      if (mounted) toast(context, err.message, error: true);
      return null;
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _saveToPhone(Map<String, dynamic> e) async {
    final f = await _download(e);
    if (f == null || !mounted) return;
    final size = await f.length();
    if (size > 200 * 1024 * 1024) {
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
      return;
    }
    final uri = await FilePicker.saveFile(fileName: e['name'], bytes: await f.readAsBytes(), mimeType: mimeFor(e['name']));
    if (uri != null && mounted) toast(context, 'Saved ${e['name']} to your phone');
  }

  Future<void> _share(Map<String, dynamic> e) async {
    final f = await _download(e);
    if (f == null) return;
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }

  Future<void> _toVault(Map<String, dynamic> e) async {
    final f = await _download(e);
    if (f == null || !mounted) return;
    final name = e['name'] as String;
    final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
    final stored = await LocalDb.instance.saveMedia(await f.readAsBytes(), ext.isEmpty ? 'bin' : ext);
    final mime = mimeFor(stored);
    if (!mounted) return;
    await context.read<BrainStore>().add(BrainItem(
          type: mime == 'application/pdf' ? 'pdf' : (mime.startsWith('image/') ? 'image' : (mime.startsWith('audio/') ? 'voice' : 'file')),
          title: p.basenameWithoutExtension(name),
          filePath: stored,
          mimeType: mime,
          tags: ['from-pc'],
        ));
    if (mounted) toast(context, 'Added to Vault');
  }

  Future<void> _upload() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final local = picked.path;
    if (local == null) {
      toast(context, 'Couldn’t read that file', error: true);
      return;
    }
    toast(context, 'Sending ${picked.name}…');
    try {
      final msg = await context.read<OpsStore>().uploadFile(_path, picked.name, File(local));
      if (mounted) toast(context, msg);
      _open(_path);
    } on OpsException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, 'Upload failed: $e', error: true);
    }
  }

  void _fileSheet(Map<String, dynamic> e) {
    final big = ((e['size'] ?? 0) as num) > 200 * 1024 * 1024;
    showAppSheet(
      context,
      SheetScaffold(
        title: e['name'],
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${fmtBytes(e['size'] ?? 0)} · modified ${e['modified'] != null ? fmtFull(DateTime.fromMillisecondsSinceEpoch(e['modified'])) : '—'}',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 14),
          ListGroup(children: [
            if (_isImage(e) || _isText(e))
              ListRow(icon: Ic.eye, title: 'Preview', onTap: () {
                Navigator.pop(context);
                _preview(e);
              }),
            ListRow(icon: Ic.download, title: 'Save to phone', subtitle: big ? 'Large file — opens the share sheet' : 'Choose where to save it', onTap: () {
              Navigator.pop(context);
              _saveToPhone(e);
            }),
            ListRow(icon: Ic.share, title: 'Share or open with…', onTap: () {
              Navigator.pop(context);
              _share(e);
            }),
            if (!big)
              ListRow(icon: Ic.vault, title: 'Add to Vault', subtitle: 'Summarized and searchable', onTap: () {
                Navigator.pop(context);
                _toVault(e);
              }),
            ListRow(icon: Ic.open, title: 'Open on PC', onTap: () async {
              Navigator.pop(context);
              try {
                final m = await context.read<OpsStore>().action('open_app', e['path']);
                if (mounted) toast(context, m);
              } on OpsException catch (err) {
                if (mounted) toast(context, err.message, error: true);
              }
            }),
            ListRow(icon: Ic.copy, title: 'Copy path', onTap: () {
              Clipboard.setData(ClipboardData(text: e['path']));
              Navigator.pop(context);
              toast(context, 'Path copied');
            }),
          ]),
        ]),
      ),
    );
  }

  IconData _iconFor(Map<String, dynamic> e) {
    if (e['drive'] == true) return Ic.disk;
    if (e['is_dir'] == true) return Ic.folder;
    final ext = p.extension(e['name'] as String).toLowerCase();
    if (['.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp', '.svg', '.heic'].contains(ext)) return Ic.image;
    if (ext == '.pdf') return Ic.pdf;
    if (['.mp3', '.wav', '.flac', '.m4a', '.aac', '.ogg'].contains(ext)) return Ic.music;
    if (['.mp4', '.mkv', '.mov', '.avi', '.webm'].contains(ext)) return Ic.screen;
    if (['.zip', '.rar', '.7z', '.tar', '.gz'].contains(ext)) return Ic.box;
    if (['.dart', '.py', '.js', '.ts', '.tsx', '.jsx', '.java', '.kt', '.cs', '.cpp', '.c', '.h', '.go', '.rs', '.rb', '.php', '.html', '.css', '.json', '.yaml', '.yml', '.xml', '.sql', '.sh', '.ps1', '.bat', '.md'].contains(ext)) {
      return Ic.code;
    }
    return Ic.file;
  }

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final atRoot = _path.isEmpty;
    final list = _visible;
    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(_parent ?? '');
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(atRoot ? 'Files on ${ops.active?.name ?? 'PC'}' : (_crumbs.isNotEmpty ? _crumbs.last.$1 : _path), overflow: TextOverflow.ellipsis),
          actions: [
            if (!atRoot)
              IconButton(
                tooltip: 'Sort',
                icon: const Icon(Ic.sort, size: 21),
                onPressed: () async {
                  final r = await pickOption<String>(context, 'Sort by', const [('name', 'Name'), ('date', 'Last modified'), ('size', 'Size')], _sort);
                  if (r != null) setState(() => _sort = r.value);
                },
              ),
            IconButton(icon: const Icon(Ic.refresh, size: 21), onPressed: () => _open(_path)),
            const SizedBox(width: 4),
          ],
        ),
        floatingActionButton: atRoot || !_writable
            ? null
            : FloatingActionButton.extended(
                heroTag: 'files-fab',
                onPressed: _upload,
                icon: const Icon(Ic.upload, size: 20),
                label: const Text('Send here'),
              ),
        body: Column(children: [
          if (!atRoot)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _Crumb('PC', () => _open('')),
                  for (final c in _crumbs) ...[
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Icon(Ic.chevron, size: 13, color: AppColors.faint)),
                    _Crumb(c.$1, () => _open(c.$2), current: c.$2 == _path),
                  ],
                ],
              ),
            ),
          if (!atRoot && _entries.length > 12)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                controller: _filterC,
                onChanged: (v) => setState(() => _filter = v),
                decoration: InputDecoration(isDense: true, hintText: 'Filter this folder', prefixIcon: Icon(Ic.search, size: 18, color: AppColors.muted)),
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _loading
                  ? ListView(key: const ValueKey('loading'), padding: const EdgeInsets.all(16), children: [
                      for (var i = 0; i < 8; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(children: [
                            const Skeleton(width: 36, height: 36, radius: 10),
                            const SizedBox(width: 14),
                            Expanded(child: Skeleton(height: 14, width: 120.0 + (i * 37 % 140))),
                          ]),
                        ),
                    ])
                  : _error != null
                      ? EmptyState(key: const ValueKey('err'), icon: Ic.warning, title: 'Couldn’t open this folder', message: _error!, actionLabel: 'Go back', onAction: () => _open(_parent ?? ''))
                      : RefreshIndicator(
                          key: ValueKey(_path),
                          color: AppColors.ink,
                          onRefresh: () => _open(_path),
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                            children: [
                              if (atRoot && _places.isNotEmpty) ...[
                                const SectionHeader('Quick access'),
                                ListGroup(children: [
                                  for (final pl in _places)
                                    ListRow(icon: Ic.folder, title: pl['name'], subtitle: pl['path'], chevron: true, onTap: () => _open(pl['path'])),
                                ]),
                                const SectionHeader('Drives'),
                              ],
                              if (list.isEmpty)
                                EmptyState(icon: Ic.folder, title: _filter.isEmpty ? 'This folder is empty' : 'No matches', message: _filter.isEmpty ? 'Use “Send here” to put a file from your phone in this folder.' : 'Try another name.')
                              else
                                AppCard(
                                  padding: EdgeInsets.zero,
                                  child: Column(children: [
                                    for (var i = 0; i < list.length; i++) ...[
                                      FadeIn(index: i, offset: 6, child: _row(list[i])),
                                      if (i < list.length - 1) Divider(indent: 64, color: AppColors.border),
                                    ],
                                  ]),
                                ),
                            ],
                          ),
                        ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> e) {
    final isDir = e['is_dir'] == true;
    String sub;
    if (e['drive'] == true) {
      sub = '${fmtBytes(e['free'] ?? 0)} free of ${fmtBytes(e['size'] ?? 0)}';
    } else if (isDir) {
      sub = e['modified'] != null ? timeAgo(DateTime.fromMillisecondsSinceEpoch(e['modified'])) : 'Folder';
    } else {
      sub = '${fmtBytes(e['size'] ?? 0)}${e['modified'] != null ? ' · ${timeAgo(DateTime.fromMillisecondsSinceEpoch(e['modified']))}' : ''}';
    }
    return InkWell(
      onTap: () => isDir ? _open(e['path']) : _preview(e),
      onLongPress: isDir ? null : () => _fileSheet(e),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(children: [
          IconBadge(_iconFor(e), size: 36, color: isDir ? AppColors.amber : null),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: AppColors.text)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              if (e['drive'] == true) ...[
                const SizedBox(height: 6),
                UsageBar(1 - ((e['free'] ?? 0) as num) / max1((e['size'] ?? 1) as num), height: 4),
              ],
            ]),
          ),
          if (isDir)
            Icon(Ic.chevron, size: 15, color: AppColors.faint)
          else
            IconButton(visualDensity: VisualDensity.compact, onPressed: () => _fileSheet(e), icon: Icon(Ic.more, size: 18, color: AppColors.muted)),
        ]),
      ),
    );
  }

  num max1(num v) => v <= 0 ? 1 : v;
}

class _Crumb extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool current;
  const _Crumb(this.label, this.onTap, {this.current = false});
  @override
  Widget build(BuildContext context) => Center(
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: current ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Text(label,
                style: TextStyle(fontSize: 13.5, fontWeight: current ? FontWeight.w600 : FontWeight.w500, color: current ? AppColors.text : AppColors.muted)),
          ),
        ),
      );
}


// ───────────────────────── Previews ─────────────────────────

typedef _Fetch = Future<File> Function(Map<String, dynamic> e, {void Function(double)? onProgress});

class _ImageViewer extends StatefulWidget {
  final List<Map<String, dynamic>> images;
  final int initial;
  final _Fetch fetch;
  final void Function(Map<String, dynamic>) onMore;
  const _ImageViewer({required this.images, required this.initial, required this.fetch, required this.onMore});
  @override
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  late final PageController _pc = PageController(initialPage: widget.initial);
  late int _i = widget.initial;
  bool _chrome = true;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.images[_i];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: AnimatedOpacity(
            opacity: _chrome ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: AppBar(
              backgroundColor: Colors.black.withValues(alpha: 0.35),
              foregroundColor: Colors.white,
              iconTheme: const IconThemeData(color: Colors.white),
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                Text('${_i + 1} of ${widget.images.length} · ${fmtBytes(e['size'] ?? 0)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
              actions: [
                IconButton(icon: const Icon(Ic.more, color: Colors.white), onPressed: () => widget.onMore(e)),
              ],
            ),
          ),
        ),
        body: GestureDetector(
          onTap: () => setState(() => _chrome = !_chrome),
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => _ImagePage(entry: widget.images[i], fetch: widget.fetch),
          ),
        ),
      ),
    );
  }
}

class _ImagePage extends StatefulWidget {
  final Map<String, dynamic> entry;
  final _Fetch fetch;
  const _ImagePage({required this.entry, required this.fetch});
  @override
  State<_ImagePage> createState() => _ImagePageState();
}

class _ImagePageState extends State<_ImagePage> {
  final _progress = ValueNotifier<double>(0);
  late final Future<File> _file = widget.fetch(widget.entry, onProgress: (v) => _progress.value = v);

  @override
  Widget build(BuildContext context) => FutureBuilder<File>(
        future: _file,
        builder: (_, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text('Couldn’t load this image.\n${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              ),
            );
          }
          if (!snap.hasData) {
            return Center(
              child: ValueListenableBuilder<double>(
                valueListenable: _progress,
                builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(value: v == 0 ? null : v, strokeWidth: 2.5, color: Colors.white, backgroundColor: Colors.white12),
                  ),
                  const SizedBox(height: 12),
                  Text(v == 0 ? 'Loading from PC…' : '${(v * 100).round()}%', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
            );
          }
          return InteractiveViewer(
            maxScale: 8,
            child: Center(
              child: Image.file(
                snap.data!,
                fit: BoxFit.contain,
                frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
                  opacity: frame == null && !sync ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: child,
                ),
                errorBuilder: (_, _, _) => const Center(child: Text('This image format can’t be shown', style: TextStyle(color: Colors.white70))),
              ),
            ),
          );
        },
      );
}

class _TextViewer extends StatefulWidget {
  final Map<String, dynamic> entry;
  final _Fetch fetch;
  final void Function(Map<String, dynamic>) onMore;
  const _TextViewer({required this.entry, required this.fetch, required this.onMore});
  @override
  State<_TextViewer> createState() => _TextViewerState();
}

class _TextViewerState extends State<_TextViewer> {
  late final Future<String> _text = widget.fetch(widget.entry).then((f) async {
    final bytes = await f.readAsBytes();
    final cut = bytes.length > 1024 * 1024 ? bytes.sublist(0, 1024 * 1024) : bytes;
    return const Utf8Decoder(allowMalformed: true).convert(cut);
  });
  bool _wrap = true;

  @override
  Widget build(BuildContext context) {
    final name = widget.entry['name'] as String;
    final isMd = name.toLowerCase().endsWith('.md');
    return Scaffold(
      appBar: AppBar(
        title: Text(name, overflow: TextOverflow.ellipsis),
        actions: [
          if (!isMd)
            IconButton(
              tooltip: _wrap ? 'Don’t wrap lines' : 'Wrap lines',
              icon: Icon(_wrap ? Ic.code : Ic.extract, size: 20),
              onPressed: () => setState(() => _wrap = !_wrap),
            ),
          IconButton(
            icon: const Icon(Ic.copy, size: 20),
            onPressed: () async {
              final t = await _text;
              Clipboard.setData(ClipboardData(text: t));
              if (context.mounted) toast(context, 'Copied');
            },
          ),
          IconButton(icon: const Icon(Ic.more, size: 20), onPressed: () => widget.onMore(widget.entry)),
        ],
      ),
      body: FutureBuilder<String>(
        future: _text,
        builder: (_, snap) {
          if (snap.hasError) return EmptyState(icon: Ic.warning, title: 'Couldn’t open this file', message: '${snap.error}');
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
          if (isMd) {
            return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [MarkdownView(snap.data!)]);
          }
          final text = SelectableText(snap.data!, style: mono(size: 12.5, height: 1.55));
          return Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
            child: _wrap
                ? ListView(padding: const EdgeInsets.all(16), children: [text])
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: text),
                  ),
          );
        },
      ),
    );
  }
}
