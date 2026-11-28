import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../../core/db.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/brain_store.dart';
import '../../stores/work_store.dart';
import 'brain_common.dart';
import 'item_detail.dart';

Future<void> showCaptureSheet(BuildContext context) {
  return showAppSheet(context, const _CaptureSheet());
}

class _CaptureSheet extends StatelessWidget {
  const _CaptureSheet();

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    void go(Widget w) {
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => w));
    }

    Future<void> run(Future<void> Function(BuildContext) f) async {
      final root = nav.context;
      nav.pop();
      await f(root);
    }

    final actions = <(BrainType, VoidCallback)>[
      (brainType('note'), () => go(const BrainEditorScreen(type: 'note'))),
      (brainType('voice'), () => go(const VoiceRecorderScreen())),
      (const BrainType('camera', 'Camera', Ic.camera, AppColors.teal), () => run((c) => captureImage(c, ImageSource.camera))),
      (const BrainType('gallery', 'Gallery', Ic.image, AppColors.teal), () => run((c) => captureImage(c, ImageSource.gallery))),
      (brainType('link'), () => go(const BrainEditorScreen(type: 'link'))),
      (brainType('pdf'), () => run((c) => captureFile(c, pdf: true))),
      (brainType('file'), () => run((c) => captureFile(c, pdf: false))),
      (brainType('code'), () => go(const BrainEditorScreen(type: 'code'))),
      (brainType('research'), () => go(const BrainEditorScreen(type: 'research'))),
      (const BrainType('paste', 'Paste', Ic.paste, AppColors.amber), () => run(capturePaste)),
    ];

    return SheetScaffold(
      title: 'Save to vault',
      child: GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        mainAxisSpacing: 12,
        crossAxisSpacing: 8,
        childAspectRatio: 0.82,
        children: [
          for (final a in actions)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: a.$2,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconBadge(a.$1.icon, color: a.$1.color, size: 50),
                const SizedBox(height: 8),
                Text(a.$1.key == 'note' ? 'Note' : a.$1.key == 'link' ? 'Link' : a.$1.key == 'pdf' ? 'PDF' : a.$1.key == 'file' ? 'File' : a.$1.label,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.text)),
              ]),
            ),
        ],
      ),
    );
  }
}

Future<void> _openItem(BuildContext context, BrainItem item) async {
  if (!context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: item.id)));
}

Future<void> captureImage(BuildContext context, ImageSource source) async {
  try {
    final x = await ImagePicker().pickImage(source: source, imageQuality: 88, maxWidth: 2600);
    if (x == null || !context.mounted) return;
    final bytes = await x.readAsBytes();
    var ext = p.extension(x.path).replaceFirst('.', '').toLowerCase();
    if (ext.isEmpty) ext = 'jpg';
    final path = await LocalDb.instance.saveMedia(bytes, ext);
    if (!context.mounted) return;
    final item = await context.read<BrainStore>().add(BrainItem(
          type: 'image',
          filePath: path,
          mimeType: mimeFor(path),
          tags: source == ImageSource.camera ? ['photo'] : [],
        ));
    if (context.mounted) {
      toast(context, 'Image saved');
      _openItem(context, item);
    }
  } on PlatformException catch (e) {
    if (context.mounted) toast(context, 'Could not open ${source == ImageSource.camera ? 'camera' : 'gallery'}: ${e.message}', error: true);
  }
}

