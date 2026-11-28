import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/db.dart';
import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/brain_store.dart';
import '../../stores/ops_store.dart';

Future<void> _guard(BuildContext context, Future<void> Function() f) async {
  try {
    await f();
  } on OpsException catch (e) {
    if (context.mounted) toast(context, e.message, error: true);
  } on GeminiException catch (e) {
    if (context.mounted) toast(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
  }
}

// ───────────────────────────── Processes ─────────────────────────────

class ProcessesScreen extends StatefulWidget {
  const ProcessesScreen({super.key});
  @override
  State<ProcessesScreen> createState() => _ProcessesScreenState();
}

class _ProcessesScreenState extends State<ProcessesScreen> {
  List<Map<String, dynamic>> _procs = [];
  String _sort = 'cpu';
  String _q = '';
  bool _loading = true;
  String? _error;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final r = await context.read<OpsStore>().processes(sort: _sort, limit: 400);
      if (mounted) setState(() {
        _procs = r;
        _error = null;
      });
    } on OpsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _details(Map<String, dynamic> p) {
    final ops = context.read<OpsStore>();
    final hasKey = context.read<GeminiService>().ready;
    String? explain;
    bool busy = false;
    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => SheetScaffold(
          title: p['name'],
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                Pill('PID ${p['pid']}', color: AppColors.muted),
                Pill('CPU ${p['cpu']}%', color: AppColors.primary),
                Pill('RAM ${fmtBytes(p['rss'])}', color: AppColors.violet),
                if ((p['user'] ?? '').toString().isNotEmpty) Pill(p['user'], color: AppColors.info),
                Pill(p['status'] ?? '', color: AppColors.teal),
              ]),
              const SizedBox(height: 16),
              if (hasKey)
                AiButton(
                  label: 'What is this process?',
                  loading: busy,
                  onPressed: () async {
                    setS(() => busy = true);
                    try {
                      final r = await context.read<GeminiService>().ask(
                          'On Windows, what is the process "${p['name']}" (using ${p['cpu']}% CPU and ${fmtBytes(p['rss'])} RAM)? '
                          'Is it safe to end? Answer in 3-5 short bullets.');
                      setS(() => explain = r);
                    } catch (e) {
                      setS(() => explain = e.toString());
                    } finally {
                      setS(() => busy = false);
                    }
                  },
                ),
              if (explain != null) ...[const SizedBox(height: 10), AiResultCard(text: explain!)],
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                icon: const Icon(Icons.dangerous_outlined),
                label: const Text('End process'),
                onPressed: () async {
                  if (!await confirmDialog(ctx, 'End ${p['name']}?', 'Unsaved work in this app will be lost.', confirm: 'End')) return;
                  if (!ctx.mounted) return;
                  await _guard(ctx, () async {
                    final m = await ops.killProcess(p['pid']);
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      toast(context, m);
                    }
                    _load(silent: true);
                  });
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  if (!await confirmDialog(ctx, 'End ${p['name']} and children?', 'Ends the whole process tree.', confirm: 'End all')) return;
                  if (!ctx.mounted) return;
                  await _guard(ctx, () async {
                    final m = await ops.killProcess(p['pid'], tree: true);
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      toast(context, m);
                    }
                  });
                },
                child: const Text('End process tree'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty ? _procs : _procs.where((p) => p['name'].toString().toLowerCase().contains(_q.toLowerCase()) || '${p['pid']}' == _q).toList();
    final total = context.watch<OpsStore>().stats?['mem']?['total'] as num?;
    return Scaffold(
      appBar: AppBar(title: Text('Processes${_procs.isNotEmpty ? ' · ${_procs.length}' : ''}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim()),
            decoration: const InputDecoration(hintText: 'Search by name or PID', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (final s in [('cpu', 'CPU'), ('mem', 'Memory'), ('name', 'Name')])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s.$2),
                  selected: _sort == s.$1,
                  onSelected: (_) {
                    setState(() => _sort = s.$1);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        if (_loading && _procs.isEmpty) const LinearProgressIndicator(),
        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: const TextStyle(color: AppColors.danger))),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final p = list[i];
              final cpu = (p['cpu'] as num).toDouble();
              final memFrac = total != null && total > 0 ? (p['rss'] as num) / total : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  onTap: () => _details(p),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p['name'], style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text('PID ${p['pid']}${(p['user'] ?? '').toString().isNotEmpty ? ' · ${p['user']}' : ''}',
                            style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      ]),
                    ),
                    SizedBox(
                      width: 64,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${cpu.toStringAsFixed(1)}%',
                            style: TextStyle(fontWeight: FontWeight.w700, color: cpu > 50 ? AppColors.danger : (cpu > 15 ? AppColors.warning : AppColors.text))),
                        const Text('CPU', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
                      ]),
                    ),
                    SizedBox(
                      width: 78,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(fmtBytes(p['rss']), style: TextStyle(fontWeight: FontWeight.w700, color: memFrac > 0.15 ? AppColors.warning : AppColors.text)),
                        const Text('RAM', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────────── Servers ─────────────────────────────

class ServersScreen extends StatefulWidget {
  const ServersScreen({super.key});
  @override
  State<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends State<ServersScreen> {
  List<Map<String, dynamic>> _servers = [];
  List<Map<String, dynamic>> _ports = [];
  bool _loading = true;
  bool _allPorts = false;
  String? _error;
  final Set<String> _busy = {};
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final ops = context.read<OpsStore>();
    try {
      final r = await Future.wait([ops.servers(), ops.ports()]);
      if (mounted) setState(() {
        _servers = r[0];
        _ports = r[1];
        _error = null;
      });
    } on OpsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _act(Map<String, dynamic> s, String action) async {
    setState(() => _busy.add(s['id']));
    await _guard(context, () async {
      final m = await context.read<OpsStore>().serverAction(s['id'], action);
      if (mounted) toast(context, m);
      await Future.delayed(const Duration(milliseconds: 1200));
      await _load(silent: true);
    });
    if (mounted) setState(() => _busy.remove(s['id']));
  }

  @override
  Widget build(BuildContext context) {
    final ports = _allPorts ? _ports : _ports.where((p) => p['dev'] == true).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Dev servers'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'srv-fab',
        onPressed: () async {
          await showAppSheet(context, const _ServerEditor());
          _load(silent: true);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Server'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
          children: [
            if (_loading && _servers.isEmpty && _ports.isEmpty) const LinearProgressIndicator(),
            if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.danger)),
            const SectionHeader('Managed servers'),
            if (_servers.isEmpty)
              const AppCard(
                child: Text(
                  'Add your dev servers (e.g. "npm run dev" in C:\\code\\my-app) to start, stop, restart and read logs from your phone.',
                  style: TextStyle(color: AppColors.muted, height: 1.4),
                ),
              ),
            for (final s in _servers) _serverCard(s),
            SectionHeader('Listening ports · ${ports.length}',
                trailing: TextButton(
                    onPressed: () => setState(() => _allPorts = !_allPorts), child: Text(_allPorts ? 'Dev only' : 'Show all'))),
            for (final p in ports)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                  child: Row(children: [
                    Container(
                      width: 56,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                      child: Text('${p['port']}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['process'] ?? '?'}${(p['kind'] ?? '').toString().isNotEmpty ? ' · ${p['kind']}' : ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          (p['cmdline'] ?? '').toString().isNotEmpty ? p['cmdline'] : '${p['address']} · PID ${p['pid'] ?? '-'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        final ops = context.read<OpsStore>();
                        if (v == 'open') {
                          await _guard(context, () async => toast(context, await ops.action('open_url', 'http://localhost:${p['port']}')));
                        } else if (v == 'health') {
                          await _guard(context, () async {
                            final h = await ops.health('http://localhost:${p['port']}');
                            if (context.mounted) toast(context, h['status'] != null ? 'HTTP ${h['status']} in ${h['ms']} ms' : 'No HTTP response: ${h['error'] ?? ''}');
                          });
                        } else if (v == 'kill' && p['pid'] != null) {
                          if (await confirmDialog(context, 'Stop ${p['process']}?', 'Ends the process listening on port ${p['port']}.', confirm: 'Stop')) {
                            if (!context.mounted) return;
                            await _guard(context, () async {
                              toast(context, await ops.killProcess(p['pid'], tree: true));
                              _load(silent: true);
                            });
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'open', child: Text('Open in desktop browser')),
                        PopupMenuItem(value: 'health', child: Text('Check HTTP')),
                        PopupMenuItem(value: 'kill', child: Text('Stop process')),
                      ],
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _serverCard(Map<String, dynamic> s) {
    final running = s['running'] == true;
    final listening = s['listening'] == true;
    final health = s['health'] as Map?;
    final busy = _busy.contains(s['id']);
    final color = running || listening ? AppColors.success : AppColors.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(child: Text(s['name'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
            if (health != null)
              Pill(health['ok'] == true ? 'HTTP ${health['status']} · ${health['ms']}ms' : 'Unhealthy',
                  color: health['ok'] == true ? AppColors.success : AppColors.danger),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  await showAppSheet(context, _ServerEditor(server: s));
                  _load(silent: true);
                } else if (v == 'delete') {
                  if (await confirmDialog(context, 'Remove ${s['name']}?', 'It will be stopped and removed from the agent.')) {
                    if (!mounted) return;
                    await _guard(context, () async {
                      await context.read<OpsStore>().deleteServer(s['id']);
                      _load(silent: true);
                    });
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Remove')),
              ],
            ),
          ]),
          const SizedBox(height: 4),
          Text(s['command'], style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          if ((s['cwd'] ?? '').toString().isNotEmpty)
            Text(s['cwd'], style: const TextStyle(color: AppColors.muted, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            Pill(running ? 'Running' : (listening ? 'Port in use' : 'Stopped'), color: color),
            if (s['port'] != null) Pill(':${s['port']}', color: AppColors.info),
            if (s['started'] != null)
              Pill('up ${fmtDuration(DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(s['started'])).inSeconds)}', color: AppColors.muted),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            if (busy)
              const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
            else if (!running)
              FilledButton.tonalIcon(onPressed: () => _act(s, 'start'), icon: const Icon(Icons.play_arrow_rounded), label: const Text('Start'))
            else ...[
              FilledButton.tonalIcon(onPressed: () => _act(s, 'stop'), icon: const Icon(Icons.stop_rounded), label: const Text('Stop')),
              const SizedBox(width: 8),
              IconButton.outlined(onPressed: () => _act(s, 'restart'), icon: const Icon(Icons.restart_alt_rounded)),
            ],
            const Spacer(),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogsScreen(server: s))),
              icon: const Icon(Icons.article_outlined, size: 18),
              label: const Text('Logs'),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _ServerEditor extends StatefulWidget {
  final Map<String, dynamic>? server;
  const _ServerEditor({this.server});
  @override
  State<_ServerEditor> createState() => _ServerEditorState();
}

class _ServerEditorState extends State<_ServerEditor> {
  late final _name = TextEditingController(text: widget.server?['name'] ?? '');
  late final _cmd = TextEditingController(text: widget.server?['command'] ?? '');
  late final _cwd = TextEditingController(text: widget.server?['cwd'] ?? '');
  late final _port = TextEditingController(text: widget.server?['port']?.toString() ?? '');
  late final _health = TextEditingController(text: widget.server?['health_url'] ?? '');
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      title: widget.server == null ? 'Add dev server' : 'Edit server',
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name', hintText: 'Web frontend')),
          const SizedBox(height: 10),
          TextField(
            controller: _cmd,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(labelText: 'Command', hintText: 'npm run dev'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cwd,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(labelText: 'Working folder', hintText: r'C:\code\my-app'),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _port,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Port', hintText: '5173'),
                onChanged: (v) {
                  if (_health.text.isEmpty || _health.text.startsWith('http://localhost:')) {
                    _health.text = v.isEmpty ? '' : 'http://localhost:$v';
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: TextField(controller: _health, decoration: const InputDecoration(labelText: 'Health URL', hintText: 'http://localhost:5173')),
            ),
          ]),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    if (_name.text.trim().isEmpty || _cmd.text.trim().isEmpty) {
                      toast(context, 'Name and command are required', error: true);
                      return;
                    }
                    setState(() => _saving = true);
                    await _guard(context, () async {
                      await context.read<OpsStore>().saveServer({
                        if (widget.server != null) 'id': widget.server!['id'],
                        'name': _name.text.trim(),
                        'command': _cmd.text.trim(),
                        'cwd': _cwd.text.trim(),
                        'port': _port.text.trim(),
                        'health_url': _health.text.trim(),
                      });
                      if (context.mounted) Navigator.pop(context);
                    });
                    if (mounted) setState(() => _saving = false);
                  },
            child: const Text('Save'),
          ),
        ]),
      ),
    );
  }
}

class LogsScreen extends StatefulWidget {
  final Map<String, dynamic> server;
  const LogsScreen({super.key, required this.server});
  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  List<String> _lines = [];
  Timer? _t;
  bool _follow = true;
  final _scroll = ScrollController();
  String? _ai;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 2), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await context.read<OpsStore>().serverLogs(widget.server['id'], lines: 500);
      if (!mounted) return;
      final changed = l.length != _lines.length || (l.isNotEmpty && _lines.isNotEmpty && l.last != _lines.last);
      setState(() => _lines = l);
      if (changed && _follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final hasKey = context.read<GeminiService>().ready;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.server['name']),
        actions: [
          IconButton(
            tooltip: _follow ? 'Following' : 'Follow',
            icon: Icon(_follow ? Icons.vertical_align_bottom_rounded : Icons.pause_rounded),
            onPressed: () => setState(() => _follow = !_follow),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _lines.join('\n')));
              toast(context, 'Logs copied');
            },
          ),
        ],
      ),
      body: Column(children: [
        if (_ai != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(child: AiResultCard(title: 'Log analysis', text: _ai!, onClose: () => setState(() => _ai = null))),
            ),
          ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(16)),
            child: _lines.isEmpty
                ? const Center(child: Text('No output yet. Logs appear for servers started from PocketOps.', style: TextStyle(color: Colors.white54)))
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _lines.length,
                    itemBuilder: (_, i) {
                      final l = _lines[i];
                      final lower = l.toLowerCase();
                      final c = lower.contains('error') || lower.contains('fail')
                          ? const Color(0xFFFCA5A5)
                          : lower.contains('warn')
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFFE2E8F0);
                      return SelectableText(l, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c, height: 1.35));
                    },
                  ),
          ),
        ),
        if (hasKey)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                width: double.infinity,
                child: AiButton(
                  label: 'Explain these logs',
                  loading: _busy,
                  onPressed: _lines.isEmpty
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          await _guard(context, () async {
                            final r = await context.read<OpsStore>().aiExplainLogs(widget.server['name'], _lines.length > 200 ? _lines.sublist(_lines.length - 200) : _lines);
                            setState(() => _ai = r);
                          });
                          if (mounted) setState(() => _busy = false);
                        },
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────────── Terminal ─────────────────────────────

