import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/ops_store.dart';
import 'ops_tools.dart';
import 'pair_screen.dart';

class OpsScreen extends StatelessWidget {
  const OpsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final d = ops.active;
    return Scaffold(
      appBar: AppBar(
        title: d == null
            ? const Text('PocketOps')
            : InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _deviceSwitcher(context),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _StatusDot(ops.state),
                  const SizedBox(width: 8),
                  Flexible(child: Text(d.name, overflow: TextOverflow.ellipsis)),
                  const Icon(Icons.expand_more_rounded),
                ]),
              ),
        actions: [
          if (d != null)
            IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded), onPressed: ops.refreshNow),
          IconButton(
            tooltip: 'Add desktop',
            icon: const Icon(Icons.add_to_queue_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen())),
          ),
        ],
      ),
      body: d == null ? const _SetupGuide() : const _Dashboard(),
    );
  }

  void _deviceSwitcher(BuildContext context) {
    final ops = context.read<OpsStore>();
    showAppSheet(
      context,
      SheetScaffold(
        title: 'Desktops',
        child: ListView(shrinkWrap: true, children: [
          for (final d in ops.devices)
            ListTile(
              leading: const Icon(Icons.desktop_windows_rounded),
              title: Text(d.name),
              subtitle: Text('${d.host}:${d.port}${d.lastSeen != null ? ' · seen ${timeAgo(d.lastSeen!)}' : ''}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (d.id == ops.active?.id) const Icon(Icons.check_rounded, color: AppColors.primary),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    if (await confirmDialog(context, 'Remove ${d.name}?', 'You can pair it again any time.', confirm: 'Remove')) {
                      await ops.removeDevice(d);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
              ]),
              onTap: () {
                ops.setActive(d);
                Navigator.pop(context);
              },
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded, color: AppColors.primary),
            title: const Text('Pair another desktop', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen()));
            },
          ),
        ]),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final ConnState s;
  const _StatusDot(this.s);
  @override
  Widget build(BuildContext context) {
    final c = switch (s) {
      ConnState.online => AppColors.success,
      ConnState.connecting => AppColors.warning,
      ConnState.unauthorized => AppColors.danger,
      _ => AppColors.muted,
    };
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: 0.4), blurRadius: 6)]),
    );
  }
}

