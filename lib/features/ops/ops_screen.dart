import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/ops_store.dart';
import '../standby/standby_screen.dart';
import 'files_screen.dart';
import 'ops_tools.dart';
import 'pair_screen.dart';

class OpsScreen extends StatelessWidget {
  const OpsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final d = ops.active;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: d == null
            ? ListView(children: [
                PageHeader('Your PC', actions: [
                  HeaderButton(Ic.add, tooltip: 'Add PC', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen()))),
                ]),
                const _SetupGuide(),
              ])
            : const _Dashboard(),
      ),
    );
  }
}

void showDeviceSwitcher(BuildContext context) {
  final ops = context.read<OpsStore>();
  showAppSheet(
    context,
    SheetScaffold(
      title: 'Computers',
      child: ListView(shrinkWrap: true, children: [
        for (final d in ops.devices)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              ops.setActive(d);
              Navigator.pop(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(children: [
                Icon(Ic.pc, color: AppColors.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
                    Text('${d.host}:${d.port}${d.lastSeen != null ? ' · seen ${timeAgo(d.lastSeen!)}' : ''}', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  ]),
                ),
                if (d.id == ops.active?.id) Icon(Ic.check, size: 18, color: AppColors.text),
                IconButton(
                  icon: Icon(Ic.trash, size: 18, color: AppColors.faint),
                  onPressed: () async {
                    if (await confirmDialog(context, 'Remove ${d.name}?', 'You can pair it again any time.', confirm: 'Remove')) {
                      await ops.removeDevice(d);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen()));
          },
          icon: const Icon(Ic.add, size: 18),
          label: const Text('Pair another PC'),
        ),
      ]),
    ),
  );
}

class _SetupGuide extends StatelessWidget {
  const _SetupGuide();
  @override
  Widget build(BuildContext context) {
    Widget step(int n, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
              child: Text('$n', style: TextStyle(color: AppColors.onInk, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
                const SizedBox(height: 3),
                Text(body, style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13.5)),
              ]),
            ),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: staggered([
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
          child: Text('Watch CPU, memory, GPU, processes and dev servers on your Windows PC — and run commands — over your home Wi-Fi.',
              style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.45)),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 2),
          child: Column(children: [
            step(1, 'Install Python on the PC', 'Get Python 3 from python.org. Tick “Add Python to PATH” while installing.'),
            step(2, 'Download the PocketOps folder', 'Grab the desktop_agent folder from the project page and unzip it anywhere.'),
            step(3, 'Double-click start_agent.bat', 'It installs what it needs, then shows the PC’s address and an 8-letter pairing code. Allow it on private networks if Windows asks.'),
            step(4, 'Pair this phone', 'Same Wi-Fi on both. Tap below, find your PC and type the code.'),
          ]),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen())),
          icon: const Icon(Ic.scan, size: 18),
          label: const Text('Find my PC'),
        ),
      ])),
    );
  }
}

class _Dashboard extends StatefulWidget {
  const _Dashboard();
  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  String? _diag;
  bool _busy = false;

