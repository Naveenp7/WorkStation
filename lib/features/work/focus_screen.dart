import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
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

class _FocusScreenState extends State<FocusScreen> with SingleTickerProviderStateMixin {
  TaskItem? _task;
  late int _minutes;
  bool _isBreak = false;
  DateTime? _endsAt;
  Duration? _pausedRemaining;
  DateTime? _sessionStart;
  Timer? _ticker;
  int _rounds = 0;
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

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
    _breath.dispose();
    super.dispose();
  }

  Duration get _remaining {
    if (_paused) return _pausedRemaining!;
    if (_endsAt == null) return Duration(minutes: _minutes);
    final r = _endsAt!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  void _start() {
    HapticFeedback.mediumImpact();
    final remaining = _paused ? _pausedRemaining! : Duration(minutes: _minutes);
    _sessionStart ??= DateTime.now();
    setState(() {
      _endsAt = DateTime.now().add(remaining);
      _pausedRemaining = null;
    });
    _breath.repeat(reverse: true);
    Notifier.instance.schedule('focus-timer', _isBreak ? 'Break is over' : 'Focus session complete',
        _isBreak ? 'Back to it.' : 'Nice work${_task != null ? ' on “${_task!.title}”' : ''}. Take a short break.', _endsAt!);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_remaining == Duration.zero) {
        _complete();
      } else {
        setState(() {});
      }
    });
  }

  void _pause() {
    HapticFeedback.selectionClick();
    _ticker?.cancel();
    _breath.stop();
    Notifier.instance.cancel('focus-timer');
    setState(() {
      _pausedRemaining = _remaining;
      _endsAt = null;
    });
  }

  Future<void> _complete({bool early = false}) async {
    _ticker?.cancel();
    _breath.stop();
    _breath.value = 0;
    Notifier.instance.cancel('focus-timer');
    HapticFeedback.heavyImpact();
    final work = context.read<WorkStore>();
    final settings = context.read<SettingsStore>();
    if (!_isBreak) {
      final elapsed = early ? (Duration(minutes: _minutes) - _remaining).inMinutes : _minutes;
      if (elapsed >= 1) {
        await work.logFocus(FocusSession(taskId: _task?.id, label: _task?.title ?? 'Focus', start: _sessionStart ?? DateTime.now(), minutes: elapsed));
        _rounds++;
        if (mounted) toast(context, 'Logged ${fmtMinutes(elapsed)} of focus');
      }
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
    _breath.stop();
    _breath.value = 0;
    Notifier.instance.cancel('focus-timer');
    setState(() {
      _endsAt = null;
      _pausedRemaining = null;
      _sessionStart = null;
    });
  }

  Future<void> _chooseTask() async {
    final work = context.read<WorkStore>();
    final r = await pickOption<String?>(context, 'Focus on', [
      (null, 'No specific task'),
      for (final t in work.openTasks.take(40)) (t.id, t.title),
    ], _task?.id);
    if (r != null && mounted) setState(() => _task = work.taskById(r.value));
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final total = Duration(minutes: _minutes).inMilliseconds;
    final rem = _remaining.inMilliseconds;
    final progress = total == 0 ? 0.0 : 1 - rem / total;
    final color = _isBreak ? AppColors.success : AppColors.accent;
    final secs = (rem / 1000).ceil();
    final mm = (secs ~/ 60).toString().padLeft(2, '0');
    final ss = (secs % 60).toString().padLeft(2, '0');

    return Scaffold(
      appBar: AppBar(title: Text(_isBreak ? 'Break' : 'Focus')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            children: [
              AppCard(
                onTap: _running ? null : _chooseTask,
                child: Row(children: [
                  Icon(Ic.target, color: AppColors.muted, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Working on', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      const SizedBox(height: 2),
                      Text(_task?.title ?? 'Choose a task (optional)',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  if (!_running) Icon(Ic.chevronDown, size: 16, color: AppColors.faint),
                ]),
              ),
              const Spacer(),
              AnimatedBuilder(
                animation: _breath,
                builder: (_, child) => Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: color.withValues(alpha: 0.10 + 0.12 * _breath.value), blurRadius: 40 + 30 * _breath.value, spreadRadius: 2),
                    ],
                  ),
                  child: child,
                ),
                child: CustomPaint(
                  painter: _RingPainter(progress, color, AppColors.surface2, AppColors.surface),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$mm:$ss',
                          style: TextStyle(
                              fontSize: 60,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -3,
                              color: AppColors.text,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          _isBreak ? 'Recharge' : (_running ? 'Stay with it' : (_paused ? 'Paused' : 'Ready when you are')),
                          key: ValueKey('$_running$_paused$_isBreak'),
                          style: TextStyle(color: AppColors.muted, fontSize: 14),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              AnimatedOpacity(
                opacity: !_running && !_paused ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: _running || _paused,
                  child: Wrap(spacing: 8, children: [
                    for (final m in _isBreak ? [3, 5, 10, 15] : [15, 25, 45, 60, 90])
                      SelectChip(label: '$m min', selected: _minutes == m, onTap: () => setState(() => _minutes = m)),
                  ]),
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _side(Ic.undo, 'Reset', _running || _paused ? _reset : null),
                  const SizedBox(width: 28),
                  GestureDetector(
                    onTap: _running ? _pause : _start,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                        child: Icon(_running ? Ic.pause : Ic.play, key: ValueKey(_running), size: 32, color: AppColors.onInk),
                      ),
                    ),
                  ),
                  const SizedBox(width: 28),
                  _side(Ic.stop, 'Finish', _running || _paused ? () => _complete(early: true) : null),
                ],
              ),
              const SizedBox(height: 28),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(children: [
                  _stat('Today', fmtMinutes(work.focusMinutesOn(DateTime.now()))),
                  Container(width: 1, height: 30, color: AppColors.border),
                  _stat('Sessions', '$_rounds'),
                  Container(width: 1, height: 30, color: AppColors.border),
                  _stat('Streak', '${work.streak}d'),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _side(IconData i, String label, VoidCallback? onTap) => AnimatedOpacity(
        opacity: onTap == null ? 0.3 : 1,
        duration: const Duration(milliseconds: 200),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Material(
            color: AppColors.surface,
            shape: CircleBorder(side: BorderSide(color: AppColors.border)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 54, height: 54, child: Icon(i, size: 20, color: AppColors.text)),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      );

  Widget _stat(String l, String v) => Expanded(
        child: Column(children: [
          Text(v, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: AppColors.text, letterSpacing: -0.4)),
          const SizedBox(height: 2),
          Text(l, style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      );
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color track;
  final Color fill;
  _RingPainter(this.progress, this.color, this.track, this.fill);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    canvas.drawCircle(c, r, Paint()..color = fill);
    canvas.drawCircle(c, r, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -pi / 2,
      2 * pi * progress.clamp(0, 1),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 10,
    );
    // tick marks
    final tick = Paint()
      ..color = track
      ..strokeWidth = 2;
    for (var i = 0; i < 60; i++) {
      final a = -pi / 2 + i * 2 * pi / 60;
      final len = i % 5 == 0 ? 8.0 : 4.0;
      final inner = r - 16 - len;
      canvas.drawLine(c + Offset(cos(a), sin(a)) * inner, c + Offset(cos(a), sin(a)) * (r - 16), tick);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}
