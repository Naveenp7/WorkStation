import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/notifications.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../stores/ops_store.dart';
import '../../stores/work_store.dart';

/// Landscape, always-on desk display. Swipe between pages:
/// Home (clock + music + PC) · PC · Today · Focus · Clock face.
class StandbyScreen extends StatefulWidget {
  const StandbyScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 450),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => const StandbyScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
        ),
      ));

  @override
  State<StandbyScreen> createState() => _StandbyScreenState();
}

// Standby palette — always dark, easy on the eyes at night.
const _bg = Color(0xFF000000);
const _card = Color(0xFF141416);
const _line = Color(0xFF26262A);
const _fg = Color(0xFFF5F5F4);
const _dim = Color(0xFF8E8E93);
const _faint = Color(0xFF4A4A50);

class _StandbyScreenState extends State<StandbyScreen> {
  final _pages = PageController();
  int _page = 0;
  Timer? _clock;
  Timer? _hideChrome;
  bool _chrome = true;
  bool _night = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
    _showChrome();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _hideChrome?.cancel();
    _pages.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _showChrome() {
    setState(() => _chrome = true);
    _hideChrome?.cancel();
    _hideChrome = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _chrome = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Home', 'PC', 'Today', 'Focus', 'Clock'];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _bg,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _showChrome,
          child: Stack(children: [
            AnimatedOpacity(
              opacity: _night ? 0.42 : 1,
              duration: const Duration(milliseconds: 500),
              child: PageView(
                controller: _pages,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _page = i);
                  _showChrome();
                },
                children: [
                  _Parallax(controller: _pages, index: 0, child: _HomePage(now: _now, night: _night)),
                  _Parallax(controller: _pages, index: 1, child: const _PcPage()),
                  _Parallax(controller: _pages, index: 2, child: _TodayPage(now: _now)),
                  _Parallax(controller: _pages, index: 3, child: const _FocusPage()),
                  _Parallax(controller: _pages, index: 4, child: _ClockFacePage(now: _now, night: _night)),
                ],
              ),
            ),
            // page dots
            Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < titles.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(color: i == _page ? _fg : _faint, borderRadius: BorderRadius.circular(3)),
                  ),
              ]),
            ),
            // controls
            Positioned(
              bottom: 6,
              left: 20,
              child: SafeArea(
                child: AnimatedOpacity(
                  opacity: _chrome ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: IgnorePointer(
                    ignoring: !_chrome,
                    child: Row(children: [
                      _RoundBtn(Ic.close, () => Navigator.pop(context), tooltip: 'Exit standby', size: 38),
                      const SizedBox(width: 8),
                      _RoundBtn(_night ? Ic.sun : Ic.dim, () => setState(() => _night = !_night), tooltip: _night ? 'Brighter' : 'Night dim', size: 38),
                      const SizedBox(width: 12),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(titles[_page], key: ValueKey(_page), style: const TextStyle(color: _dim, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Subtle depth effect while swiping between pages.
class _Parallax extends StatelessWidget {
  final PageController controller;
  final int index;
  final Widget child;
  const _Parallax({required this.controller, required this.index, required this.child});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (_, c) {
          double page = index.toDouble();
          if (controller.hasClients && controller.position.haveDimensions) page = controller.page ?? page;
          final d = (page - index).abs().clamp(0.0, 1.0);
          return Opacity(opacity: 1 - d * 0.6, child: Transform.scale(scale: 1 - d * 0.06, child: c));
        },
        child: child,
      );
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final bool filled;
  final String? tooltip;
  const _RoundBtn(this.icon, this.onTap, {this.size = 40, this.filled = false, this.tooltip});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip ?? '',
        child: Material(
          color: filled ? _fg : _card,
          shape: CircleBorder(side: BorderSide(color: filled ? _fg : _line)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.42, color: filled ? _bg : _fg)),
          ),
        ),
      );
}

class _Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _Panel({required this.child, this.padding = const EdgeInsets.all(20)});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(26), border: Border.all(color: _line)),
        child: child,
      );
}

// ───────────────────────── Home ─────────────────────────

class _HomePage extends StatelessWidget {
  final DateTime now;
  final bool night;
  const _HomePage({required this.now, required this.night});

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final upcoming = work.events.where((e) => e.end.isAfter(now) && sameDay(e.start, now)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final todayLeft = work.todayTasks.length;
    String sub;
    if (upcoming.isNotEmpty) {
      final e = upcoming.first;
      sub = e.start.isBefore(now) ? 'Now · ${e.title}' : '${fmtTime(e.start)} · ${e.title}';
    } else {
      sub = todayLeft == 0 ? 'Nothing left today' : '$todayLeft ${todayLeft == 1 ? 'task' : 'tasks'} left today';
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 20, 28, 34),
        child: Row(children: [
          Expanded(
            flex: 11,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(DateFormat('EEEE, d MMMM').format(now), style: const TextStyle(color: _dim, fontSize: 18, fontWeight: FontWeight.w500)),
              _BigClock(now: now, color: night ? const Color(0xFFFF6B4A) : _fg),
              Row(children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle)),
                const SizedBox(width: 10),
                Flexible(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _fg, fontSize: 18, fontWeight: FontWeight.w500))),
              ]),
            ]),
          ),
          const SizedBox(width: 24),
          Expanded(
            flex: 8,
            child: Column(children: const [
              Expanded(flex: 6, child: _MusicPanel()),
              SizedBox(height: 14),
              Expanded(flex: 5, child: _PcMiniPanel()),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _BigClock extends StatelessWidget {
  final DateTime now;
  final Color color;
  const _BigClock({required this.now, required this.color});
  @override
  Widget build(BuildContext context) {
    final use24 = MediaQuery.of(context).alwaysUse24HourFormat;
    final h = use24 ? now.hour : (now.hour % 12 == 0 ? 12 : now.hour % 12);
    final hh = use24 ? h.toString().padLeft(2, '0') : '$h';
    final mm = now.minute.toString().padLeft(2, '0');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        _Digits(hh, color),
        AnimatedOpacity(
          opacity: now.second.isEven ? 1 : 0.25,
          duration: const Duration(milliseconds: 400),
          child: Text(':', style: _clockStyle(color)),
        ),
        _Digits(mm, color),
        if (!use24)
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 30),
            child: Text(now.hour < 12 ? 'AM' : 'PM', style: TextStyle(color: color.withValues(alpha: 0.5), fontSize: 26, fontWeight: FontWeight.w500)),
          ),
      ]),
    );
  }
}