Future<void> captureFile(BuildContext context, {required bool pdf}) async {
  final f = await FilePicker.pickFile(
    type: pdf ? FileType.custom : FileType.any,
    allowedExtensions: pdf ? ['pdf'] : null,
  );
  if (f == null || !context.mounted) return;
  final size = await f.length() ?? 0;
  if (size > 50 * 1024 * 1024) {
    toast(context, 'Files up to 50 MB are supported', error: true);
    return;
  }
  final bytes = await f.readAsBytes();
  final ext = (f.extension ?? (pdf ? 'pdf' : 'bin')).toLowerCase();
  final path = await LocalDb.instance.saveMedia(bytes, ext);
  if (!context.mounted) return;
  final isPdf = ext == 'pdf';
  final isImage = mimeFor(path).startsWith('image/');
  final isAudio = mimeFor(path).startsWith('audio/');
  final item = await context.read<BrainStore>().add(BrainItem(
        type: isPdf ? 'pdf' : (isImage ? 'image' : (isAudio ? 'voice' : 'file')),
        title: p.basenameWithoutExtension(f.name),
        filePath: path,
        mimeType: mimeFor(path),
      ));
  if (context.mounted) {
    toast(context, '${f.name} saved');
    _openItem(context, item);
  }
}

Future<void> capturePaste(BuildContext context) async {
  final d = await Clipboard.getData('text/plain');
  final text = d?.text?.trim() ?? '';
  if (!context.mounted) return;
  if (text.isEmpty) {
    toast(context, 'Clipboard is empty', error: true);
    return;
  }
  final isUrl = RegExp(r'^(https?://|www\.)\S+$').hasMatch(text);
  final looksCode = RegExp(r'[{};]\s*$|^\s*(import|def|class|function|const|let|var|public|#include|SELECT|<\w+)', multiLine: true).hasMatch(text);
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => BrainEditorScreen(
        type: isUrl ? 'link' : (looksCode ? 'code' : 'note'),
        initialContent: isUrl ? '' : text,
        initialUrl: isUrl ? text : '',
      ),
    ),
  );
}

// ───────────────────────── Text-based editor ─────────────────────────

class BrainEditorScreen extends StatefulWidget {
  final String type;
  final BrainItem? item;
  final String initialContent;
  final String initialUrl;
  const BrainEditorScreen({super.key, required this.type, this.item, this.initialContent = '', this.initialUrl = ''});
  @override
  State<BrainEditorScreen> createState() => _BrainEditorScreenState();
}

class _BrainEditorScreenState extends State<BrainEditorScreen> {
  late final _title = TextEditingController(text: widget.item?.title ?? '');
  late final _content = TextEditingController(text: widget.item?.content ?? widget.initialContent);
  late final _url = TextEditingController(text: widget.item?.url ?? widget.initialUrl);
  late final _tags = TextEditingController(text: widget.item?.tags.join(', ') ?? '');
  late final _collection = TextEditingController(text: widget.item?.collection ?? '');
  late final _lang = TextEditingController(text: widget.item?.language ?? '');
  late String _type = widget.item?.type ?? widget.type;
  late String? _project = widget.item?.projectId;
  bool _preview = false;
  bool _saving = false;