  Future<void> _diagnose([String? q]) async {
    setState(() => _busy = true);
    try {
      final r = await context.read<OpsStore>().aiDiagnose(question: q);
      setState(() => _diag = r);
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } on OpsException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  Widget _header(OpsStore ops) {
    final online = ops.state == ConnState.online;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showDeviceSwitcher(context),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (online) const PulseDot(AppColors.success, size: 7) else Dot(ops.state == ConnState.connecting ? AppColors.warning : AppColors.danger, size: 7),
                const SizedBox(width: 4),
                Text(
                    switch (ops.state) {
                      ConnState.online => 'Online',
                      ConnState.connecting => 'Connecting',
                      ConnState.unauthorized => 'Code rejected',
                      _ => 'Offline',
                    },
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w500)),
              ]),
              Row(children: [
                Flexible(child: Text(ops.active!.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.headlineMedium)),
                const SizedBox(width: 4),
                Icon(Ic.chevronDown, size: 18, color: AppColors.muted),
              ]),
            ]),
          ),
        ),
        HeaderButton(Ic.standby, tooltip: 'Standby', onTap: () => StandbyScreen.open(context)),
        HeaderButton(Ic.refresh, tooltip: 'Refresh', onTap: ops.refreshNow),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final s = ops.stats;
    final hasKey = context.read<GeminiService>().ready;

    if (s == null) {
      final connecting = ops.state == ConnState.connecting || ops.state == ConnState.none;
      return ListView(children: [
        _header(ops),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
          child: connecting
              ? Column(children: [
                  const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(height: 16),
                  Text('Connecting to ${ops.active!.host}…', style: TextStyle(color: AppColors.muted)),
                ])
              : EmptyState(
                  icon: Ic.plugOff,
                  title: ops.state == ConnState.unauthorized ? 'Pairing code rejected' : 'Can’t reach your PC',
                  message: ops.state == ConnState.unauthorized
                      ? 'Enter the code shown in the agent window again.'
                      : 'Make sure start_agent.bat is running and both devices are on the same Wi-Fi.',
                  actionLabel: 'Edit connection',
                  onAction: () => _push(PairScreen(edit: ops.active)),
                ),
        ),
        if (!connecting) Center(child: TextButton(onPressed: ops.refreshNow, child: const Text('Try again'))),
      ]);
    }

    final cpu = (s['cpu']['percent'] as num).toDouble();
    final mem = s['mem'];
    final ram = (mem['percent'] as num).toDouble();
    final gpus = (s['gpus'] as List);
    final gpu = gpus.isNotEmpty ? (((gpus.first['util'] as num?) ?? 0).toDouble()) : null;
    final disks = (s['disks'] as List);
    final battery = s['battery'];

    final body = <Widget>[
      if (ops.state != ConnState.online)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            borderColor: AppColors.danger.withValues(alpha: 0.35),
            child: Row(children: [
              const Icon(Ic.plugOff, color: AppColors.danger, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('Connection lost — showing the last reading.', style: TextStyle(fontSize: 13.5, color: AppColors.text))),
            ]),
          ),
        ),
      // ─── Live metrics ───
      AppCard(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(children: [
          Row(children: [
            _BigMetric('CPU', cpu, AppColors.accent),
            _BigMetric('Memory', ram, AppColors.blue),
            if (gpu != null) _BigMetric('GPU', gpu, AppColors.purple),
          ]),
          const SizedBox(height: 18),
          _LiveChart(ops.history),
        ]),
      ),
      if (hasKey) ...[
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: AiButton(label: 'Health check', loading: _busy, icon: Ic.health, onPressed: () => _diagnose())),
          const SizedBox(width: 10),
          Expanded(
            child: AiButton(
              label: 'Ask about PC',
              icon: Ic.ask,
              onPressed: _busy
                  ? null
                  : () async {
                      final q = await promptText(context, 'Ask about your PC', hint: 'Why is my build slow?', maxLines: 3, action: 'Ask');
                      if (q != null && q.trim().isNotEmpty) _diagnose(q);
                    },
            ),
          ),
        ]),
      ],
      Swap(
        child: _diag == null
            ? const SizedBox(key: ValueKey('n'), width: double.infinity)
            : Padding(
                key: ValueKey(_diag),
                padding: const EdgeInsets.only(top: 12),
                child: AiResultCard(title: 'Health check', text: _diag!, onClose: () => setState(() => _diag = null)),
              ),
      ),
      const SectionHeader('Tools'),
      AppCard(
        onTap: () => _push(const FilesScreen()),
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: Row(children: [
          Icon(Ic.folder, size: 24, color: AppColors.text),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Files', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, color: AppColors.text)),
              const SizedBox(height: 2),
              Text('Browse ${ops.active!.name} and save files to your phone', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          Icon(Ic.chevron, size: 16, color: AppColors.faint),
        ]),
      ),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.95,
        children: [
          _Tool(Ic.process, 'Processes', () => _push(const ProcessesScreen())),
          _Tool(Ic.server, 'Servers', () => _push(const ServersScreen())),
          _Tool(Ic.terminal, 'Terminal', () => _push(const TerminalScreen())),
          _Tool(Ic.network, 'Network', () => _push(const NetworkScreen())),
          _Tool(Ic.screen, 'Screen', () => _push(const ScreenshotScreen())),
          _Tool(Ic.clipboard, 'Clipboard', () => showClipboardSheet(context)),
          _Tool(Ic.launch, 'Open', () => showLaunchSheet(context)),
          _Tool(Ic.power, 'Power', () => showPowerSheet(context)),
        ],
      ),
      const SectionHeader('Activity'),
      Row(children: [
        Expanded(child: StatTile(label: 'Upload', value: fmtRate(s['net']['up']), icon: Ic.arrowUp)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(label: 'Download', value: fmtRate(s['net']['down']), icon: Ic.arrowDown)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: StatTile(label: 'Disk read', value: fmtRate(s['disk_io']['read']), icon: Ic.disk)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(label: 'Disk write', value: fmtRate(s['disk_io']['write']), icon: Ic.disk)),
      ]),
      const SectionHeader('Drives'),
      AppCard(
        child: Column(children: [
          for (var i = 0; i < disks.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i < disks.length - 1 ? 16 : 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('${disks[i]['mount']}', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                  const Spacer(),
                  Text('${fmtBytes(disks[i]['free'])} free of ${fmtBytes(disks[i]['total'])}', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ]),
                const SizedBox(height: 8),
                UsageBar((disks[i]['percent'] as num) / 100),
              ]),
            ),
        ]),
      ),
      if (s['cpu']['per_core'] is List && (s['cpu']['per_core'] as List).isNotEmpty) ...[
        const SectionHeader('CPU cores'),
        AppCard(
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in (s['cpu']['per_core'] as List))
              AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.lerp(AppColors.surface2, AppColors.accent, ((c as num) / 100).clamp(0, 1).toDouble()),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('${c.round()}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c > 55 ? Colors.white : AppColors.text)),
              ),
          ]),
        ),
      ],
      const SectionHeader('System'),
      ListGroup(children: [
        _info(Ic.cpu, 'Processor', '${s['cpu']['name']}'),
        _info(Ic.cpu, 'Cores', '${s['cpu']['cores']} cores · ${s['cpu']['threads']} threads${s['cpu']['freq'] != null ? ' · ${((s['cpu']['freq'] as num) / 1000).toStringAsFixed(2)} GHz' : ''}'),
        _info(Ic.memory, 'Memory', '${fmtBytes(mem['used'])} of ${fmtBytes(mem['total'])}'),
        for (final g in gpus)
          _info(Ic.gpu, 'Graphics', '${g['name']}${g['temp'] != null ? ' · ${(g['temp'] as num).round()}°C' : ''}${g['mem_total'] != null ? ' · ${fmtBytes(g['mem_used'] ?? 0)}/${fmtBytes(g['mem_total'])}' : ''}'),
        _info(Ic.uptime, 'Uptime', fmtDuration((s['uptime'] as num).toInt())),
        _info(Ic.process, 'Processes', '${s['process_count']}'),
        if (battery != null)
          _info(battery['plugged'] == true ? Ic.charging : Ic.battery, 'Battery',
              '${(battery['percent'] as num).round()}%${battery['plugged'] == true ? ' · charging' : battery['secs_left'] != null ? ' · ${fmtDuration((battery['secs_left'] as num).toInt())} left' : ''}'),
        _info(Ic.pc, 'Windows', '${s['os']}'),
      ]),
      if (ops.alerts.isNotEmpty) ...[
        const SectionHeader('Alerts'),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final a in ops.alerts.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  const Icon(Ic.warning, size: 16, color: AppColors.warning),
                  const SizedBox(width: 10),
                  Expanded(child: Text(a, style: TextStyle(fontSize: 13, color: AppColors.text))),
                ]),
              ),
          ]),
        ),
      ],
    ];

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: ops.refreshNow,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _header(ops),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: staggered(body)),
          ),
        ],
      ),
    );
  }

  Widget _info(IconData i, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 19, color: AppColors.muted),
          const SizedBox(width: 15),
          SizedBox(width: 88, child: Text(k, style: TextStyle(color: AppColors.muted, fontSize: 14))),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w500))),
        ]),
      );
}

