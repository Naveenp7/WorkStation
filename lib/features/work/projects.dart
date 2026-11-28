import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/brain_store.dart';
import '../../stores/work_store.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

class ProjectsTab extends StatelessWidget {
  const ProjectsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    if (work.projects.isEmpty) {
      return EmptyState(
        icon: Ic.folder,
        title: 'No projects yet',
        message: 'Group tasks and ideas by project. Add notes about the stack and goals so the assistant understands it.',
        actionLabel: 'New project',
        onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProjectEditorScreen())),
      );
    }
    final groups = [
      ('Active', work.projects.where((p) => p.status == 'active').toList()),
      ('Paused', work.projects.where((p) => p.status == 'paused').toList()),
      ('Completed', work.projects.where((p) => p.status == 'completed').toList()),
    ];
    var i = 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      children: [
        for (final g in groups)
          if (g.$2.isNotEmpty) ...[
            SectionHeader('${g.$1}  ${g.$2.length}'),
            for (final p in g.$2) FadeIn(index: i++, child: _ProjectCard(p)),
          ],
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final Project p;
  const _ProjectCard(this.p);
  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    final tasks = work.tasksForProject(p.id);
    final open = tasks.where((t) => !t.isDone).length;
    final progress = work.projectProgress(p.id);
    final color = Color(p.color);
    final overdue = p.deadline != null && p.deadline!.isBefore(DateTime.now()) && p.status != 'completed';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectDetailScreen(projectId: p.id))),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Dot(color, size: 10),
              const SizedBox(width: 10),
              Expanded(child: Text(p.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: AppColors.text, letterSpacing: -0.3))),
              Text('${(progress * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.muted, fontSize: 13.5)),
            ]),
            if (p.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(p.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.4)),
            ],
            const SizedBox(height: 14),
            UsageBar(progress, color: color, height: 5),
            const SizedBox(height: 10),
            Row(children: [
              Text('$open open · ${tasks.length - open} done', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              const Spacer(),
              if (p.deadline != null)
                Text('Due ${fmtDay(p.deadline!)}', style: TextStyle(fontSize: 12.5, color: overdue ? AppColors.danger : AppColors.muted, fontWeight: FontWeight.w500)),
            ]),
          ],
        ),
      ),
    );
  }
}

class ProjectDetailScreen extends StatefulWidget {
  final String projectId;
  const ProjectDetailScreen({super.key, required this.projectId});
  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  String? _report;
  String _reportTitle = '';
  bool _loading = false;
  bool _showDone = false;