  Future<void> _save() async {
    final brain = context.read<BrainStore>();
    if (_type == 'link' && _url.text.trim().isEmpty) {
      toast(context, 'Enter a URL', error: true);
      return;
    }
    if (_type != 'link' && _content.text.trim().isEmpty && _title.text.trim().isEmpty) {
      toast(context, 'Nothing to save', error: true);
      return;
    }
    setState(() => _saving = true);
    final isNew = widget.item == null;
    final item = widget.item ?? BrainItem(type: _type);
    final contentChanged = item.content != _content.text.trim() || item.url != _url.text.trim();
    item
      ..type = _type
      ..title = _title.text.trim()
      ..content = _content.text.trim()
      ..url = _url.text.trim()
      ..tags = parseTags(_tags.text)
      ..collection = _collection.text.trim()
      ..language = _lang.text.trim()
      ..projectId = _project;
    if (isNew) {
      await brain.add(item);
    } else {
      if (contentChanged && _type == 'link') item.extracted = '';
      await brain.save(item);
      if (contentChanged && brain.ai.ready && brain.settings.autoAi) brain.process(item).catchError((_) => item);
    }
    if (!mounted) return;
    Navigator.pop(context);
    if (isNew) Navigator.push(context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: item.id)));
  }

  @override
  Widget build(BuildContext context) {
    final brain = context.read<BrainStore>();
    final projects = context.read<WorkStore>().projects;
    final isCode = _type == 'code';
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.item == null ? 'New' : 'Edit'} ${brainTypeSingular(_type).toLowerCase()}'),
        actions: [
          if (!isCode && _type != 'link')
            IconButton(
              tooltip: _preview ? 'Edit' : 'Preview',
              icon: Icon(_preview ? Ic.edit : Ic.eye, size: 21),
              onPressed: () => setState(() => _preview = !_preview),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: _saving ? null : _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          if (widget.item == null && _type != 'link')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'note', label: Text('Note'), icon: Icon(Ic.note, size: 16)),
                  ButtonSegment(value: 'code', label: Text('Code'), icon: Icon(Ic.code, size: 16)),
                  ButtonSegment(value: 'research', label: Text('Research'), icon: Icon(Ic.research, size: 16)),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
            ),
          if (_type == 'link') ...[
            TextField(
              controller: _url,
              autofocus: widget.item == null && _url.text.isEmpty,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'URL', hintText: 'https://…', prefixIcon: Icon(Ic.link)),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _title,
            autofocus: widget.item == null && _type != 'link',
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            decoration: InputDecoration(suffixIcon: MicButton(controller: _title), hintText: _type == 'link' ? 'Title (auto-filled from page)' : 'Title · optional'),
          ),
          const SizedBox(height: 12),
          if (isCode) ...[
            TextField(controller: _lang, decoration: const InputDecoration(labelText: 'Language', hintText: 'dart, python, sql…')),
            const SizedBox(height: 12),
          ],
          if (_preview)
            AppCard(child: MarkdownView(_content.text.isEmpty ? '_Nothing yet_' : _content.text))
          else
            Container(
              decoration: isCode ? BoxDecoration(color: AppColors.codeBg, borderRadius: BorderRadius.circular(14)) : null,
              child: TextField(
                controller: _content,
                maxLines: null,
                minLines: isCode ? 12 : 10,
                autocorrect: !isCode,
                enableSuggestions: !isCode,
                textCapitalization: isCode ? TextCapitalization.none : TextCapitalization.sentences,
                style: isCode ? mono(size: 13, color: Color(0xFFE2E8F0), height: 1.5) : TextStyle(height: 1.5),
                decoration: InputDecoration(suffixIcon: MicButton(controller: _content), 
                  hintText: switch (_type) {
                    'code' => 'Paste code…',
                    'link' => 'Why are you saving this? (optional)',
                    'research' => 'Findings, sources, hypotheses… (markdown supported)',
                    _ => 'Write anything… (markdown supported)',
                  },
                  hintStyle: isCode ? const TextStyle(color: Colors.white38) : null,
                  fillColor: isCode ? AppColors.codeBg : null,
                ),
              ),
            ),
          const SectionHeader('Organize'),
          TextField(controller: _tags, decoration: InputDecoration(suffixIcon: MicButton(controller: _tags), labelText: 'Tags', hintText: 'flutter, auth, idea', prefixIcon: Icon(Ic.tag))),
          const SizedBox(height: 12),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _collection.text),
            optionsBuilder: (v) => brain.collections.where((c) => c.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (v) => _collection.text = v,
            fieldViewBuilder: (ctx, c, f, onSubmit) {
              c.addListener(() => _collection.text = c.text);
              return TextField(
                controller: c,
                focusNode: f,
                decoration: const InputDecoration(labelText: 'Collection', hintText: 'Work, Learning, Dev…', prefixIcon: Icon(Ic.folder)),
              );
            },
          ),
          if (projects.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: projects.any((p) => p.id == _project) ? _project : null,
              decoration: const InputDecoration(labelText: 'Link to project', prefixIcon: Icon(Ic.folder)),
              items: [
                const DropdownMenuItem(value: null, child: Text('None')),
                for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => setState(() => _project = v),
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────── Voice recorder ─────────────────────────

class VoiceRecorderScreen extends StatefulWidget {
  const VoiceRecorderScreen({super.key});
  @override
  State<VoiceRecorderScreen> createState() => _VoiceRecorderScreenState();
}

class _VoiceRecorderScreenState extends State<VoiceRecorderScreen> {
  final _rec = AudioRecorder();
  bool _recording = false;
  bool _paused = false;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  String? _path;
  final List<double> _levels = [];
  StreamSubscription<Amplitude>? _ampSub;
  final _title = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ampSub?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) toast(context, 'Microphone permission is required', error: true);
        return;
      }
      final path = p.join(LocalDb.instance.mediaDir.path, 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000, numChannels: 1, bitRate: 48000), path: path);
      _path = path;
      _ampSub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
        final v = ((a.current + 50) / 50).clamp(0.05, 1.0);
        setState(() {
          _levels.add(v);
          if (_levels.length > 60) _levels.removeAt(0);
        });
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_paused) setState(() => _elapsed += const Duration(seconds: 1));
      });
      setState(() => _recording = true);
    } catch (e) {
      if (mounted) toast(context, 'Could not start recording: $e', error: true);
    }
  }

  Future<void> _togglePause() async {
    if (_paused) {
      await _rec.resume();
    } else {
      await _rec.pause();
    }
    setState(() => _paused = !_paused);
  }

  Future<void> _stopAndSave() async {
    _timer?.cancel();
    _ampSub?.cancel();
    final path = await _rec.stop() ?? _path;
    setState(() => _recording = false);
    if (path == null || !File(path).existsSync()) {
      if (mounted) toast(context, 'Recording failed', error: true);
      return;
    }
    if (_elapsed.inSeconds < 1) {
      File(path).deleteSync();
      if (mounted) Navigator.pop(context);
      return;
    }
    if (!mounted) return;
    final item = await context.read<BrainStore>().add(BrainItem(
          type: 'voice',
          title: _title.text.trim(),
          filePath: path,
          mimeType: 'audio/aac',
          content: 'Duration ${_fmt(_elapsed)}',
        ));
    if (!mounted) return;
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: item.id)));
  }

  Future<void> _discard() async {
    _timer?.cancel();
    _ampSub?.cancel();
    final path = await _rec.stop() ?? _path;
    if (path != null && File(path).existsSync()) File(path).deleteSync();
    if (mounted) Navigator.pop(context);
  }

  String _fmt(Duration d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_recording,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmDialog(context, 'Discard recording?', 'The recording will be deleted.', confirm: 'Discard')) _discard();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Voice note')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(suffixIcon: MicButton(controller: _title), hintText: 'Title · optional'),
              ),
              const Spacer(),
              Text(_fmt(_elapsed), style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: -2)),
              const SizedBox(height: 6),
              Text(_recording ? (_paused ? 'Paused' : 'Recording…') : 'Starting…', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 30),
              SizedBox(
                height: 80,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (final l in _levels)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: 3,
                        height: 6 + 74 * l,
                        margin: const EdgeInsets.symmetric(horizontal: 1.2),
                        decoration: BoxDecoration(color: AppColors.ink.withValues(alpha: 0.25 + l * 0.75), borderRadius: BorderRadius.circular(3)),
                      ),
                  ],
                ),
              ),
              const Spacer(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                IconButton.filledTonal(iconSize: 28, onPressed: _recording ? _discard : null, icon: const Icon(Ic.trash)),
                SizedBox(
                  width: 84,
                  height: 84,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const CircleBorder(), backgroundColor: AppColors.danger, padding: EdgeInsets.zero),
                    onPressed: _recording ? _stopAndSave : null,
                    child: const Icon(Ic.stop, size: 40),
                  ),
                ),
                IconButton.filledTonal(
                  iconSize: 28,
                  onPressed: _recording ? _togglePause : null,
                  icon: Icon(_paused ? Ic.play : Ic.pause),
                ),
              ]),
              const SizedBox(height: 16),
              Text('Tap stop to save. It will be transcribed and summarized.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ]),
          ),
        ),
      ),
    );
  }
}
