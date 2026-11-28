import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/brain_store.dart';
import '../../stores/ops_store.dart';
import '../../stores/work_store.dart';
import '../brain/brain_screen.dart';
import '../brain/capture.dart';
import '../settings/settings_screen.dart';
import '../shell.dart';
import '../standby/standby_screen.dart';
import '../work/focus_screen.dart';
import '../work/journal.dart';
import '../work/task_editor.dart';
import '../work/task_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _planning = false;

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

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsStore>();
    final work = context.watch<WorkStore>();
    final brain = context.watch<BrainStore>();
    final shell = AppShell.of(context);
    final now = DateTime.now();
    final todayList = work.todayTasks;
    final doneToday = work.completedOn(now).length;
    final totalToday = todayList.length + doneToday;
    final upcoming = work.events.where((e) => e.end.isAfter(now) && sameDay(e.start, now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final planToday = work.dailyPlan.isNotEmpty && work.dailyPlanDate != null && sameDay(work.dailyPlanDate!, now);
    final name = settings.userName.isNotEmpty ? settings.userName.split(' ').first : '';
    final focusList = {...work.overdueTasks, ...todayList}.take(5).toList();

    final body = <Widget>[
      if (!settings.hasKey) ...[
        NoKeyBanner(onOpenSettings: () => _push(const SettingsScreen())),
        const SizedBox(height: 12),
      ],
      // ─── Day summary ───
      AppCard(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (totalToday == 0)
              Text('A clear day', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, letterSpacing: -0.9, color: AppColors.text, height: 1.1))
            else ...[
              AnimatedCount(doneToday, style: TextStyle(fontSize: 40, fontWeight: FontWeight.w600, letterSpacing: -1.6, color: AppColors.text, height: 1)),
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4),
                child: Text(' of $totalToday done today', style: TextStyle(fontSize: 15, color: AppColors.muted, fontWeight: FontWeight.w500)),
              ),
            ],
            const Spacer(),
            if (work.overdueTasks.isNotEmpty) Pill('${work.overdueTasks.length} overdue', color: AppColors.danger),
          ]),
          const SizedBox(height: 14),
          UsageBar(totalToday == 0 ? 0 : doneToday / totalToday, color: AppColors.accent, height: 6),
          const SizedBox(height: 16),
          Row(children: [
            _MiniStat(label: 'Focus', value: fmtMinutes(work.focusMinutesOn(now))),
            _MiniStat(label: 'Streak', value: '${work.streak} ${work.streak == 1 ? 'day' : 'days'}'),
            _MiniStat(label: 'Open tasks', value: '${work.openTasks.length}'),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      // ─── Quick actions ───
      Row(children: [
        _Quick(Ic.add, 'Task', () => _push(const TaskEditorScreen())),
        _Quick(Ic.focus, 'Focus', () => _push(const FocusScreen())),
        _Quick(Ic.journal, 'Journal', () => _push(JournalEditorScreen(date: today))),
        _Quick(Ic.box, 'Capture', () => showCaptureSheet(context)),
      ]),
      // ─── Plan ───
      if (settings.hasKey) ...[
        const SizedBox(height: 12),
        Swap(
          child: planToday
              ? AiResultCard(
                  key: const ValueKey('plan'),
                  title: 'Plan for today · ${fmtTime(work.dailyPlanDate!)}',
                  text: work.dailyPlan,
                  actions: [AiButton(label: 'Re-plan', compact: true, loading: _planning, onPressed: _plan, icon: Ic.refresh)],
                )
              : AppCard(
                  key: const ValueKey('noplan'),
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Plan your day', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.text)),
                        const SizedBox(height: 3),
                        Text('A time-blocked plan built from your tasks and calendar.',
                            style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.35)),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    AiButton(label: 'Plan', primary: true, compact: true, loading: _planning, onPressed: _plan, icon: Ic.plan),
                  ]),
                ),
        ),
      ],
      // ─── Up next ───
      if (upcoming.isNotEmpty) ...[
        const SectionHeader('Up next'),
        AppCard(
          child: Row(children: [
            Container(width: 3, height: 38, decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(upcoming.first.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
                const SizedBox(height: 2),
                Text('${fmtTime(upcoming.first.start)} – ${fmtTime(upcoming.first.end)}', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            if (upcoming.first.start.isBefore(now))
              const Row(mainAxisSize: MainAxisSize.min, children: [PulseDot(AppColors.success, size: 7), Text(' Now', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w600))])
            else
              Pill('in ${fmtMinutes(upcoming.first.start.difference(now).inMinutes)}'),
          ]),
        ),
      ],
      // ─── Tasks ───
      SectionHeader('Focus today', action: 'All tasks', onAction: () => shell?.go(1)),
      if (focusList.isEmpty)
        AppCard(
          onTap: () => _push(const TaskEditorScreen()),
          child: Row(children: [
            Icon(Ic.task, color: AppColors.faint),
            const SizedBox(width: 12),
            Expanded(child: Text('Nothing due today. Add a task or pull one from your backlog.', style: TextStyle(color: AppColors.muted, fontSize: 14))),
          ]),
        )
      else
        TaskList(focusList),
      // ─── PC ───
      SectionHeader('Your PC', action: 'Open', onAction: () => shell?.go(3)),
      const _DesktopCard(),
      // ─── Vault ───
      SectionHeader('Vault', action: brain.items.isEmpty ? null : 'See all', onAction: () => shell?.go(4)),
      Row(children: [
        _Quick(Ic.note, 'Note', () => _push(const BrainEditorScreen(type: 'note'))),
        _Quick(Ic.mic, 'Voice', () => _push(const VoiceRecorderScreen())),
        _Quick(Ic.camera, 'Photo', () => captureImage(context, ImageSource.camera)),
        _Quick(Ic.link, 'Link', () => _push(const BrainEditorScreen(type: 'link'))),
      ]),
      if (brain.items.isNotEmpty) ...[
        const SizedBox(height: 10),
        BrainList(brain.items.take(3).toList()),
      ],
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            PageHeader(
              '${greeting()}${name.isNotEmpty ? ', $name' : ''}',
              eyebrow: DateFormat('EEEE, d MMMM').format(now),
              actions: [
                HeaderButton(Ic.standby, tooltip: 'Standby', onTap: () => StandbyScreen.open(context)),
                HeaderButton(Ic.settings, tooltip: 'Settings', onTap: () => _push(const SettingsScreen())),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: staggered(body)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.text, letterSpacing: -0.3)),
          const SizedBox(height: 1),
          Text(label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      );
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: AppCard(
            radius: 18,
            padding: const EdgeInsets.symmetric(vertical: 14),
            onTap: onTap,
            child: Column(children: [
              Icon(icon, size: 22, color: AppColors.text),
              const SizedBox(height: 7),
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.text)),
            ]),
          ),
        ),
      );
}