TextStyle _clockStyle(Color c) => TextStyle(
      color: c,
      fontSize: 150,
      height: 1.05,
      fontWeight: FontWeight.w300,
      letterSpacing: -6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Digits that roll vertically when they change.
class _Digits extends StatelessWidget {
  final String text;
  final Color color;
  const _Digits(this.text, this.color);
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, a) {
          final incoming = child.key == ValueKey(text);
          return ClipRect(
            child: SlideTransition(
              position: Tween(begin: Offset(0, incoming ? 0.6 : -0.6), end: Offset.zero).animate(a),
              child: FadeTransition(opacity: a, child: child),
            ),
          );
        },
        child: Text(text, key: ValueKey(text), style: _clockStyle(color)),
      );
}

// ───────────────────────── Music ─────────────────────────

const _phoneMedia = MethodChannel('workstation/media');

class _MusicPanel extends StatefulWidget {
  const _MusicPanel();
  @override
  State<_MusicPanel> createState() => _MusicPanelState();
}

class _MusicPanelState extends State<_MusicPanel> {
  String _source = 'phone';
  Map<String, dynamic>? _pc;
  bool _phonePlaying = false;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (context.read<OpsStore>().online) _source = 'pc';
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      if (_source == 'pc') {
        final ops = context.read<OpsStore>();
        if (!ops.online) return;
        final m = await ops.media();
        if (mounted) setState(() => _pc = m);
      } else {
        final p = await _phoneMedia.invokeMethod<bool>('isPlaying') ?? false;
        if (mounted) setState(() => _phonePlaying = p);
      }
    } catch (_) {}
  }

  Future<void> _act(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_source == 'pc') {
        final ops = context.read<OpsStore>();
        if (!ops.online) {
          toast(context, 'Your PC is not connected');
        } else {
          final m = await ops.mediaAction(action);
          if (mounted) setState(() => _pc = m);
        }
      } else {
        if (action == 'volume_up' || action == 'volume_down') {
          await _phoneMedia.invokeMethod('volume', {'dir': action == 'volume_up' ? 'up' : 'down'});
        } else {
          await _phoneMedia.invokeMethod('key', {'action': action});
        }
        await Future.delayed(const Duration(milliseconds: 350));
        await _refresh();
      }
    } catch (e) {
      if (mounted) toast(context, 'Couldn’t control music: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final pcOk = ops.active != null;
    String title;
    String subtitle;
    bool playing;
    if (_source == 'pc') {
      playing = _pc?['playing'] == true;
      final t = (_pc?['title'] ?? '').toString();
      final a = (_pc?['artist'] ?? '').toString();
      final app = (_pc?['app'] ?? '').toString();
      if (!ops.online) {
        title = 'PC offline';
        subtitle = 'Start the agent to control music';
      } else if (t.isNotEmpty) {
        title = t;
        subtitle = [a, app].where((x) => x.isNotEmpty).join(' · ');
      } else {
        title = playing ? 'Playing on ${ops.active?.name ?? 'PC'}' : 'Music on ${ops.active?.name ?? 'PC'}';
        subtitle = _pc?['available'] == false ? 'Play, pause and skip' : 'Nothing playing';
      }
    } else {
      playing = _phonePlaying;
      title = playing ? 'Playing on this phone' : 'Music on this phone';
      subtitle = 'Controls your music app';
    }

    return _Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Equalizer(playing: playing),
          const SizedBox(width: 10),
          const Text('Music', style: TextStyle(color: _dim, fontSize: 13, fontWeight: FontWeight.w600)),
          const Spacer(),
          _SourceToggle(
            value: _source,
            pcEnabled: pcOk,
            onChanged: (v) {
              setState(() {
                _source = v;
                _pc = null;
              });
              _refresh();
            },
          ),
        ]),
        const Spacer(),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Column(
            key: ValueKey('$title$subtitle'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _fg, fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _dim, fontSize: 13.5)),
            ],
          ),
        ),
        const Spacer(),
        Row(children: [
          _RoundBtn(Ic.volDown, () => _act('volume_down'), size: 36),
          const Spacer(),
          _RoundBtn(Ic.skipBack, () => _act('previous'), size: 44),
          const SizedBox(width: 12),
          _RoundBtn(playing ? Ic.pause : Ic.play, () => _act('play_pause'), size: 56, filled: true),
          const SizedBox(width: 12),
          _RoundBtn(Ic.skipForward, () => _act('next'), size: 44),
          const Spacer(),
          _RoundBtn(Ic.volUp, () => _act('volume_up'), size: 36),
        ]),
      ]),
    );
  }
}