class _BigMetric extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _BigMetric(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) {
    final hot = value >= 90;
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Dot(color, size: 7),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w500)),
        ]),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AnimatedCount(value,
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, letterSpacing: -1.4, color: hot ? AppColors.danger : AppColors.text, height: 1.1)),
          Padding(
            padding: const EdgeInsets.only(bottom: 4, left: 1),
            child: Text('%', style: TextStyle(fontSize: 15, color: AppColors.muted, fontWeight: FontWeight.w500)),
          ),
        ]),
      ]),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Tool(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => AppCard(
        radius: 18,
        padding: const EdgeInsets.all(6),
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 23, color: AppColors.text),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}

class _LiveChart extends StatelessWidget {
  final List<Sample> history;
  const _LiveChart(this.history);
  @override
  Widget build(BuildContext context) {
    final data = history.length > 120 ? history.sublist(history.length - 120) : history;
    if (data.length < 2) {
      return SizedBox(height: 110, child: Center(child: Text('Collecting data…', style: TextStyle(color: AppColors.muted))));
    }
    LineChartBarData line(List<FlSpot> s, Color c, {bool fill = false}) => LineChartBarData(
          spots: s,
          isCurved: true,
          preventCurveOverShooting: true,
          curveSmoothness: 0.25,
          color: c,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: fill,
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.withValues(alpha: 0.18), c.withValues(alpha: 0)]),
          ),
        );
    final hasGpu = data.any((e) => e.gpu != null);
    return SizedBox(
      height: 110,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: 100,
          minX: 0,
          maxX: (data.length - 1).toDouble(),
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 50,
            getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [3, 4]),
          ),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].mem)], AppColors.blue),
            if (hasGpu) line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].gpu ?? 0)], AppColors.purple),
            line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].cpu)], AppColors.accent, fill: true),
          ],
        ),
        duration: Duration.zero,
      ),
    );
  }
}