  Future<void> _summary(Project p) async {
    setState(() => _loading = true);
    try {
      final r = await context.read<WorkStore>().aiProjectSummary(p);
      setState(() {
        _report = r;
        _reportTitle = 'Status report';
      });
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ask(Project p) async {
    final q = await promptText(context, 'Ask about ${p.name}', hint: 'What should I build next?', maxLines: 3, action: 'Ask');
    if (q == null || q.trim().isEmpty || !mounted) return;
    setState(() => _loading = true);
    try {
      final work = context.read<WorkStore>();
      final brain = context.read<BrainStore>();
      final related = brain.items.where((i) => i.projectId == p.id).take(5).toList()..addAll(brain.retrieve('${p.name} $q', limit: 4));
      final ctx = 'Project: ${p.name}\nDescription: ${p.description}\nContext (stack, goals, decisions): ${p.context}\n'
          'Tasks:\n${work.tasksForProject(p.id).map((t) => '- [${t.isDone ? 'x' : ' '}] ${t.title}${t.notes.isNotEmpty ? ' — ${truncate(t.notes, 150)}' : ''}').join('\n')}\n'
          'Ideas: ${work.ideas.where((i) => i.projectId == p.id).map((i) => i.title).join('; ')}\n'
          'Related knowledge:\n${related.toSet().map((i) => '- ${i.displayTitle}: ${truncate(i.aiSummary.isNotEmpty ? i.aiSummary : i.content, 300)}').join('\n')}';
      final r = await context.read<GeminiService>().ask('$ctx\n\nQuestion: $q',
          system: 'You are a senior engineer who knows this project well. Answer from the project context. Be concise and practical; use markdown.');
      setState(() {
        _report = r;
        _reportTitle = q;
      });
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final p = work.projectById(widget.projectId);
    if (p == null) return const Scaffold(body: SizedBox());
    final hasKey = context.read<GeminiService>().ready;
    final tasks = work.tasksForProject(p.id);
    final open = tasks.where((t) => !t.isDone).toList();
    final done = tasks.where((t) => t.isDone).toList();
    final color = Color(p.color);
    final ideas = work.ideas.where((i) => i.projectId == p.id).toList();
    final focusMin = tasks.fold<int>(0, (a, t) => a + t.focusMinutes);

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (p.link.isNotEmpty)
            IconButton(
              icon: const Icon(Ic.open, size: 21),
              onPressed: () => launchUrl(Uri.parse(p.link.startsWith('http') ? p.link : 'https://${p.link}'), mode: LaunchMode.externalApplication),
            ),
          IconButton(
            icon: const Icon(Ic.edit, size: 21),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectEditorScreen(project: p))),
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'proj-fab',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(projectId: p.id))),
        icon: const Icon(Ic.add, size: 20),
        label: const Text('Task'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              Dot(color, size: 10),
              const SizedBox(width: 8),
              Text(p.status[0].toUpperCase() + p.status.substring(1), style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w500)),
              if (p.deadline != null) Text('  ·  Due ${fmtDate(p.deadline!)}', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(p.name, style: Theme.of(context).textTheme.headlineMedium),
          ),
          if (p.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(p.description, style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.45)),
            ),
          const SizedBox(height: 18),
          AppCard(
            child: Column(children: [
              UsageBar(work.projectProgress(p.id), color: color, height: 6),
              const SizedBox(height: 14),
              Row(children: [
                _num('${open.length}', 'Open'),
                _num('${done.length}', 'Done'),
                _num(fmtMinutes(focusMin), 'Focused'),
                _num('${ideas.length}', 'Ideas'),
              ]),
            ]),
          ),
          if (hasKey) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: AiButton(label: 'Status report', loading: _loading, onPressed: () => _summary(p), icon: Ic.summary)),
              const SizedBox(width: 10),
              Expanded(child: AiButton(label: 'Ask', onPressed: _loading ? null : () => _ask(p), icon: Ic.ask)),
            ]),
          ],
          Swap(
            child: _report == null
                ? const SizedBox(key: ValueKey('n'), width: double.infinity)
                : Padding(
                    key: ValueKey(_report),
                    padding: const EdgeInsets.only(top: 12),
                    child: AiResultCard(title: _reportTitle, text: _report!, onClose: () => setState(() => _report = null)),
                  ),
          ),
          if (p.context.isNotEmpty) ...[
            const SectionHeader('Context'),
            AppCard(child: Text(p.context, style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.muted))),
          ],
          const SectionHeader('Tasks'),
          QuickAddBar(projectId: p.id, hint: 'Add to ${p.name}'),
          const SizedBox(height: 10),
          if (open.isEmpty)
            Padding(padding: const EdgeInsets.all(12), child: Text('No open tasks.', style: TextStyle(color: AppColors.muted)))
          else
            TaskList(open, showProject: false),
          if (done.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => _showDone = !_showDone),
              child: Text(_showDone ? 'Hide completed' : 'Show ${done.length} completed', style: TextStyle(color: AppColors.muted)),
            ),
          if (_showDone) TaskList(done, showProject: false),
          if (ideas.isNotEmpty) ...[
            const SectionHeader('Ideas'),
            ListGroup(children: [for (final i in ideas) ListRow(icon: Ic.idea, title: i.title)]),
          ],
        ],
      ),
    );
  }

  Widget _num(String v, String l) => Expanded(
        child: Column(children: [
          Text(v, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: AppColors.text, letterSpacing: -0.4)),
          const SizedBox(height: 2),
          Text(l, style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      );
}

class ProjectEditorScreen extends StatefulWidget {
  final Project? project;
  const ProjectEditorScreen({super.key, this.project});
  @override
  State<ProjectEditorScreen> createState() => _ProjectEditorScreenState();
}

class _ProjectEditorScreenState extends State<ProjectEditorScreen> {
  late final _name = TextEditingController(text: widget.project?.name ?? '');
  late final _desc = TextEditingController(text: widget.project?.description ?? '');
  late final _ctx = TextEditingController(text: widget.project?.context ?? '');
  late final _link = TextEditingController(text: widget.project?.link ?? '');
  late int _color = widget.project?.color ?? AppColors.projectPalette.first;
  late String _status = widget.project?.status ?? 'active';
  late DateTime? _deadline = widget.project?.deadline;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, 'Name is required', error: true);
      return;
    }
    final p = widget.project ?? Project(name: '');
    p
      ..name = _name.text.trim()
      ..description = _desc.text.trim()
      ..context = _ctx.text.trim()
      ..link = _link.text.trim()
      ..color = _color
      ..status = _status
      ..deadline = _deadline;
    await context.read<WorkStore>().saveProject(p);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.project == null ? 'New project' : 'Edit project'),
        actions: [
          if (widget.project != null)
            IconButton(
              icon: const Icon(Ic.trash, size: 21),
              onPressed: () async {
                if (await confirmDialog(context, 'Delete project?', 'Its tasks are kept, just unlinked.')) {
                  if (!context.mounted) return;
                  await context.read<WorkStore>().deleteProject(widget.project!);
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(controller: _name, autofocus: widget.project == null, textCapitalization: TextCapitalization.words, decoration: InputDecoration(suffixIcon: MicButton(controller: _name), labelText: 'Name')),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLines: 3, minLines: 2, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(suffixIcon: MicButton(controller: _desc), labelText: 'Description')),
          const SizedBox(height: 12),
          TextField(controller: _link, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Repository or link')),
          const SectionHeader('Context for the assistant'),
          TextField(
            controller: _ctx,
            maxLines: 8,
            minLines: 4,
            decoration: InputDecoration(suffixIcon: MicButton(controller: _ctx), hintText: 'Tech stack, architecture, goals, conventions, decisions…'),
          ),
          const SectionHeader('Color'),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final c in AppColors.projectPalette)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _color == c ? AppColors.ink : Colors.transparent, width: 2)),
                  child: Container(decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle)),
                ),
              ),
          ]),
          const SectionHeader('Status'),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'active', label: Text('Active')),
                ButtonSegment(value: 'paused', label: Text('Paused')),
                ButtonSegment(value: 'completed', label: Text('Completed')),
              ],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
          ),
          const SectionHeader('Deadline'),
          ListGroup(children: [
            ListRow(
              icon: Ic.flag,
              title: 'Deadline',
              value: _deadline == null ? 'None' : fmtDate(_deadline!),
              trailing: _deadline == null
                  ? null
                  : InkWell(onTap: () => setState(() => _deadline = null), child: Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Ic.close, size: 16, color: AppColors.faint))),
              onTap: () async {
                final now = DateTime.now();
                final d = await showDatePicker(context: context, initialDate: _deadline ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 5));
                if (d != null) setState(() => _deadline = d);
              },
            ),
          ]),
        ],
      ),
    );
  }
}