class _SourceToggle extends StatelessWidget {
  final String value;
  final bool pcEnabled;
  final ValueChanged<String> onChanged;
  const _SourceToggle({required this.value, required this.pcEnabled, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    Widget seg(String v, IconData i, String label, bool enabled) {
      final sel = value == v;
      return GestureDetector(
        onTap: enabled ? () => onChanged(v) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: sel ? _fg : Colors.transparent, borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 13, color: sel ? _bg : (enabled ? _dim : _faint)),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? _bg : (enabled ? _dim : _faint))),
          ]),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: _line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('phone', Ic.phone, 'Phone', true),
        seg('pc', Ic.pc, 'PC', pcEnabled),
      ]),
    );
  }
}

/// Little animated bars that dance while music plays.
class _Equalizer extends StatefulWidget {
  final bool playing;
  const _Equalizer({required this.playing});
  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 16,
        height: 14,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 3; i++)
              Container(
                margin: const EdgeInsets.only(right: 2),
                width: 3.5,
                height: widget.playing ? 4 + 10 * (0.5 + 0.5 * sin(_c.value * 2 * pi + i * 1.7)).abs() : 4,
                decoration: BoxDecoration(color: widget.playing ? AppColors.accent : _faint, borderRadius: BorderRadius.circular(2)),
              ),
          ]),
        ),
      );
}