class _SetupGuide extends StatelessWidget {
  const _SetupGuide();
  @override
  Widget build(BuildContext context) {
    Widget step(int n, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
              child: Text('$n', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: AppColors.muted, height: 1.4, fontSize: 13.5)),
              ]),
            ),
          ]),
        );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Center(child: IconBadge(Icons.monitor_heart_rounded, color: AppColors.ops, size: 72)),
        const SizedBox(height: 16),
        const Text('Connect your Windows PC', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Monitor CPU, RAM, GPU, disks, network, processes and dev servers — and run commands — over your local Wi-Fi.',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.4)),
        const SizedBox(height: 24),
        AppCard(
          child: Column(children: [
            step(1, 'Install Python 3 on your PC', 'From python.org — tick "Add Python to PATH" during install.'),
            step(2, 'Copy the desktop_agent folder', 'It ships with this project: pocketops_agent.py, requirements.txt and start_agent.bat.'),
            step(3, 'Run start_agent.bat', 'It installs psutil + pillow, then shows the PC\'s address and an 8-character pairing code. Allow it on Private networks in Windows Firewall.'),
            step(4, 'Pair from this phone', 'Make sure both are on the same Wi-Fi, tap below, scan the network and enter the code.'),
          ]),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairScreen())),
          icon: const Icon(Icons.wifi_find_rounded),
          label: const Text('Add desktop'),
        ),
      ],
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

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final s = ops.stats;
    final hasKey = context.read<GeminiService>().ready;

    if (s == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (ops.state == ConnState.connecting || ops.state == ConnState.none) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text('Connecting to ${ops.active!.host}…', style: const TextStyle(color: AppColors.muted)),
            ] else ...[
              const IconBadge(Icons.cloud_off_rounded, color: AppColors.danger, size: 64),
              const SizedBox(height: 16),
              Text(ops.state == ConnState.unauthorized ? 'Pairing code rejected' : 'Desktop offline',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(ops.lastError ?? 'Start the agent on your PC.', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              Row(mainAxisSize: MainAxisSize.min, children: [
                OutlinedButton(onPressed: ops.refreshNow, child: const Text('Retry')),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PairScreen(edit: ops.active))),
                  child: const Text('Edit connection'),
                ),
              ]),
            ],
          ]),
        ),
      );
    }

    final cpu = (s['cpu']['percent'] as num).toDouble();
    final mem = s['mem'];
    final ram = (mem['percent'] as num).toDouble();
    final gpus = (s['gpus'] as List);
    final disks = (s['disks'] as List);
    final mainDisk = disks.isNotEmpty ? disks.first : null;
    final battery = s['battery'];

    return RefreshIndicator(
      onRefresh: ops.refreshNow,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          if (ops.state != ConnState.online)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                color: const Color(0xFFFEF2F2),
                borderColor: const Color(0xFFFECACA),
                child: Row(children: [
                  const Icon(Icons.wifi_off_rounded, color: AppColors.danger),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Connection lost — showing last data. ${ops.lastError ?? ''}', style: const TextStyle(fontSize: 13))),
                ]),
              ),
            ),
          AppCard(
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                RingGauge(value: cpu / 100, label: 'CPU', center: '${cpu.round()}%', color: _heat(cpu, AppColors.primary)),
                RingGauge(value: ram / 100, label: 'RAM', center: '${ram.round()}%', color: _heat(ram, AppColors.violet)),
                if (gpus.isNotEmpty)
                  RingGauge(
                      value: ((gpus.first['util'] as num?) ?? 0) / 100,
                      label: 'GPU',
                      center: '${((gpus.first['util'] as num?) ?? 0).round()}%',
                      color: _heat(((gpus.first['util'] as num?) ?? 0).toDouble(), AppColors.teal))
                else if (mainDisk != null)
                  RingGauge(
                      value: (mainDisk['percent'] as num) / 100,
                      label: 'Disk ${mainDisk['mount']}',
                      center: '${(mainDisk['percent'] as num).round()}%',
                      color: _heat((mainDisk['percent'] as num).toDouble(), AppColors.warning)),
              ]),
              const SizedBox(height: 16),
              _LiveChart(ops.history),
              const SizedBox(height: 6),
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.circle, size: 9, color: AppColors.primary),
                SizedBox(width: 4),
                Text('CPU', style: TextStyle(fontSize: 11.5)),
                SizedBox(width: 14),
                Icon(Icons.circle, size: 9, color: AppColors.violet),
                SizedBox(width: 4),
                Text('RAM', style: TextStyle(fontSize: 11.5)),
                SizedBox(width: 14),
                Icon(Icons.circle, size: 9, color: AppColors.teal),
                SizedBox(width: 4),
                Text('GPU', style: TextStyle(fontSize: 11.5)),
              ]),
            ]),
          ),
          if (hasKey) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: AiButton(label: 'AI diagnose', loading: _busy, icon: Icons.health_and_safety_rounded, onPressed: () => _diagnose())),
              const SizedBox(width: 10),
              Expanded(
                child: AiButton(
                  label: 'Ask about PC',
                  icon: Icons.forum_rounded,
                  onPressed: _busy
                      ? null
                      : () async {
                          final q = await promptText(context, 'Ask about your PC', hint: 'Why is my build slow? Which app uses most memory?', maxLines: 3, action: 'Ask');
                          if (q != null && q.trim().isNotEmpty) _diagnose(q);
                        },
                ),
              ),
            ]),
          ],
          if (_diag != null) ...[
            const SizedBox(height: 12),
            AiResultCard(title: 'System diagnosis', text: _diag!, onClose: () => setState(() => _diag = null)),
          ],
          const SectionHeader('Tools'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.9,
            children: [
              _Tool(Icons.view_list_rounded, 'Processes', AppColors.primary, () => _push(context, const ProcessesScreen())),
              _Tool(Icons.dns_rounded, 'Servers', AppColors.success, () => _push(context, const ServersScreen())),
              _Tool(Icons.terminal_rounded, 'Terminal', AppColors.text, () => _push(context, const TerminalScreen())),
              _Tool(Icons.lan_rounded, 'Network', AppColors.info, () => _push(context, const NetworkScreen())),
              _Tool(Icons.power_settings_new_rounded, 'Power', AppColors.danger, () => showPowerSheet(context)),
              _Tool(Icons.screenshot_monitor_rounded, 'Screen', AppColors.violet, () => _push(context, const ScreenshotScreen())),
              _Tool(Icons.content_paste_rounded, 'Clipboard', AppColors.warning, () => showClipboardSheet(context)),
              _Tool(Icons.rocket_launch_rounded, 'Launch', AppColors.pink, () => showLaunchSheet(context)),
            ],
          ),
          const SectionHeader('Details'),
          AppCard(
            child: Column(children: [
              _row(Icons.memory_rounded, 'Processor', '${s['cpu']['name']}'),
              _row(Icons.developer_board_rounded, 'Cores',
                  '${s['cpu']['cores']} cores · ${s['cpu']['threads']} threads${s['cpu']['freq'] != null ? ' · ${((s['cpu']['freq'] as num) / 1000).toStringAsFixed(2)} GHz' : ''}'),
              _row(Icons.sd_storage_rounded, 'Memory', '${fmtBytes(mem['used'])} / ${fmtBytes(mem['total'])}'),
              if ((mem['swap_total'] as num) > 0) _row(Icons.swap_horiz_rounded, 'Swap', '${fmtBytes(mem['swap_used'])} / ${fmtBytes(mem['swap_total'])}'),
              for (final g in gpus)
                _row(Icons.videogame_asset_rounded, 'GPU',
                    '${g['name']}${g['temp'] != null ? ' · ${(g['temp'] as num).round()}°C' : ''}${g['mem_total'] != null ? ' · ${fmtBytes(g['mem_used'] ?? 0)}/${fmtBytes(g['mem_total'])}' : ''}'),
              _row(Icons.timer_outlined, 'Uptime', fmtDuration((s['uptime'] as num).toInt())),
              _row(Icons.apps_rounded, 'Processes', '${s['process_count']}'),
              if (battery != null)
                _row(battery['plugged'] == true ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded, 'Battery',
                    '${(battery['percent'] as num).round()}%${battery['plugged'] == true ? ' · plugged in' : battery['secs_left'] != null ? ' · ${fmtDuration((battery['secs_left'] as num).toInt())} left' : ''}'),
              _row(Icons.computer_rounded, 'System', '${s['os']}'),
            ]),
          ),
          const SectionHeader('Network & disk I/O'),
          Row(children: [
            Expanded(child: StatTile(label: 'Upload', value: fmtRate(s['net']['up']), icon: Icons.north_rounded, color: AppColors.pink)),
            const SizedBox(width: 10),
            Expanded(child: StatTile(label: 'Download', value: fmtRate(s['net']['down']), icon: Icons.south_rounded, color: AppColors.info)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: StatTile(label: 'Disk read', value: fmtRate(s['disk_io']['read']), icon: Icons.file_download_outlined, color: AppColors.teal)),
            const SizedBox(width: 10),
            Expanded(child: StatTile(label: 'Disk write', value: fmtRate(s['disk_io']['write']), icon: Icons.file_upload_outlined, color: AppColors.warning)),
          ]),
          const SectionHeader('Drives'),
          AppCard(
            child: Column(children: [
              for (final dk in disks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.storage_rounded, size: 18, color: AppColors.muted),
                      const SizedBox(width: 8),
                      Text('${dk['mount']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('  ${dk['fs']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      const Spacer(),
                      Text('${fmtBytes(dk['free'])} free of ${fmtBytes(dk['total'])}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    ]),
                    const SizedBox(height: 8),
                    UsageBar((dk['percent'] as num) / 100),
                  ]),
                ),
            ]),
          ),
          if (s['cpu']['per_core'] is List && (s['cpu']['per_core'] as List).isNotEmpty) ...[
            const SectionHeader('CPU cores'),
            AppCard(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in (s['cpu']['per_core'] as List))
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _heat((c as num).toDouble(), AppColors.primary).withValues(alpha: 0.08 + (c / 100) * 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${c.round()}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
          ],
          if (ops.alerts.isNotEmpty) ...[
            const SectionHeader('Alerts'),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final a in ops.alerts.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.warning),
                      const SizedBox(width: 8),
                      Expanded(child: Text(a, style: const TextStyle(fontSize: 13))),
                    ]),
                  ),
              ]),
            ),
          ],
        ],
      ),
    );
  }

  void _push(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

  Color _heat(double v, Color base) => v >= 90 ? AppColors.danger : (v >= 75 ? AppColors.warning : base);

  Widget _row(IconData i, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 18, color: AppColors.muted),
          const SizedBox(width: 10),
          SizedBox(width: 84, child: Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ]),
      );
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Tool(this.icon, this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(6),
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconBadge(icon, color: color, size: 38),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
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
      return const SizedBox(height: 120, child: Center(child: Text('Collecting data…', style: TextStyle(color: AppColors.muted))));
    }
    LineChartBarData line(List<FlSpot> s, Color c) => LineChartBarData(
          spots: s,
          isCurved: true,
          preventCurveOverShooting: true,
          curveSmoothness: 0.2,
          color: c,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: true, color: c.withValues(alpha: 0.07)),
        );
    final hasGpu = data.any((e) => e.gpu != null);
    return SizedBox(
      height: 120,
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
            horizontalInterval: 25,
            getDrawingHorizontalLine: (_) => const FlLine(color: Color(0xFFF0F1F5), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].cpu)], AppColors.primary),
            line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].mem)], AppColors.violet),
            if (hasGpu) line([for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i].gpu ?? 0)], AppColors.teal),
          ],
        ),
        duration: Duration.zero,
      ),
    );
  }
}
