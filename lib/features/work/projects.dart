import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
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
        icon: Icons.folder_open_rounded,
        title: 'No projects yet',
        message: 'Group tasks, ideas and AI context per project. The assistant remembers each project\'s stack and goals.',
        actionLabel: 'New project',
        onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProjectEditorScreen())),
      );
    }
    final groups = {
      'active': work.projects.where((p) => p.status == 'active').toList(),
      'paused': work.projects.where((p) => p.status == 'paused').toList(),
      'completed': work.projects.where((p) => p.status == 'completed').toList(),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      children: [
        for (final g in groups.entries)
          if (g.value.isNotEmpty) ...[
            SectionHeader('${g.key[0].toUpperCase()}${g.key.substring(1)} · ${g.value.length}'),
            for (final p in g.value) _ProjectCard(p),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectDetailScreen(projectId: p.id))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconBadge(Icons.folder_rounded, color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  if (p.description.isNotEmpty)
                    Text(p.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              Text('${(progress * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            ]),
            const SizedBox(height: 12),
            UsageBar(progress, color: color, height: 6),
            const SizedBox(height: 10),
            Row(children: [
              Text('$open open · ${tasks.length - open} done', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
              const Spacer(),
              if (p.deadline != null)
                Pill('Due ${fmtDay(p.deadline!)}',
                    color: p.deadline!.isBefore(DateTime.now()) && p.status != 'completed' ? AppColors.danger : AppColors.muted,
                    icon: Icons.flag_outlined),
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
  bool _loading = false;
  bool _showDone = false;

  Future<void> _summary(Project p) async {
    setState(() => _loading = true);
    try {
      final r = await context.read<WorkStore>().aiProjectSummary(p);
      setState(() => _report = r);
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ask(Project p) async {
    final q = await promptText(context, 'Ask about ${p.name}', hint: 'e.g. What should I build next? Draft a README…', maxLines: 3, action: 'Ask');
    if (q == null || q.trim().isEmpty || !mounted) return;
    setState(() => _loading = true);
    try {
      final work = context.read<WorkStore>();
      final brain = context.read<BrainStore>();
      final related = brain.items.where((i) => i.projectId == p.id).take(5).toList()
        ..addAll(brain.retrieve('${p.name} $q', limit: 4));
      final ctx = 'Project: ${p.name}\nDescription: ${p.description}\nContext (stack, goals, decisions): ${p.context}\n'
          'Tasks:\n${work.tasksForProject(p.id).map((t) => '- [${t.isDone ? 'x' : ' '}] ${t.title}${t.notes.isNotEmpty ? ' — ${truncate(t.notes, 150)}' : ''}').join('\n')}\n'
          'Ideas: ${work.ideas.where((i) => i.projectId == p.id).map((i) => i.title).join('; ')}\n'
          'Related knowledge:\n${related.toSet().map((i) => '- ${i.displayTitle}: ${truncate(i.aiSummary.isNotEmpty ? i.aiSummary : i.content, 300)}').join('\n')}';
      final r = await context.read<GeminiService>().ask('$ctx\n\nQuestion: $q',
          system: 'You are a senior engineer who knows this project deeply. Answer using the project context. Be concise and practical; use markdown.');
      setState(() => _report = '**Q: $q**\n\n$r');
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
    if (p == null) return const Scaffold(body: Center(child: Text('Project deleted')));
    final hasKey = context.read<GeminiService>().ready;
    final tasks = work.tasksForProject(p.id);
    final open = tasks.where((t) => !t.isDone).toList();
    final done = tasks.where((t) => t.isDone).toList();
    final color = Color(p.color);
    final ideas = work.ideas.where((i) => i.projectId == p.id).toList();
    final focusMin = tasks.fold<int>(0, (a, t) => a + t.focusMinutes);

    return Scaffold(
      appBar: AppBar(
        title: Text(p.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectEditorScreen(project: p))),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'proj-fab',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorScreen(projectId: p.id))),
        child: const Icon(Icons.add_task_rounded),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Pill(p.status, color: color),
                const SizedBox(width: 8),
                if (p.deadline != null) Pill('Due ${fmtDate(p.deadline!)}', color: AppColors.muted, icon: Icons.flag_outlined),
                const Spacer(),
                if (p.link.isNotEmpty)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                    onPressed: () => launchUrl(Uri.parse(p.link.startsWith('http') ? p.link : 'https://${p.link}'),
                        mode: LaunchMode.externalApplication),
                  ),
              ]),
              if (p.description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(p.description, style: const TextStyle(height: 1.4)),
              ],
              const SizedBox(height: 14),
              UsageBar(work.projectProgress(p.id), color: color),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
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
              Expanded(child: AiButton(label: 'Status report', loading: _loading, onPressed: () => _summary(p), icon: Icons.summarize_rounded)),
              const SizedBox(width: 10),
              Expanded(child: AiButton(label: 'Ask project AI', onPressed: _loading ? null : () => _ask(p), icon: Icons.forum_rounded)),
            ]),
          ],
          if (_report != null) ...[
            const SizedBox(height: 12),
            AiResultCard(title: p.name, text: _report!, onClose: () => setState(() => _report = null)),
          ],
          if (p.context.isNotEmpty) ...[
            const SectionHeader('AI context'),
            AppCard(child: Text(p.context, style: const TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.muted))),
          ],
          const SectionHeader('Tasks'),
          QuickAddBar(projectId: p.id, hint: 'Add a task to ${p.name}…'),
          const SizedBox(height: 10),
          if (open.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No open tasks 🎉', style: TextStyle(color: AppColors.muted))),
          for (final t in open) TaskTile(task: t, showProject: false),
          if (done.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => _showDone = !_showDone),
              child: Text(_showDone ? 'Hide completed' : 'Show ${done.length} completed'),
            ),
          if (_showDone) for (final t in done) TaskTile(task: t, showProject: false),
          if (ideas.isNotEmpty) ...[
            const SectionHeader('Ideas'),
            for (final i in ideas)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  child: Row(children: [
                    const Icon(Icons.lightbulb_outline_rounded, color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(child: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _num(String v, String l) => Column(children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]);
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
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await confirmDialog(context, 'Delete project?', 'Tasks are kept but unlinked from this project.')) {
                  if (!context.mounted) return;
                  await context.read<WorkStore>().deleteProject(widget.project!);
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            ),
          Padding(padding: const EdgeInsets.only(right: 8), child: FilledButton(onPressed: _save, child: const Text('Save'))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(controller: _name, autofocus: widget.project == null, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Project name')),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLines: 3, minLines: 2, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 12),
          TextField(controller: _link, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Repo / link', prefixIcon: Icon(Icons.link_rounded))),
          const SectionHeader('AI context'),
          TextField(
            controller: _ctx,
            maxLines: 8,
            minLines: 4,
            decoration: const InputDecoration(
              hintText: 'Tech stack, architecture, goals, conventions, decisions… The AI uses this whenever you work on this project.',
            ),
          ),
          const SectionHeader('Color'),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in AppColors.projectPalette)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: _color == c ? AppColors.text : Colors.transparent, width: 2.5),
                  ),
                  child: _color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SectionHeader('Status'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'active', label: Text('Active')),
              ButtonSegment(value: 'paused', label: Text('Paused')),
              ButtonSegment(value: 'completed', label: Text('Completed')),
            ],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
          const SectionHeader('Deadline'),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: Text(_deadline == null ? 'No deadline' : fmtDate(_deadline!)),
              trailing: _deadline == null ? null : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _deadline = null)),
              onTap: () async {
                final now = DateTime.now();
                final d = await showDatePicker(context: context, initialDate: _deadline ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 5));
                if (d != null) setState(() => _deadline = d);
              },
            ),
          ),
        ],
      ),
    );
  }
}