class _DesktopCard extends StatelessWidget {
  const _DesktopCard();
  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final shell = AppShell.of(context);
    final d = ops.active;
    if (d == null) {
      return AppCard(
        onTap: () => shell?.go(3),
        child: Row(children: [
          Icon(Ic.pc, color: AppColors.text),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Connect your PC', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
              const SizedBox(height: 2),
              Text('See CPU, memory and dev servers live.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          Icon(Ic.chevron, size: 16, color: AppColors.faint),
        ]),
      );
    }
    final s = ops.stats;
    final online = ops.online && s != null;
    return AppCard(
      onTap: () => shell?.go(3),
      child: Column(children: [
        Row(children: [
          if (online) const PulseDot(AppColors.success, size: 7) else Dot(AppColors.faint, size: 7),
          const SizedBox(width: 8),
          Expanded(child: Text(d.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text))),
          Text(online ? 'up ${fmtDuration((s['uptime'] as num).toInt())}' : (ops.state == ConnState.connecting ? 'Connecting…' : 'Offline'),
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ]),
        if (online) ...[
          const SizedBox(height: 16),
          Row(children: [
            _metric('CPU', (s['cpu']['percent'] as num).toDouble()),
            const SizedBox(width: 14),
            _metric('Memory', (s['mem']['percent'] as num).toDouble()),
            if ((s['gpus'] as List).isNotEmpty) ...[
              const SizedBox(width: 14),
              _metric('GPU', (((s['gpus'] as List).first['util'] as num?) ?? 0).toDouble()),
            ],
          ]),
        ],
      ]),
    );
  }

  Widget _metric(String l, double v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(l, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const Spacer(),
            AnimatedCount(v, format: (x) => '${x.round()}%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
          ]),
          const SizedBox(height: 6),
          UsageBar(v / 100, height: 5),
        ]),
      );
}
