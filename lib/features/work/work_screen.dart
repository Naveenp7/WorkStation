import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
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
  static const _labels = ['Tasks', 'Projects', 'Schedule', 'Journal', 'Ideas'];
  static const _fabLabels = ['New task', 'New project', 'Time block', 'Write today', 'New idea'];

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'work-fab',
        onPressed: _fab,
        icon: const Icon(Ic.add, size: 20),
        label: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, axis: Axis.horizontal, child: c)),
          child: Text(_fabLabels[_tabs.index], key: ValueKey(_tabs.index)),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          PageHeader('Work', actions: [
            HeaderButton(Ic.insights, tooltip: 'Insights', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen()))),
            HeaderButton(Ic.focus, tooltip: 'Focus timer', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FocusScreen()))),
          ]),
          Container(
            height: 40,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: EdgeInsets.zero,
              labelPadding: const EdgeInsets.symmetric(horizontal: 16),
              indicatorSize: TabBarIndicatorSize.tab,
              splashBorderRadius: BorderRadius.circular(99),
              indicator: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(99)),
              labelColor: AppColors.onInk,
              unselectedLabelColor: AppColors.muted,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
              tabs: [for (final l in _labels) Tab(text: l, height: 38)],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [TasksTab(), ProjectsTab(), ScheduleTab(), JournalTab(), IdeasTab()],
            ),
          ),
        ]),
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
  bool _busy = false;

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
    setState(() => _busy = true);
    try {
      final n = await context.read<WorkStore>().aiPrioritize();
      if (mounted) toast(context, n == 0 ? 'Priorities already look right' : 'Re-prioritized $n tasks');
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _extract() async {
    final text = await promptText(context, 'Turn text into tasks',
        hint: 'Paste meeting notes, a message or a brain dump', maxLines: 8, action: 'Create tasks');
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final list = await context.read<WorkStore>().aiExtractTasks(text);
      if (mounted) toast(context, list.isEmpty ? 'No tasks found in that text' : 'Created ${list.length} tasks');
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    final searching = _query.isNotEmpty;
    var list = switch (_filter) {
      'today' => work.todayTasks.where((t) => !t.isOverdue).toList(),
      'upcoming' => work.upcomingTasks,
      'inbox' => work.inboxTasks,
      'done' => work.doneTasks,
      _ => work.openTasks,
    };
    if (searching) {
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
      'done': 0,
    };
    final showPlan = _filter == 'today' && !searching && work.dailyPlan.isNotEmpty && work.dailyPlanDate != null && sameDay(work.dailyPlanDate!, DateTime.now());
    final doneToday = work.completedOn(DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        const QuickAddBar(),
        const SizedBox(height: 12),
        ChipRow(children: [
          for (final f in const [('today', 'Today'), ('upcoming', 'Upcoming'), ('inbox', 'No date'), ('all', 'All'), ('done', 'Done')])
            SelectChip(
              label: f.$2,
              count: counts[f.$1],
              selected: _filter == f.$1 && !searching,
              onTap: () => setState(() {
                _filter = f.$1;
                _query = '';
              }),
            ),
          SelectChip(
            label: searching ? '“$_query”' : 'Search',
            icon: Ic.search,
            selected: searching,
            onTap: () async {
              final q = await promptText(context, 'Search tasks', initial: _query, action: 'Search');
              if (q != null) setState(() => _query = q.trim());
            },
          ),
        ]),
        if (hasKey && !searching && _filter != 'done') ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              AiButton(label: 'Plan my day', compact: true, loading: _planning, onPressed: _plan, icon: Ic.plan),
              const SizedBox(width: 8),
              AiButton(label: 'Prioritize', compact: true, loading: _busy, onPressed: _prioritize, icon: Ic.sort),
              const SizedBox(width: 8),
              AiButton(label: 'From text', compact: true, onPressed: _busy ? null : _extract, icon: Ic.extract),
            ]),
          ),
        ],
        Swap(
          child: showPlan
              ? Padding(
                  key: const ValueKey('plan'),
                  padding: const EdgeInsets.only(top: 12),
                  child: AiResultCard(title: 'Plan for today · ${fmtTime(work.dailyPlanDate!)}', text: work.dailyPlan),
                )
              : const SizedBox(key: ValueKey('none'), width: double.infinity),
        ),
        if (_filter == 'today' && !searching && work.overdueTasks.isNotEmpty) ...[
          SectionHeader('Overdue  ${work.overdueTasks.length}'),
          FadeIn(child: TaskList(work.overdueTasks)),
        ],
        if (_filter == 'today' && !searching) SectionHeader(fmtDate(DateTime.now())) else const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: KeyedSubtree(
            key: ValueKey('$_filter$_query'),
            child: list.isEmpty
                ? EmptyState(
                    icon: _filter == 'done' ? Ic.check : Ic.task,
                    title: searching
                        ? 'No matching tasks'
                        : switch (_filter) {
                            'today' => work.overdueTasks.isEmpty ? 'Nothing due today' : 'Only overdue tasks left',
                            'done' => 'Nothing completed yet',
                            'inbox' => 'All tasks have a date',
                            _ => 'No tasks here',
                          },
                    message: searching ? 'Try a different word.' : 'Type in the box above. Dates, times and priority are picked up automatically.',
                  )
                : FadeIn(child: TaskList(list)),
          ),
        ),
        if (_filter == 'today' && !searching && doneToday.isNotEmpty) ...[
          SectionHeader('Completed  ${doneToday.length}'),
          TaskList(doneToday),
        ],
      ],
    );
  }
}