class _Run {
  final String command;
  final DateTime at;
  Map<String, dynamic>? result;
  String? ai;
  _Run(this.command) : at = DateTime.now();
}

class TerminalScreen extends StatefulWidget {
  final String? initialCommand;
  const TerminalScreen({super.key, this.initialCommand});
  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  late final _cmd = TextEditingController(text: widget.initialCommand ?? '');
  final _cwd = TextEditingController();
  String _shell = 'powershell';
  final List<_Run> _runs = [];
  bool _running = false;
  bool _aiBusy = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _cmd.dispose();
    _cwd.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _exec([String? command]) async {
    final c = (command ?? _cmd.text).trim();
    if (c.isEmpty || _running) return;
    final run = _Run(c);
    setState(() {
      _runs.add(run);
      _running = true;
    });
    _cmd.clear();
    _toBottom();
    try {
      run.result = await context.read<OpsStore>().exec(c, cwd: _cwd.text.trim().isEmpty ? null : _cwd.text.trim(), shell: _shell, timeout: 120);
    } on OpsException catch (e) {
      run.result = {'code': -1, 'stdout': '', 'stderr': e.message, 'ms': 0};
    } finally {
      if (mounted) setState(() => _running = false);
      _toBottom();
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _aiGenerate() async {
    final goal = await promptText(context, 'Describe what you want to do', hint: 'e.g. find the 10 largest files in Downloads', maxLines: 3, action: 'Generate');
    if (goal == null || goal.trim().isEmpty || !mounted) return;
    setState(() => _aiBusy = true);
    await _guard(context, () async {
      final r = jsonDecode(await context.read<OpsStore>().aiCommand(goal));
      _cmd.text = r['command'] ?? '';
      if (mounted) toast(context, '${r['dangerous'] == true ? '⚠️ Review carefully. ' : ''}${r['explanation'] ?? ''}');
    });
    if (mounted) setState(() => _aiBusy = false);
  }

  Future<void> _saveSnippet() async {
    final c = _cmd.text.trim();
    if (c.isEmpty) {
      toast(context, 'Type a command first', error: true);
      return;
    }
    final name = await promptText(context, 'Save command as', hint: 'e.g. Git status');
    if (name == null || name.trim().isEmpty || !mounted) return;
    await context.read<OpsStore>().saveSnippet(CommandSnippet(name: name.trim(), command: c, cwd: _cwd.text.trim()));
    if (mounted) toast(context, 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<OpsStore>();
    final hasKey = context.read<GeminiService>().ready;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terminal'),
        actions: [
          SegmentedButton<String>(
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [ButtonSegment(value: 'powershell', label: Text('PS')), ButtonSegment(value: 'cmd', label: Text('cmd'))],
            selected: {_shell},
            onSelectionChanged: (s) => setState(() => _shell = s.first),
          ),
          IconButton(icon: const Icon(Icons.delete_sweep_outlined), onPressed: () => setState(_runs.clear)),
        ],
      ),
      body: Column(children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            children: [
              for (final s in ops.snippets)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InputChip(
                    avatar: const Icon(Icons.bolt_rounded, size: 16),
                    label: Text(s.name),
                    onPressed: () {
                      if (s.cwd.isNotEmpty) _cwd.text = s.cwd;
                      _exec(s.command);
                    },
                    onDeleted: () async {
                      if (await confirmDialog(context, 'Delete "${s.name}"?', s.command)) ops.deleteSnippet(s);
                    },
                  ),
                ),
              for (final q in const [
                ('git status', 'git status'),
                ('IP config', 'ipconfig'),
                ('Top memory', r'Get-Process | Sort-Object WS -Descending | Select-Object -First 10 Name,Id,@{n="MB";e={[int]($_.WS/1MB)}}'),
                ('Node version', 'node -v; npm -v'),
                ('Disk space', 'Get-PSDrive -PSProvider FileSystem'),
              ])
                if (!ops.snippets.any((s) => s.command == q.$2))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(label: Text(q.$1), onPressed: () => _cmd.text = q.$2),
                  ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(16)),
            child: _runs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Run PowerShell or cmd commands on your PC.\nOutput appears here.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, height: 1.5)),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _runs.length,
                    itemBuilder: (_, i) => _runView(_runs[i], hasKey),
                  ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Column(children: [
              TextField(
                controller: _cwd,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: r'Working folder (optional), e.g. C:\code\app',
                  prefixIcon: Icon(Icons.folder_open_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                if (hasKey)
                  IconButton.filledTonal(
                    tooltip: 'AI: generate command',
                    onPressed: _aiBusy ? null : _aiGenerate,
                    icon: _aiBusy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _cmd,
                    style: const TextStyle(fontFamily: 'monospace'),
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _exec(),
                    decoration: InputDecoration(
                      hintText: _shell == 'powershell' ? 'PS> command' : 'C:\\> command',
                      suffixIcon: IconButton(icon: const Icon(Icons.bookmark_add_outlined), onPressed: _saveSnippet),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: _running ? null : _exec,
                  icon: _running
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.play_arrow_rounded),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _runView(_Run r, bool hasKey) {
    final res = r.result;
    final ok = res != null && res['code'] == 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(_shell == 'cmd' ? '> ' : 'PS> ', style: const TextStyle(color: Color(0xFF818CF8), fontFamily: 'monospace', fontWeight: FontWeight.w700)),
          Expanded(child: SelectableText(r.command, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 12.5))),
        ]),
        const SizedBox(height: 4),
        if (res == null)
          const Text('running…', style: TextStyle(color: Colors.white38, fontFamily: 'monospace', fontSize: 12))
        else ...[
          if ((res['stdout'] ?? '').toString().isNotEmpty)
            SelectableText((res['stdout'] as String).trimRight(),
                style: const TextStyle(color: Color(0xFFE2E8F0), fontFamily: 'monospace', fontSize: 11.5, height: 1.35)),
          if ((res['stderr'] ?? '').toString().isNotEmpty)
            SelectableText((res['stderr'] as String).trimRight(),
                style: const TextStyle(color: Color(0xFFFCA5A5), fontFamily: 'monospace', fontSize: 11.5, height: 1.35)),
          const SizedBox(height: 4),
          Row(children: [
            Text('exit ${res['code']} · ${res['ms']} ms',
                style: TextStyle(color: ok ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5), fontSize: 11, fontFamily: 'monospace')),
            const Spacer(),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: '${res['stdout']}${res['stderr']}'));
                toast(context, 'Output copied');
              },
              child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.copy_rounded, size: 15, color: Colors.white54)),
            ),
            if (hasKey)
              InkWell(
                onTap: () async {
                  await _guard(context, () async {
                    final a = await context.read<OpsStore>().aiExplainOutput(r.command, res);
                    setState(() => r.ai = a);
                  });
                },
                child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.auto_awesome, size: 15, color: Color(0xFFC4B5FD))),
              ),
          ]),
          if (r.ai != null) Padding(padding: const EdgeInsets.only(top: 6), child: AiResultCard(text: r.ai!, onClose: () => setState(() => r.ai = null))),
        ],
      ]),
    );
  }
}

