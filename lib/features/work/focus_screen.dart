import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/notifications.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';

class FocusScreen extends StatefulWidget {
  final TaskItem? task;
  const FocusScreen({super.key, this.task});
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  TaskItem? _task;
  late int _minutes;
  bool _isBreak = false;
  DateTime? _endsAt;
  Duration? _pausedRemaining;
  DateTime? _sessionStart;
  Timer? _ticker;
  int _completedRounds = 0;

  bool get _running => _endsAt != null;
  bool get _paused => _pausedRemaining != null;

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _minutes = context.read<SettingsStore>().focusMinutes;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration get _remaining {
    if (_paused) return _pausedRemaining!;
    if (_endsAt == null) return Duration(minutes: _minutes);
    final r = _endsAt!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  void _start() {
    final total = Duration(minutes: _minutes);
    final remaining = _paused ? _pausedRemaining! : total;
    _sessionStart ??= DateTime.now();
    setState(() {
      _endsAt = DateTime.now().add(remaining);
      _pausedRemaining = null;
    });
    Notifier.instance.schedule('focus-timer', _isBreak ? 'Break over' : 'Focus session complete',
        _isBreak ? 'Time to get back to work.' : 'Great work${_task != null ? ' on "${_task!.title}"' : ''}! Take a break.', _endsAt!);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_remaining == Duration.zero) {
        _complete();
      } else {
        setState(() {});
      }
    });
  }

  void _pause() {
    _ticker?.cancel();
    Notifier.instance.cancel('focus-timer');
    setState(() {
      _pausedRemaining = _remaining;
      _endsAt = null;
    });
  }

  Future<void> _complete({bool early = false}) async {
    _ticker?.cancel();
    Notifier.instance.cancel('focus-timer');
    HapticFeedback.heavyImpact();
    final work = context.read<WorkStore>();
    final settings = context.read<SettingsStore>();
    if (!_isBreak) {
      final elapsed = early
          ? (Duration(minutes: _minutes) - _remaining).inMinutes
          : _minutes;
      if (elapsed >= 1) {
        await work.logFocus(FocusSession(
            taskId: _task?.id, label: _task?.title ?? 'Focus', start: _sessionStart ?? DateTime.now(), minutes: elapsed));
      }
      _completedRounds++;
      if (mounted && !early) toast(context, 'Logged $elapsed min of focus 🎯');
    }
    setState(() {
      _isBreak = !_isBreak && !early;
      _minutes = _isBreak ? settings.breakMinutes : settings.focusMinutes;
      _endsAt = null;
      _pausedRemaining = null;
      _sessionStart = null;
    });
  }

  void _reset() {
    _ticker?.cancel();
    Notifier.instance.cancel('focus-timer');
    setState(() {
      _endsAt = null;
      _pausedRemaining = null;
      _sessionStart = null;
    });
  }

  Future<void> _chooseTask() async {
    final work = context.read<WorkStore>();
    final picked = await showAppSheet<TaskItem?>(
      context,
      SheetScaffold(
        title: 'Focus on…',
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.blur_on_rounded),
              title: const Text('No specific task'),
              onTap: () => Navigator.pop(context, null),
            ),
            for (final t in work.openTasks.take(40))
              ListTile(
                leading: Icon(Icons.circle_outlined, color: AppColors.priority(t.priority), size: 20),
                title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: t.due != null ? Text(fmtDayTime(t.due!, withTime: t.hasTime)) : null,
                onTap: () => Navigator.pop(context, t),
              ),
          ],
        ),
      ),
    );
    if (mounted) setState(() => _task = picked);
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final total = Duration(minutes: _minutes).inSeconds;
    final rem = _remaining.inSeconds;
    final progress = total == 0 ? 0.0 : 1 - rem / total;
    final color = _isBreak ? AppColors.success : AppColors.primary;
    final mm = (rem ~/ 60).toString().padLeft(2, '0');
    final ss = (rem % 60).toString().padLeft(2, '0');
    final todayMin = work.focusMinutesOn(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: Text(_isBreak ? 'Break' : 'Focus')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              AppCard(
                onTap: _running ? null : _chooseTask,
                child: Row(children: [
                  IconBadge(Icons.track_changes_rounded, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Working on', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                      Text(_task?.title ?? 'Tap to choose a task',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  if (!_running) const Icon(Icons.unfold_more_rounded, color: AppColors.muted),
                ]),
              ),
              const Spacer(),
              SizedBox(
                width: 260,
                height: 260,
                child: CustomPaint(
                  painter: _RingPainter(progress, color),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$mm:$ss',
                          style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: -2, fontFeatures: [FontFeature.tabularFigures()])),
                      Text(_isBreak ? 'Recharge' : (_running ? 'Stay focused' : (_paused ? 'Paused' : 'Ready')),
                          style: const TextStyle(color: AppColors.muted)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (!_running && !_paused)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in _isBreak ? [3, 5, 10, 15] : [15, 25, 45, 60, 90])
                      ChoiceChip(
                        label: Text('$m min'),
                        selected: _minutes == m,
                        onSelected: (_) => setState(() => _minutes = m),
                      ),
                  ],
                ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_running || _paused)
                    IconButton.filledTonal(
                      iconSize: 28,
                      onPressed: _reset,
                      icon: const Icon(Icons.restart_alt_rounded),
                    ),
                  const SizedBox(width: 20),
                  SizedBox(
                    width: 84,
                    height: 84,
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const CircleBorder(), backgroundColor: color, padding: EdgeInsets.zero),
                      onPressed: _running ? _pause : _start,
                      child: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 42),
                    ),
                  ),
                  const SizedBox(width: 20),
                  if (_running || _paused)
                    IconButton.filledTonal(
                      iconSize: 28,
                      tooltip: 'Finish now',
                      onPressed: () => _complete(early: true),
                      icon: const Icon(Icons.stop_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _stat('Today', fmtMinutes(todayMin)),
                  _stat('Rounds', '$_completedRounds'),
                  _stat('Streak', '${work.streak}d'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String l, String v) => Column(children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]);
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RingPainter(this.progress, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 10;
    final bg = Paint()
      ..color = color.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14;
    canvas.drawCircle(c, r, bg);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2, 2 * pi * progress.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}
