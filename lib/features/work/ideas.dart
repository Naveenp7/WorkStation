import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/work_store.dart';

Map<String, (String, Color)> get ideaStatuses => {
      'spark': ('New', AppColors.amber),
      'exploring': ('Exploring', AppColors.blue),
      'building': ('Building', AppColors.green),
      'shelved': ('Shelved', AppColors.faint),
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
        icon: Ic.idea,
        title: 'Keep your ideas here',
        message: 'Side projects, features, refactors. Turn any idea into a plan, a task or a project later.',
        actionLabel: 'New idea',
        onAction: () => openIdeaEditor(context),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        ChipRow(children: [
          SelectChip(label: 'All', count: work.ideas.length, selected: _status == null, onTap: () => setState(() => _status = null)),
          for (final s in ideaStatuses.entries)
            SelectChip(label: s.value.$1, count: work.ideas.where((i) => i.status == s.key).length, selected: _status == s.key, onTap: () => setState(() => _status = s.key)),
        ]),
        const SizedBox(height: 12),
        ...staggered([for (final i in list) _IdeaCard(i)]),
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
            Pill(st.$1, color: st.$2),
            if (p != null) ...[const SizedBox(width: 6), Pill(p.name)],
            const Spacer(),
            Text(timeAgo(idea.createdAt), style: TextStyle(color: AppColors.faint, fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          Text(idea.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, color: AppColors.text, letterSpacing: -0.2)),
          if (idea.body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(idea.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14)),
          ],
          if (idea.tags.isNotEmpty || idea.aiExpansion.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final t in idea.tags) Text('#$t', style: TextStyle(color: AppColors.faint, fontSize: 12.5)),
              if (idea.aiExpansion.isNotEmpty) Text('Has plan', style: TextStyle(color: AppColors.accent, fontSize: 12.5, fontWeight: FontWeight.w500)),
            ]),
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
    if (idx < 0) return const Scaffold(body: SizedBox());
    final idea = work.ideas[idx];
    final hasKey = context.read<GeminiService>().ready;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(icon: const Icon(Ic.edit, size: 21), onPressed: () => openIdeaEditor(context, idea: idea)),
          IconButton(
            icon: const Icon(Ic.trash, size: 21),
            onPressed: () async {
              if (await confirmDialog(context, 'Delete idea?', '“${idea.title}” will be removed.')) {
                await work.deleteIdea(idea);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(idea.title, style: Theme.of(context).textTheme.headlineSmall),
          ),
          const SizedBox(height: 14),
          ChipRow(children: [
            for (final s in ideaStatuses.entries)
              SelectChip(
                label: s.value.$1,
                selected: idea.status == s.key,
                onTap: () {
                  idea.status = s.key;
                  work.saveIdea(idea);
                },
              ),
          ]),
          if (idea.body.isNotEmpty) ...[
            const SizedBox(height: 14),
            AppCard(child: SelectableText(idea.body, style: TextStyle(height: 1.55, fontSize: 15, color: AppColors.text))),
          ],
          const SizedBox(height: 14),
          if (hasKey)
            AiButton(
              label: idea.aiExpansion.isEmpty ? 'Turn into a plan' : 'Rewrite plan',
              icon: Ic.rocket,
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
          Swap(
            child: idea.aiExpansion.isEmpty
                ? const SizedBox(key: ValueKey('n'), width: double.infinity)
                : Padding(key: ValueKey(idea.aiExpansion), padding: const EdgeInsets.only(top: 12), child: AiResultCard(title: 'Plan', text: idea.aiExpansion)),
          ),
          const SectionHeader('Next step'),
          ListGroup(children: [
            ListRow(
              icon: Ic.task,
              title: 'Make it a task',
              chevron: true,
              onTap: () async {
                await work.saveTask(TaskItem(title: idea.title, notes: idea.body, projectId: idea.projectId, tags: idea.tags));
                idea.status = 'building';
                await work.saveIdea(idea);
                if (context.mounted) toast(context, 'Task created');
              },
            ),
            ListRow(
              icon: Ic.folder,
              title: 'Make it a project',
              chevron: true,
              onTap: () async {
                final p = Project(name: idea.title, description: idea.body, context: idea.aiExpansion);
                await work.saveProject(p);
                idea
                  ..projectId = p.id
                  ..status = 'building';
                await work.saveIdea(idea);
                if (context.mounted) toast(context, 'Project “${p.name}” created');
              },
            ),
          ]),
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
          TextField(controller: _title, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(suffixIcon: MicButton(controller: _title), hintText: 'The idea in one line')),
          const SizedBox(height: 10),
          TextField(controller: _body, maxLines: 6, minLines: 3, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(suffixIcon: MicButton(controller: _body), hintText: 'Details — why, who it’s for')),
          const SizedBox(height: 10),
          TextField(controller: _tags, decoration: InputDecoration(suffixIcon: MicButton(controller: _tags), hintText: 'Tags, comma separated')),
          const SizedBox(height: 10),
          ListGroup(children: [
            ListRow(
              icon: Ic.folder,
              title: 'Project',
              value: work.projectById(_project)?.name ?? 'None',
              chevron: true,
              onTap: () async {
                final r = await pickOption<String?>(context, 'Project', [(null, 'None'), for (final p in work.projects) (p.id, p.name)], _project);
                if (r != null) setState(() => _project = r.value);
              },
            ),
          ]),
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