// ───────────────────────── PC ─────────────────────────

class _PcMiniPanel extends StatelessWidget {
  const _PcMiniPanel();
  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final s = ops.stats;
    if (ops.active == null) {
      return const _Panel(
        child: Row(children: [
          Icon(Ic.pc, color: _dim),
          SizedBox(width: 12),
          Expanded(child: Text('Pair your PC to see it here', style: TextStyle(color: _dim, fontSize: 15))),
        ]),
      );
    }
    final online = ops.online && s != null;
    return _Panel(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: online ? AppColors.success : AppColors.danger, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(ops.active!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _fg, fontSize: 15, fontWeight: FontWeight.w600))),
          Text(online ? 'up ${fmtDuration((s['uptime'] as num).toInt())}' : 'Offline', style: const TextStyle(color: _dim, fontSize: 12.5)),
        ]),
        if (online)
          Row(children: [
            _MiniMeter('CPU', (s['cpu']['percent'] as num).toDouble(), AppColors.accent),
            const SizedBox(width: 14),
            _MiniMeter('RAM', (s['mem']['percent'] as num).toDouble(), AppColors.blue),
            if ((s['gpus'] as List).isNotEmpty) ...[
              const SizedBox(width: 14),
              _MiniMeter('GPU', (((s['gpus'] as List).first['util'] as num?) ?? 0).toDouble(), AppColors.purple),
            ],
          ])
        else
          const Text('Waiting for the agent…', style: TextStyle(color: _dim, fontSize: 13)),
      ]),
    );
  }
}

class _MiniMeter extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _MiniMeter(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: const Duration(milliseconds: 600),
              builder: (_, v, _) => Text('${v.round()}', style: const TextStyle(color: _fg, fontSize: 26, fontWeight: FontWeight.w500, letterSpacing: -1, height: 1)),
            ),
            const Text('%', style: TextStyle(color: _dim, fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (value / 100).clamp(0, 1)),
              duration: const Duration(milliseconds: 600),
              builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 4, backgroundColor: _line, valueColor: AlwaysStoppedAnimation(color)),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: _dim, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _PcPage extends StatelessWidget {
  const _PcPage();
  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final s = ops.stats;
    if (ops.active == null || s == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Ic.pc, color: _dim, size: 40),
          const SizedBox(height: 12),
          Text(ops.active == null ? 'No PC paired' : 'Connecting to ${ops.active!.name}…', style: const TextStyle(color: _fg, fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('Run start_agent.bat on your PC and pair it from the PC tab.', style: TextStyle(color: _dim)),
        ]),
      );
    }
    final gpus = s['gpus'] as List;
    final disks = s['disks'] as List;
    final rings = <(String, double, Color, String)>[
      ('CPU', (s['cpu']['percent'] as num).toDouble(), AppColors.accent, '${s['cpu']['threads']} threads'),
      ('Memory', (s['mem']['percent'] as num).toDouble(), AppColors.blue, '${fmtBytes(s['mem']['used'])} used'),
      if (gpus.isNotEmpty)
        ('GPU', ((gpus.first['util'] as num?) ?? 0).toDouble(), AppColors.purple, gpus.first['temp'] != null ? '${(gpus.first['temp'] as num).round()}°C' : 'graphics'),
      if (disks.isNotEmpty) ('Disk ${disks.first['mount']}', (disks.first['percent'] as num).toDouble(), AppColors.teal, '${fmtBytes(disks.first['free'])} free'),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 24, 36, 64),
        child: Column(children: [
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: ops.online ? AppColors.success : AppColors.danger, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Text(ops.active!.name, style: const TextStyle(color: _fg, fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(width: 12),
            Text('up ${fmtDuration((s['uptime'] as num).toInt())} · ${s['process_count']} processes', style: const TextStyle(color: _dim, fontSize: 14)),
          ]),
          Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final r in rings) _BigRing(label: r.$1, value: r.$2, color: r.$3, sub: r.$4),
            ]),
          ),
          Row(children: [
            Expanded(child: _Stat(Ic.arrowUp, 'Upload', fmtRate(s['net']['up']))),
            Expanded(child: _Stat(Ic.arrowDown, 'Download', fmtRate(s['net']['down']))),
            Expanded(child: _Stat(Ic.disk, 'Disk read', fmtRate(s['disk_io']['read']))),
            Expanded(child: _Stat(Ic.disk, 'Disk write', fmtRate(s['disk_io']['write']))),
          ]),
        ]),
      ),
    );
  }
}

