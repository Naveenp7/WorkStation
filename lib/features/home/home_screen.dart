import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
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
    final nextEvent = work.events.where((e) => e.end.isAfter(now)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final planToday = work.dailyPlan.isNotEmpty && work.dailyPlanDate != null && sameDay(work.dailyPlanDate!, now);
    final name = settings.userName.isNotEmpty ? settings.userName.split(' ').first : '';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(DateFormat('EEEE, d MMMM').format(now).toUpperCase(),
                      style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  const SizedBox(height: 2),
                  Text('${greeting()}${name.isNotEmpty ? ', $name' : ''}',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.7)),
                ]),
              ),
              IconButton.outlined(
                style: IconButton.styleFrom(side: const BorderSide(color: AppColors.border), backgroundColor: Colors.white),
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ]),
            const SizedBox(height: 16),
            if (!settings.hasKey) ...[
              NoKeyBanner(onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
              const SizedBox(height: 12),
            ],

            // ─── Today progress ───
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                RingGauge(
                  value: totalToday == 0 ? 0 : doneToday / totalToday,
                  label: 'today',
                  center: totalToday == 0 ? '–' : '$doneToday/$totalToday',
                  size: 76,
                  color: AppColors.success,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      totalToday == 0
                          ? 'No tasks due today'
                          : todayList.isEmpty
                              ? 'All done for today 🎉'
                              : '${todayList.length} task${todayList.length > 1 ? 's' : ''} left today',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    _miniStat(Icons.timer_outlined, '${fmtMinutes(work.focusMinutesOn(now))} focused', AppColors.primary),
                    _miniStat(Icons.local_fire_department_rounded, '${work.streak}-day streak', AppColors.warning),
                    if (work.overdueTasks.isNotEmpty) _miniStat(Icons.error_outline_rounded, '${work.overdueTasks.length} overdue', AppColors.danger),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),

            // ─── Quick actions ───
            Row(children: [
              _quick(Icons.add_task_rounded, 'Task', AppColors.work, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TaskEditorScreen()))),
              _quick(Icons.timer_rounded, 'Focus', AppColors.success, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FocusScreen()))),
              _quick(Icons.edit_note_rounded, 'Journal', AppColors.warning, () => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: today)))),
              _quick(Icons.bolt_rounded, 'Capture', AppColors.brain, () => showCaptureSheet(context)),
            ]),

            // ─── AI plan ───
            if (settings.hasKey) ...[
              const SizedBox(height: 12),
              if (planToday)
                AiResultCard(title: 'Today\'s plan · ${fmtTime(work.dailyPlanDate!)}', text: work.dailyPlan, actions: [
                  AiButton(label: 'Re-plan', compact: true, loading: _planning, onPressed: _plan, icon: Icons.refresh_rounded),
                ])
              else
                AiButton(label: 'Plan my day with AI', loading: _planning, onPressed: _plan, icon: Icons.wb_sunny_rounded),
            ],

            // ─── Next event ───
            if (nextEvent.isNotEmpty && sameDay(nextEvent.first.start, now)) ...[
              const SectionHeader('Up next'),
              AppCard(
                child: Row(children: [
                  const IconBadge(Icons.event_rounded, color: AppColors.info),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(nextEvent.first.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${fmtTime(nextEvent.first.start)} – ${fmtTime(nextEvent.first.end)}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ]),
                  ),
                  if (nextEvent.first.start.isBefore(now)) const Pill('Now', color: AppColors.success, filled: true)
                  else Pill('in ${fmtMinutes(nextEvent.first.start.difference(now).inMinutes)}', color: AppColors.info),
                ]),
              ),
            ],

            // ─── Focus list ───
            SectionHeader('Focus today', action: 'All tasks', onAction: () => shell?.go(1)),
            if (work.overdueTasks.isEmpty && todayList.isEmpty)
              AppCard(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TaskEditorScreen())),
                child: const Row(children: [
                  Icon(Icons.wb_twilight_rounded, color: AppColors.muted),
                  SizedBox(width: 12),
                  Expanded(child: Text('Nothing scheduled. Add a task or pick something from your backlog.', style: TextStyle(color: AppColors.muted))),
                ]),
              )
            else
              for (final t in {...work.overdueTasks, ...todayList}.take(5)) TaskTile(task: t),

            // ─── Desktop ───
            SectionHeader('Desktop', action: 'Open PocketOps', onAction: () => shell?.go(3)),
            const _DesktopCard(),

            // ─── Brain ───
            SectionHeader('BrainVault · ${brain.items.length}', action: 'Open', onAction: () => shell?.go(4)),
            Row(children: [
              _capture(Icons.sticky_note_2_rounded, 'Note', AppColors.primary,
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BrainEditorScreen(type: 'note')))),
              _capture(Icons.mic_rounded, 'Voice', AppColors.pink,
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceRecorderScreen()))),
              _capture(Icons.photo_camera_rounded, 'Photo', AppColors.teal, () => captureImage(context, ImageSource.camera)),
              _capture(Icons.link_rounded, 'Link', AppColors.info,
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BrainEditorScreen(type: 'link')))),
            ]),
            const SizedBox(height: 10),
            for (final i in brain.items.take(3)) BrainTile(item: i),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(IconData i, String t, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(children: [
          Icon(i, size: 15, color: c),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        ]),
      );

  Widget _quick(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: 12),
            onTap: onTap,
            child: Column(children: [
              IconBadge(icon, color: color, size: 38),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  Widget _capture(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10), backgroundColor: Colors.white),
            onPressed: onTap,
            child: Column(children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.text)),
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
        child: const Row(children: [
          IconBadge(Icons.desktop_windows_rounded, color: AppColors.ops),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Connect your PC', style: TextStyle(fontWeight: FontWeight.w700)),
              Text('Monitor CPU, RAM, GPU & dev servers live', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
      );
    }
    final s = ops.stats;
    final online = ops.online && s != null;
    return AppCard(
      onTap: () => shell?.go(3),
      child: Column(children: [
        Row(children: [
          const IconBadge(Icons.desktop_windows_rounded, color: AppColors.ops),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(online ? 'Online · up ${fmtDuration((s['uptime'] as num).toInt())}' : (ops.state == ConnState.connecting ? 'Connecting…' : 'Offline'),
                  style: TextStyle(color: online ? AppColors.success : AppColors.muted, fontSize: 13, fontWeight: FontWeight.w500)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
        if (online) ...[
          const SizedBox(height: 14),
          _bar('CPU', (s['cpu']['percent'] as num).toDouble()),
          _bar('RAM', (s['mem']['percent'] as num).toDouble()),
          if ((s['gpus'] as List).isNotEmpty) _bar('GPU', (((s['gpus'] as List).first['util'] as num?) ?? 0).toDouble()),
          const SizedBox(height: 4),
          Row(children: [
            Text('↑ ${fmtRate(s['net']['up'])}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(width: 14),
            Text('↓ ${fmtRate(s['net']['down'])}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const Spacer(),
            Text('${s['process_count']} processes', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ],
      ]),
    );
  }

  Widget _bar(String l, double v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(width: 38, child: Text(l, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
          Expanded(child: UsageBar(v / 100)),
          SizedBox(width: 44, child: Text('${v.round()}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
        ]),
      );
}
