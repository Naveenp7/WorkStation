import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';

const ideaStatuses = {
  'spark': ('Spark', AppColors.warning, Icons.bolt_rounded),
  'exploring': ('Exploring', AppColors.info, Icons.travel_explore_rounded),
  'building': ('Building', AppColors.success, Icons.construction_rounded),
  'shelved': ('Shelved', AppColors.muted, Icons.inventory_2_outlined),
};

class IdeasTab extends StatefulWidget {
  const IdeasTab({super.key});
  @override
  State<IdeasTab> createState() => _IdeasTabState();
}

class _IdeasTabState extends State<IdeasTab> {
  String? _status;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final list = work.ideas.where((i) => _status == null || i.status == _status).toList();
    if (work.ideas.isEmpty) {
      return EmptyState(
        icon: Icons.lightbulb_outline_rounded,
        title: 'Capture ideas',
        message: 'Side projects, features, refactors, startup thoughts. AI expands any idea into an MVP plan.',
        actionLabel: 'New idea',
        onAction: () => openIdeaEditor(context),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text('All ${work.ideas.length}'), selected: _status == null, onSelected: (_) => setState(() => _status = null)),
            ),
            for (final s in ideaStatuses.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s.value.$1),
                  selected: _status == s.key,
                  onSelected: (_) => setState(() => _status = s.key),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        for (final i in list) _IdeaCard(i),
      ],
    );
  }
}

class _IdeaCard extends StatelessWidget {
  final Idea idea;
  const _IdeaCard(this.idea);
  @override
  Widget build(BuildContext context) {
    final st = ideaStatuses[idea.status] ?? ideaStatuses['spark']!;
    final p = context.read<WorkStore>().projectById(idea.projectId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IdeaDetailScreen(ideaId: idea.id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Pill(st.$1, color: st.$2, icon: st.$3),
            if (p != null) ...[const SizedBox(width: 6), Pill(p.name, color: Color(p.color))],
            const Spacer(),
            if (idea.aiExpansion.isNotEmpty) const Icon(Icons.auto_awesome, size: 16, color: AppColors.violet),
            const SizedBox(width: 6),
            Text(timeAgo(idea.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          Text(idea.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
          if (idea.body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(idea.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, height: 1.4)),
          ],
          if (idea.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [for (final t in idea.tags) Text('#$t', style: const TextStyle(color: AppColors.violet, fontSize: 12.5))]),
          ],
        ]),
      ),
    );
  }
}

class IdeaDetailScreen extends StatefulWidget {
  final String ideaId;
  const IdeaDetailScreen({super.key, required this.ideaId});
  @override
  State<IdeaDetailScreen> createState() => _IdeaDetailScreenState();
}

class _IdeaDetailScreenState extends State<IdeaDetailScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final idx = work.ideas.indexWhere((i) => i.id == widget.ideaId);
    if (idx < 0) return const Scaffold(body: Center(child: Text('Idea deleted')));
    final idea = work.ideas[idx];
    final hasKey = context.read<GeminiService>().ready;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Idea'),
        actions: [
          IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => openIdeaEditor(context, idea: idea)),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              if (await confirmDialog(context, 'Delete idea?', '"${idea.title}" will be removed.')) {
                await work.deleteIdea(idea);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Text(idea.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in ideaStatuses.entries)
              ChoiceChip(
                avatar: Icon(s.value.$3, size: 16, color: s.value.$2),
                label: Text(s.value.$1),
                selected: idea.status == s.key,
                onSelected: (_) {
                  idea.status = s.key;
                  work.saveIdea(idea);
                },
              ),
          ]),
          if (idea.body.isNotEmpty) ...[
            const SizedBox(height: 16),
            AppCard(child: SelectableText(idea.body, style: const TextStyle(height: 1.5))),
          ],
          const SizedBox(height: 16),
          if (hasKey)
            AiButton(
              label: idea.aiExpansion.isEmpty ? 'Expand into a plan' : 'Regenerate plan',
              loading: _busy,
              onPressed: () async {
                setState(() => _busy = true);
                try {
                  await work.aiExpandIdea(idea);
                } on GeminiException catch (e) {
                  if (context.mounted) toast(context, e.message, error: true);
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
            ),
          if (idea.aiExpansion.isNotEmpty) ...[
            const SizedBox(height: 12),
            AiResultCard(title: 'Idea plan', text: idea.aiExpansion),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_task_rounded),
            label: const Text('Turn into a task'),
            onPressed: () async {
              await work.saveTask(TaskItem(title: idea.title, notes: idea.body, projectId: idea.projectId, tags: idea.tags));
              idea.status = 'building';
              await work.saveIdea(idea);
              if (context.mounted) toast(context, 'Task created');
            },
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Turn into a project'),
            onPressed: () async {
              final p = Project(name: idea.title, description: idea.body, context: idea.aiExpansion);
              await work.saveProject(p);
              idea
                ..projectId = p.id
                ..status = 'building';
              await work.saveIdea(idea);
              if (context.mounted) toast(context, 'Project "${p.name}" created');
            },
          ),
        ],
      ),
    );
  }
}

Future<void> openIdeaEditor(BuildContext context, {Idea? idea}) => showAppSheet(context, _IdeaEditor(idea: idea));

class _IdeaEditor extends StatefulWidget {
  final Idea? idea;
  const _IdeaEditor({this.idea});
  @override
  State<_IdeaEditor> createState() => _IdeaEditorState();
}

class _IdeaEditorState extends State<_IdeaEditor> {
  late final _title = TextEditingController(text: widget.idea?.title ?? '');
  late final _body = TextEditingController(text: widget.idea?.body ?? '');
  late final _tags = TextEditingController(text: widget.idea?.tags.join(', ') ?? '');
  late String? _project = widget.idea?.projectId;

  @override
  Widget build(BuildContext context) {
    final work = context.read<WorkStore>();
    return SheetScaffold(
      title: widget.idea == null ? 'New idea' : 'Edit idea',
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _title, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'The idea in one line')),
          const SizedBox(height: 10),
          TextField(controller: _body, maxLines: 6, minLines: 3, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Details, why, who it\'s for…')),
          const SizedBox(height: 10),
          TextField(controller: _tags, decoration: const InputDecoration(hintText: 'Tags (comma separated)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            initialValue: work.projectById(_project) == null ? null : _project,
            decoration: const InputDecoration(labelText: 'Project'),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final p in work.projects) DropdownMenuItem(value: p.id, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => _project = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (_title.text.trim().isEmpty) return;
              final i = widget.idea ?? Idea(title: '');
              i
                ..title = _title.text.trim()
                ..body = _body.text.trim()
                ..tags = parseTags(_tags.text)
                ..projectId = _project;
              await work.saveIdea(i);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save idea'),
          ),
        ]),
      ),
    );
  }
}