// ───────────────────────────── Network ─────────────────────────────

class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});
  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  Map<String, dynamic>? _net;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final n = await context.read<OpsStore>().network();
      if (mounted) setState(() => _net = n);
    } on OpsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<OpsStore>().stats;
    return Scaffold(
      appBar: AppBar(title: const Text('Network'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: _net == null
          ? Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                if (s != null)
                  Row(children: [
                    Expanded(child: StatTile(label: 'Upload now', value: fmtRate(s['net']['up']), icon: Icons.north_rounded, color: AppColors.pink, sub: 'Total ${fmtBytes(s['net']['total_sent'])}')),
                    const SizedBox(width: 10),
                    Expanded(child: StatTile(label: 'Download now', value: fmtRate(s['net']['down']), icon: Icons.south_rounded, color: AppColors.info, sub: 'Total ${fmtBytes(s['net']['total_recv'])}')),
                  ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: StatTile(label: 'Connections', value: '${_net!['established']}', icon: Icons.link_rounded, color: AppColors.success)),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile(label: 'Listening ports', value: '${_net!['listening']}', icon: Icons.hearing_rounded, color: AppColors.warning)),
                ]),
                const SectionHeader('Interfaces'),
                for (final i in (_net!['interfaces'] as List))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: Row(children: [
                        Icon(Icons.settings_ethernet_rounded, color: i['up'] == true ? AppColors.success : AppColors.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(i['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text('${(i['ipv4'] as List).join(', ')}${(i['speed'] ?? 0) > 0 ? ' · ${i['speed']} Mbps' : ''}',
                                style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('↑ ${fmtBytes(i['sent'])}', style: const TextStyle(fontSize: 12)),
                          Text('↓ ${fmtBytes(i['recv'])}', style: const TextStyle(fontSize: 12)),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
    );
  }
}

// ───────────────────────────── Screenshot ─────────────────────────────

class ScreenshotScreen extends StatefulWidget {
  const ScreenshotScreen({super.key});
  @override
  State<ScreenshotScreen> createState() => _ScreenshotScreenState();
}

class _ScreenshotScreenState extends State<ScreenshotScreen> {
  Uint8List? _png;
  bool _loading = false;
  String? _error;
  DateTime? _at;

  @override
  void initState() {
    super.initState();
    _grab();
  }

  Future<void> _grab() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final b = await context.read<OpsStore>().screenshot();
      if (mounted) setState(() {
        _png = b;
        _at = DateTime.now();
      });
    } on OpsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveToBrain() async {
    if (_png == null) return;
    final path = await LocalDb.instance.saveMedia(_png!, 'png');
    if (!mounted) return;
    await context.read<BrainStore>().add(BrainItem(
          type: 'image',
          title: 'Desktop screenshot ${fmtFull(_at ?? DateTime.now())}',
          filePath: path,
          mimeType: 'image/png',
          tags: ['screenshot', 'desktop'],
        ));
    if (mounted) toast(context, 'Saved to BrainVault');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Desktop screen'),
        actions: [
          if (_png != null) IconButton(tooltip: 'Save to BrainVault', onPressed: _saveToBrain, icon: const Icon(Icons.psychology_rounded)),
          IconButton(onPressed: _loading ? null : _grab, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading && _png == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
              : _png == null
                  ? const SizedBox()
                  : Column(children: [
                      if (_loading) const LinearProgressIndicator(),
                      Expanded(
                        child: InteractiveViewer(
                          maxScale: 6,
                          child: Center(child: Image.memory(_png!, gaplessPlayback: true)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('Captured ${fmtTime(_at!)} · pinch to zoom', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      ),
                    ]),
    );
  }
}

// ───────────────────────────── Sheets ─────────────────────────────

void showPowerSheet(BuildContext context) {
  final ops = context.read<OpsStore>();
  Future<void> run(String action, String label, {bool confirm = false}) async {
    if (confirm && !await confirmDialog(context, '$label your PC?', 'The PC will $label in 30 seconds. You can cancel from here.', confirm: label)) return;
    if (!context.mounted) return;
    await _guard(context, () async {
      final m = await ops.action(action);
      if (context.mounted) {
        Navigator.pop(context);
        toast(context, m);
      }
    });
  }

  showAppSheet(
    context,
    SheetScaffold(
      title: 'Power',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.lock_outline_rounded), title: const Text('Lock screen'), onTap: () => run('lock', 'Lock')),
        ListTile(leading: const Icon(Icons.bedtime_outlined), title: const Text('Sleep'), onTap: () => run('sleep', 'Sleep', confirm: true)),
        ListTile(leading: const Icon(Icons.volume_off_outlined), title: const Text('Toggle mute'), onTap: () => run('volume_mute', 'Mute')),
        ListTile(leading: const Icon(Icons.restart_alt_rounded), title: const Text('Restart'), onTap: () => run('restart', 'Restart', confirm: true)),
        ListTile(
            leading: const Icon(Icons.power_settings_new_rounded, color: AppColors.danger),
            title: const Text('Shut down', style: TextStyle(color: AppColors.danger)),
            onTap: () => run('shutdown', 'Shut down', confirm: true)),
        ListTile(leading: const Icon(Icons.cancel_outlined), title: const Text('Cancel pending shutdown/restart'), onTap: () => run('cancel_shutdown', 'Cancel')),
      ]),
    ),
  );
}

void showClipboardSheet(BuildContext context) {
  final ops = context.read<OpsStore>();
  final c = TextEditingController();
  showAppSheet(
    context,
    SheetScaffold(
      title: 'Clipboard sync',
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: c, maxLines: 5, minLines: 3, decoration: const InputDecoration(hintText: 'Text to send to desktop clipboard')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.download_rounded),
              label: const Text('Get from PC'),
              onPressed: () => _guard(context, () async {
                final t = await ops.clipboard();
                c.text = t;
                await Clipboard.setData(ClipboardData(text: t));
                if (context.mounted) toast(context, 'Desktop clipboard copied to phone');
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              icon: const Icon(Icons.upload_rounded),
              label: const Text('Send to PC'),
              onPressed: () => _guard(context, () async {
                if (c.text.isEmpty) {
                  final d = await Clipboard.getData('text/plain');
                  c.text = d?.text ?? '';
                }
                if (c.text.isEmpty) return;
                final m = await ops.action('clipboard_set', c.text);
                if (context.mounted) toast(context, m);
              }),
            ),
          ),
        ]),
      ]),
    ),
  );
}

void showLaunchSheet(BuildContext context) {
  final ops = context.read<OpsStore>();
  final c = TextEditingController();
  String mode = 'open_url';
  showAppSheet(
    context,
    StatefulBuilder(
      builder: (ctx, setS) => SheetScaffold(
        title: 'Launch on desktop',
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'open_url', label: Text('URL')),
              ButtonSegment(value: 'open_app', label: Text('App')),
              ButtonSegment(value: 'open_folder', label: Text('Folder')),
              ButtonSegment(value: 'notify', label: Text('Message')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => setS(() => mode = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            decoration: InputDecoration(
              hintText: switch (mode) {
                'open_url' => 'https://github.com',
                'open_app' => 'code  /  notepad  /  C:\\path\\app.exe',
                'open_folder' => r'C:\code\project',
                _ => 'Message to show on screen',
              },
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _guard(ctx, () async {
              if (c.text.trim().isEmpty) return;
              final m = await ops.action(mode, c.text.trim());
              if (ctx.mounted) {
                Navigator.pop(ctx);
                toast(context, m);
              }
            }),
            child: const Text('Send'),
          ),
        ]),
      ),
    ),
  );
}