class _BigRing extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final String sub;
  const _BigRing({required this.label, required this.value, required this.color, required this.sub});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 150,
          height: 150,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: (value / 100).clamp(0, 1)),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(value: 1, strokeWidth: 10, valueColor: const AlwaysStoppedAnimation(_line)),
              CircularProgressIndicator(value: v, strokeWidth: 10, strokeCap: StrokeCap.round, valueColor: AlwaysStoppedAnimation(value >= 90 ? AppColors.danger : color)),
              Center(
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${(v * 100).round()}', style: const TextStyle(color: _fg, fontSize: 40, fontWeight: FontWeight.w400, letterSpacing: -1.5, height: 1)),
                  const Padding(padding: EdgeInsets.only(bottom: 4), child: Text('%', style: TextStyle(color: _dim, fontSize: 15))),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Text(label, style: const TextStyle(color: _fg, fontSize: 15, fontWeight: FontWeight.w600)),
        Text(sub, style: const TextStyle(color: _dim, fontSize: 12.5)),
      ]);
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _Stat(this.icon, this.label, this.value);
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 18, color: _dim),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(color: _fg, fontSize: 16, fontWeight: FontWeight.w600)),
          Text(label, style: const TextStyle(color: _dim, fontSize: 12)),
        ]),
      ]);
}

// ───────────────────────── Today ─────────────────────────

