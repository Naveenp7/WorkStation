import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';
import 'focus_screen.dart';
import 'ideas.dart';
import 'insights.dart';
import 'journal.dart';
import 'projects.dart';
import 'schedule.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

class WorkScreen extends StatefulWidget {
  const WorkScreen({super.key});
  @override
  State<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends State<WorkScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _fab() {
    switch (_tabs.index) {
      case 0:
        Navigator.push(context, MaterialPageRoute(builder: (_) => const TaskEditorScreen()));
      case 1:
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ProjectEditorScreen()));
      case 2:
        openEventEditor(context);
      case 3:
        Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: today)));
      case 4:
        openIdeaEditor(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Work'),
        actions: [
          IconButton(
            tooltip: 'Insights',
            icon: const Icon(Icons.insights_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())),
          ),
          IconButton(
            tooltip: 'Focus timer',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FocusScreen())),
          ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Tasks'),
            Tab(text: 'Projects'),
            Tab(text: 'Schedule'),
            Tab(text: 'Journal'),
            Tab(text: 'Ideas'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'work-fab',
        onPressed: _fab,
        child: const Icon(Icons.add_rounded),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [TasksTab(), ProjectsTab(), ScheduleTab(), JournalTab(), IdeasTab()],
      ),
    );
  }
}

class TasksTab extends StatefulWidget {
  const TasksTab({super.key});
  @override
  State<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<TasksTab> {
  String _filter = 'today';
  String _query = '';
  bool _planning = false;
  bool _prioritizing = false;

  Future<void> _plan() async {
    setState(() => _planning = true);
    try {
      await context.read<WorkStore>().generateDailyPlan();
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  Future<void> _prioritize() async {
    setState(() => _prioritizing = true);
    try {
      final n = await context.read<WorkStore>().aiPrioritize();
      if (mounted) toast(context, n == 0 ? 'Priorities already look right' : 'Updated priority of $n tasks');
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _prioritizing = false);
    }
  }

  Future<void> _extract() async {
    final text = await promptText(context, 'Extract tasks with AI',
        hint: 'Paste meeting notes, a message, a brain dump…', maxLines: 8, action: 'Extract');
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() => _prioritizing = true);
    try {
      final list = await context.read<WorkStore>().aiExtractTasks(text);
      if (mounted) toast(context, 'Created ${list.length} tasks');
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _prioritizing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    var list = switch (_filter) {
      'today' => work.todayTasks,
      'upcoming' => work.upcomingTasks,
      'inbox' => work.inboxTasks,
      'done' => work.doneTasks,
      _ => work.openTasks,
    };
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = work.tasks
          .where((t) => t.title.toLowerCase().contains(q) || t.notes.toLowerCase().contains(q) || t.tags.any((x) => x.contains(q)))
          .toList();
    }
    final counts = {
      'today': work.todayTasks.length,
      'upcoming': work.upcomingTasks.length,
      'inbox': work.inboxTasks.length,
      'all': work.openTasks.length,
      'done': work.doneTasks.length,
    };
    final showPlan = _filter == 'today' && work.dailyPlan.isNotEmpty && work.dailyPlanDate != null && sameDay(work.dailyPlanDate!, DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        const QuickAddBar(),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final f in [('today', 'Today'), ('upcoming', 'Upcoming'), ('inbox', 'Inbox'), ('all', 'All open'), ('done', 'Done')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${f.$2} ${counts[f.$1]! > 0 ? counts[f.$1] : ''}'.trim()),
                    selected: _filter == f.$1 && _query.isEmpty,
                    onSelected: (_) => setState(() {
                      _filter = f.$1;
                      _query = '';
                    }),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.search_rounded, size: 16),
                label: Text(_query.isEmpty ? 'Search' : '"$_query"'),
                onPressed: () async {
                  final q = await promptText(context, 'Search tasks', initial: _query, action: 'Search');
                  if (q != null) setState(() => _query = q.trim());
                },
              ),
            ],
          ),
        ),
        if (hasKey && _query.isEmpty && _filter != 'done') ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              AiButton(label: 'Plan my day', compact: true, loading: _planning, onPressed: _plan, icon: Icons.wb_sunny_rounded),
              const SizedBox(width: 8),
              AiButton(label: 'Prioritize', compact: true, loading: _prioritizing, onPressed: _prioritize, icon: Icons.sort_rounded),
              const SizedBox(width: 8),
              AiButton(label: 'Extract from text', compact: true, onPressed: _prioritizing ? null : _extract, icon: Icons.content_paste_go_rounded),
            ]),
          ),
        ],
        if (showPlan) ...[
          const SizedBox(height: 12),
          AiResultCard(
            title: 'Today\'s plan · ${fmtTime(work.dailyPlanDate!)}',
            text: work.dailyPlan,
          ),
        ],
        if (_filter == 'today' && _query.isEmpty && work.overdueTasks.isNotEmpty) ...[
          SectionHeader('Overdue · ${work.overdueTasks.length}'),
          for (final t in work.overdueTasks) TaskTile(task: t),
        ],
        if (_filter == 'today' && _query.isEmpty) SectionHeader('Today · ${fmtDate(DateTime.now())}') else const SizedBox(height: 14),
        if (list.where((t) => !(_filter == 'today' && _query.isEmpty && t.isOverdue)).isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 30),
            child: EmptyState(
              icon: _filter == 'done' ? Icons.emoji_events_outlined : Icons.task_alt_rounded,
              title: _query.isNotEmpty
                  ? 'No matching tasks'
                  : switch (_filter) {
                      'today' => 'Nothing due today',
                      'done' => 'No completed tasks yet',
                      'inbox' => 'Inbox zero',
                      _ => 'No tasks here',
                    },
              message: _query.isNotEmpty ? 'Try another search term.' : 'Use the bar above — natural language works, e.g. "Deploy API friday 3pm p2 #release".',
            ),
          )
        else
          for (final t in list.where((t) => !(_filter == 'today' && _query.isEmpty && t.isOverdue))) TaskTile(task: t),
        if (_filter == 'today' && _query.isEmpty && work.completedOn(DateTime.now()).isNotEmpty) ...[
          SectionHeader('Completed today · ${work.completedOn(DateTime.now()).length}'),
          for (final t in work.completedOn(DateTime.now())) TaskTile(task: t),
        ],
      ],
    );
  }
}

class PriorityLegend extends StatelessWidget {
  const PriorityLegend({super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final p in [1, 2, 3, 4]) ...[
          Icon(Icons.circle, size: 10, color: AppColors.priority(p)),
          const SizedBox(width: 4),
          Text('P$p', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(width: 10),
        ],
      ]);
}