class _TodayPage extends StatelessWidget {
  final DateTime now;
  const _TodayPage({required this.now});
  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final tasks = {...work.overdueTasks, ...work.todayTasks}.toList();
    final done = work.completedOn(now).length;
    final events = work.eventsOn(now).where((e) => e.end.isAfter(now)).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 24, 36, 36),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 4,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Today', style: TextStyle(color: _dim, fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('${tasks.length}', style: const TextStyle(color: _fg, fontSize: 96, fontWeight: FontWeight.w300, letterSpacing: -4, height: 1)),
              Text(tasks.length == 1 ? 'task left' : 'tasks left', style: const TextStyle(color: _dim, fontSize: 17)),
              const Spacer(),
              _kv('Done', '$done'),
              _kv('Focused', fmtMinutes(work.focusMinutesOn(now))),
              _kv('Streak', '${work.streak} days'),
            ]),
          ),
          const SizedBox(width: 24),
          Expanded(
            flex: 7,
            child: _Panel(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
              child: tasks.isEmpty && events.isEmpty
                  ? const Center(child: Text('All clear. Enjoy the quiet.', style: TextStyle(color: _dim, fontSize: 17)))
                  : ListView(padding: EdgeInsets.zero, children: [
                      for (final e in events)
                        _row(
                          leading: Text(fmtTime(e.start), style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                          title: e.title,
                          onTap: null,
                        ),
                      for (final t in tasks)
                        _row(
                          leading: Icon(Icons.circle_outlined, size: 20, color: t.priority <= 2 ? AppColors.priority(t.priority) : _dim),
                          title: t.title,
                          sub: t.due != null && t.hasTime ? fmtTime(t.due!) : (t.isOverdue ? 'Overdue' : null),
                          onTap: () {
                            HapticFeedback.lightImpact();
                            work.toggleDone(t);
                          },
                        ),
                    ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          SizedBox(width: 80, child: Text(k, style: const TextStyle(color: _dim, fontSize: 14))),
          Text(v, style: const TextStyle(color: _fg, fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _row({required Widget leading, required String title, String? sub, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [
            SizedBox(width: 64, child: Align(alignment: Alignment.centerLeft, child: leading)),
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _fg, fontSize: 17, fontWeight: FontWeight.w500))),
            if (sub != null) Text(sub, style: const TextStyle(color: _dim, fontSize: 13)),
          ]),
        ),
      );
}

// ───────────────────────── Focus ─────────────────────────

class _FocusPage extends StatefulWidget {
  const _FocusPage();
  @override
  State<_FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<_FocusPage> {
  int _minutes = 25;
  DateTime? _endsAt;
  Duration? _paused;
  DateTime? _started;
  Timer? _t;

  Duration get _left {
    if (_paused != null) return _paused!;
    if (_endsAt == null) return Duration(minutes: _minutes);
    final d = _endsAt!.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.mediumImpact();
    if (_endsAt != null) {
      setState(() {
        _paused = _left;
        _endsAt = null;
      });
      _t?.cancel();
      Notifier.instance.cancel('focus-timer');
      return;
    }
    _started ??= DateTime.now();
    setState(() {
      _endsAt = DateTime.now().add(_paused ?? Duration(minutes: _minutes));
      _paused = null;
    });
    Notifier.instance.schedule('focus-timer', 'Focus session complete', 'Nice work. Take a short break.', _endsAt!);
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (_left == Duration.zero) {
        _t?.cancel();
        HapticFeedback.heavyImpact();
        await context.read<WorkStore>().logFocus(FocusSession(label: 'Standby focus', start: _started ?? DateTime.now(), minutes: _minutes));
        if (mounted) {
          setState(() {
            _endsAt = null;
            _paused = null;
            _started = null;
          });
        }
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  void _reset() {
    _t?.cancel();
    Notifier.instance.cancel('focus-timer');
    setState(() {
      _endsAt = null;
      _paused = null;
      _started = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = Duration(minutes: _minutes).inMilliseconds;
    final p = 1 - _left.inMilliseconds / total;
    final secs = (_left.inMilliseconds / 1000).ceil();
    final running = _endsAt != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 20, 36, 34),
        child: Row(children: [
          SizedBox(
            width: 250,
            height: 250,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(value: 1, strokeWidth: 8, valueColor: const AlwaysStoppedAnimation(_line)),
              CircularProgressIndicator(value: p.clamp(0, 1), strokeWidth: 8, strokeCap: StrokeCap.round, valueColor: const AlwaysStoppedAnimation(AppColors.accent)),
              Center(
                child: Text('${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}',
                    style: const TextStyle(color: _fg, fontSize: 64, fontWeight: FontWeight.w300, letterSpacing: -2, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Focus', style: TextStyle(color: _dim, fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(running ? 'Stay with it.' : (_paused != null ? 'Paused' : 'Ready when you are.'),
                  style: const TextStyle(color: _fg, fontSize: 30, fontWeight: FontWeight.w500, letterSpacing: -0.8)),
              const SizedBox(height: 20),
              AnimatedOpacity(
                opacity: running || _paused != null ? 0.25 : 1,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: running || _paused != null,
                  child: Wrap(spacing: 8, children: [
                    for (final m in [15, 25, 45, 60])
                      GestureDetector(
                        onTap: () => setState(() => _minutes = m),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                          decoration: BoxDecoration(
                            color: _minutes == m ? _fg : Colors.transparent,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: _minutes == m ? _fg : _line),
                          ),
                          child: Text('$m min', style: TextStyle(color: _minutes == m ? _bg : _fg, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 24),
              Row(children: [
                _RoundBtn(running ? Ic.pause : Ic.play, _toggle, size: 64, filled: true),
                const SizedBox(width: 14),
                if (running || _paused != null) _RoundBtn(Ic.undo, _reset, size: 48),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Analog clock ─────────────────────────

class _ClockFacePage extends StatelessWidget {
  final DateTime now;
  final bool night;
  const _ClockFacePage({required this.now, required this.night});
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 20, 36, 34),
          child: Row(children: [
            AspectRatio(
              aspectRatio: 1,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (now.millisecondsSinceEpoch ~/ 1000).toDouble()),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                builder: (_, total, _) => CustomPaint(painter: _FacePainter(now, total % 60, night)),
              ),
            ),
            const SizedBox(width: 48),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(DateFormat('EEEE').format(now), style: const TextStyle(color: _dim, fontSize: 20, fontWeight: FontWeight.w500)),
                Text(DateFormat('d MMMM').format(now), style: const TextStyle(color: _fg, fontSize: 48, fontWeight: FontWeight.w400, letterSpacing: -1.5)),
                const SizedBox(height: 8),
                Text('Week ${_weekOfYear(now)} · day ${now.difference(DateTime(now.year)).inDays + 1} of ${DateTime(now.year + 1).difference(DateTime(now.year)).inDays}',
                    style: const TextStyle(color: _dim, fontSize: 15)),
              ]),
            ),
          ]),
        ),
      );

  int _weekOfYear(DateTime d) {
    final thursday = d.add(Duration(days: 4 - d.weekday));
    return ((thursday.difference(DateTime(thursday.year)).inDays) / 7).floor() + 1;
  }
}

class _FacePainter extends CustomPainter {
  final DateTime now;
  final double sec;
  final bool night;
  _FacePainter(this.now, this.sec, this.night);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = _card);
    canvas.drawCircle(c, r, Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5);
    for (var i = 0; i < 60; i++) {
      final a = i * 2 * pi / 60 - pi / 2;
      final big = i % 5 == 0;
      final p1 = c + Offset(cos(a), sin(a)) * (r - 10);
      final p2 = c + Offset(cos(a), sin(a)) * (r - (big ? 26 : 16));
      canvas.drawLine(p1, p2, Paint()
        ..color = big ? _fg : _faint
        ..strokeWidth = big ? 3 : 1.5
        ..strokeCap = StrokeCap.round);
    }
    final fg = night ? const Color(0xFFFF6B4A) : _fg;
    void hand(double angle, double len, double w, Color col) {
      final a = angle - pi / 2;
      canvas.drawLine(c - Offset(cos(a), sin(a)) * (len * 0.12), c + Offset(cos(a), sin(a)) * len, Paint()
        ..color = col
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);
    }

    final m = now.minute + sec / 60;
    final h = (now.hour % 12) + m / 60;
    hand(h * 2 * pi / 12, r * 0.5, 8, fg);
    hand(m * 2 * pi / 60, r * 0.74, 5, fg);
    hand(sec * 2 * pi / 60, r * 0.82, 2, AppColors.accent);
    canvas.drawCircle(c, 7, Paint()..color = AppColors.accent);
    canvas.drawCircle(c, 3, Paint()..color = _bg);
  }

  @override
  bool shouldRepaint(_FacePainter o) => o.sec != sec || o.now.minute != now.minute || o.night != night;
}
