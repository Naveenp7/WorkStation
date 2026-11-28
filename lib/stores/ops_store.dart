import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/db.dart';
import '../core/gemini.dart';
import '../core/models.dart';
import '../core/notifications.dart';
import '../core/settings.dart';
import '../core/utils.dart';

class OpsException implements Exception {
  final String message;
  OpsException(this.message);
  @override
  String toString() => message;
}

class Sample {
  final DateTime t;
  final double cpu, mem, up, down;
  final double? gpu;
  Sample(this.t, this.cpu, this.mem, this.up, this.down, this.gpu);
}

class DiscoveredAgent {
  final String host;
  final int port;
  final String name;
  DiscoveredAgent(this.host, this.port, this.name);
}

enum ConnState { none, connecting, online, offline, unauthorized }

class OpsStore extends ChangeNotifier {
  final GeminiService ai;
  final SettingsStore settings;
  OpsStore(this.ai, this.settings);

  final _db = LocalDb.instance;
  List<Device> devices = [];
  List<CommandSnippet> snippets = [];
  String? activeId;
  ConnState state = ConnState.none;
  String? lastError;
  Map<String, dynamic>? stats;
  Map<String, dynamic>? system;
  final List<Sample> history = [];
  Timer? _timer;
  bool _polling = false;
  int _failures = 0;
  int _cpuHigh = 0, _ramHigh = 0;
  DateTime? _lastAlert;
  final List<String> alerts = [];

  Device? get active {
    for (final d in devices) {
      if (d.id == activeId) return d;
    }
    return devices.isNotEmpty ? devices.first : null;
  }

  bool get online => state == ConnState.online;

  Future<void> load() async {
    devices = (await _db.all('devices')).map(Device.fromJson).toList();
    snippets = (await _db.all('snippets')).map(CommandSnippet.fromJson).toList();
    snippets.sort((a, b) => a.name.compareTo(b.name));
    final meta = await _db.all('meta_ops');
    if (meta.isNotEmpty) activeId = meta.first['activeId'];
    if (active != null) startPolling();
    notifyListeners();
  }

  // ───────── HTTP ─────────

  Future<dynamic> _req(String method, String path,
      {Map<String, dynamic>? body, Device? device, Duration timeout = const Duration(seconds: 8), bool raw = false}) async {
    final d = device ?? active;
    if (d == null) throw OpsException('No desktop paired yet.');
    final uri = Uri.parse('${d.baseUrl}$path');
    final headers = {'X-Token': d.token, 'Content-Type': 'application/json'};
    http.Response res;
    try {
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(timeout);
        case 'DELETE':
          res = await http.delete(uri, headers: headers).timeout(timeout);
        default:
          res = await http.get(uri, headers: headers).timeout(timeout);
      }
    } on TimeoutException {
      throw OpsException('Desktop did not respond. Is the agent running and on the same Wi-Fi?');
    } on SocketException {
      throw OpsException('Cannot reach ${d.host}:${d.port}. Check the agent and your Wi-Fi.');
    } on http.ClientException catch (e) {
      throw OpsException('Connection error: ${e.message}');
    }
    if (res.statusCode == 401) {
      throw OpsException('Pairing code rejected. Re-enter the code shown on your desktop.');
    }
    if (raw) {
      if (res.statusCode != 200) throw OpsException(_err(res));
      return res.bodyBytes;
    }
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw OpsException('Unexpected response from desktop (${res.statusCode}).');
    }
    if (res.statusCode >= 400) throw OpsException(data is Map ? (data['error'] ?? 'Error ${res.statusCode}') : 'Error');
    return data;
  }

  String _err(http.Response r) {
    try {
      return jsonDecode(r.body)['error'] ?? 'Error ${r.statusCode}';
    } catch (_) {
      return 'Error ${r.statusCode}';
    }
  }

  // ───────── Devices ─────────

  /// Validates host + code; returns agent name.
  Future<String> testDevice(String host, int port, String token) async {
    final d = Device(name: '', host: host, port: port, token: token.toUpperCase().replaceAll('-', '').replaceAll(' ', ''));
    final r = await _req('GET', '/api/ping', device: d, timeout: const Duration(seconds: 5));
    if (r['app'] != 'pocketops') throw OpsException('That address is not a PocketOps agent.');
    if (r['auth'] != true) throw OpsException('Pairing code is incorrect.');
    return r['name'] ?? host;
  }

  Future<Device> addDevice(String name, String host, int port, String token) async {
    final existing = devices.where((d) => d.host == host && d.port == port);
    final d = existing.isNotEmpty ? existing.first : Device(name: name, host: host, port: port, token: '');
    d
      ..name = name
      ..token = token.toUpperCase().replaceAll('-', '').replaceAll(' ', '')
      ..lastSeen = DateTime.now();
    if (!devices.contains(d)) devices.add(d);
    await _db.put('devices', d.id, d.toJson());
    await setActive(d);
    return d;
  }

  Future<void> removeDevice(Device d) async {
    devices.remove(d);
    await _db.remove('devices', d.id);
    if (activeId == d.id) {
      activeId = devices.isNotEmpty ? devices.first.id : null;
      await _db.put('meta_ops', 'meta', {'id': 'meta', 'activeId': activeId});
      stats = null;
      system = null;
      history.clear();
      state = ConnState.none;
      if (active == null) stopPolling();
    }
    notifyListeners();
  }

  Future<void> setActive(Device d) async {
    activeId = d.id;
    await _db.put('meta_ops', 'meta', {'id': 'meta', 'activeId': d.id});
    stats = null;
    system = null;
    history.clear();
    state = ConnState.connecting;
    notifyListeners();
    startPolling();
  }

  Future<List<DiscoveredAgent>> discover() async {
    final found = <String, DiscoveredAgent>{};
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.broadcastEnabled = true;
      final msg = utf8.encode('POCKETOPS_DISCOVER');
      final targets = <InternetAddress>{InternetAddress('255.255.255.255')};
      try {
        for (final iface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
          for (final a in iface.addresses) {
            final p = a.address.split('.');
            if (p.length == 4) targets.add(InternetAddress('${p[0]}.${p[1]}.${p[2]}.255'));
          }
        }
      } catch (_) {}
      sock.listen((e) {
        if (e == RawSocketEvent.read) {
          final dg = sock!.receive();
          if (dg == null) return;
          try {
            final j = jsonDecode(utf8.decode(dg.data));
            if (j['app'] == 'pocketops') {
              final host = dg.address.address;
              found[host] = DiscoveredAgent(host, (j['port'] as num?)?.toInt() ?? 47800, j['name'] ?? host);
            }
          } catch (_) {}
        }
      });
      for (var i = 0; i < 3; i++) {
        for (final t in targets) {
          try {
            sock.send(msg, t, 47801);
          } catch (_) {}
        }
        await Future.delayed(const Duration(milliseconds: 700));
      }
    } finally {
      sock?.close();
    }
    return found.values.toList();
  }

  // ───────── Polling ─────────

  void startPolling() {
    _timer?.cancel();
    if (active == null) return;
    _poll();
    _timer = Timer.periodic(Duration(seconds: settings.pollSeconds.clamp(1, 30)), (_) => _poll());
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  /// Pause network polling while the app is in the background.
  void pause() => stopPolling();
  void resume() {
    if (active != null) startPolling();
  }

  Future<void> refreshNow() => _poll(force: true);

  Future<void> _poll({bool force = false}) async {
    if (_polling && !force) return;
    final d = active;
    if (d == null) return;
    _polling = true;
    try {
      final s = await _req('GET', '/api/stats', timeout: const Duration(seconds: 5)) as Map<String, dynamic>;
      if (state != ConnState.online || system == null) {
        try {
          system = await _req('GET', '/api/system') as Map<String, dynamic>;
          final h = await _req('GET', '/api/history') as Map<String, dynamic>;
          history
            ..clear()
            ..addAll((h['samples'] as List).map((e) => Sample(
                  DateTime.fromMillisecondsSinceEpoch((e['t'] as num).toInt()),
                  (e['cpu'] as num).toDouble(),
                  (e['mem'] as num).toDouble(),
                  (e['up'] as num).toDouble(),
                  (e['down'] as num).toDouble(),
                  (e['gpu'] as num?)?.toDouble(),
                )));
        } catch (_) {}
      }
      stats = s;
      _failures = 0;
      state = ConnState.online;
      lastError = null;
      d.lastSeen = DateTime.now();
      final gpus = (s['gpus'] as List?) ?? [];
      history.add(Sample(
        DateTime.now(),
        (s['cpu']['percent'] as num).toDouble(),
        (s['mem']['percent'] as num).toDouble(),
        (s['net']['up'] as num).toDouble(),
        (s['net']['down'] as num).toDouble(),
        gpus.isNotEmpty ? (gpus.first['util'] as num?)?.toDouble() : null,
      ));
      if (history.length > 600) history.removeRange(0, history.length - 600);
      _checkAlerts();
    } on OpsException catch (e) {
      _failures++;
      lastError = e.message;
      if (e.message.contains('Pairing code')) {
        state = ConnState.unauthorized;
      } else if (_failures >= 2 || state != ConnState.online) {
        state = ConnState.offline;
        _maybeRediscover();
      }
    } catch (e) {
      _failures++;
      lastError = e.toString();
      if (_failures >= 2) state = ConnState.offline;
    } finally {
      _polling = false;
      notifyListeners();
    }
  }

  DateTime? _lastRediscover;
  bool _rediscovering = false;

  /// The PC may have rebooted with a new Wi-Fi address (DHCP). Scan the
  /// network and reconnect to the agent that still accepts our pairing code.
  Future<void> _maybeRediscover() async {
    final d = active;
    if (d == null || _rediscovering) return;
    if (_lastRediscover != null && DateTime.now().difference(_lastRediscover!).inSeconds < 30) return;
    _rediscovering = true;
    _lastRediscover = DateTime.now();
    try {
      final found = await discover();
      found.sort((a, b) => (b.name == d.name ? 1 : 0) - (a.name == d.name ? 1 : 0));
      for (final a in found) {
        if (a.host == d.host && a.port == d.port) continue;
        try {
          final probe = Device(name: d.name, host: a.host, port: a.port, token: d.token);
          final r = await _req('GET', '/api/ping', device: probe, timeout: const Duration(seconds: 3));
          if (r['auth'] == true) {
            d
              ..host = a.host
              ..port = a.port;
            await _db.put('devices', d.id, d.toJson());
            _failures = 0;
            state = ConnState.connecting;
            notifyListeners();
            _poll(force: true);
            return;
          }
        } catch (_) {}
      }
    } catch (_) {
    } finally {
      _rediscovering = false;
    }
  }

  void _checkAlerts() {
    final s = stats!;
    final cpu = (s['cpu']['percent'] as num).toDouble();
    final ram = (s['mem']['percent'] as num).toDouble();
    _cpuHigh = cpu >= settings.cpuAlert ? _cpuHigh + 1 : 0;
    _ramHigh = ram >= settings.ramAlert ? _ramHigh + 1 : 0;
    final canAlert = _lastAlert == null || DateTime.now().difference(_lastAlert!).inMinutes >= 5;
    if (!canAlert) return;
    String? msg;
    if (_cpuHigh >= 5) msg = 'CPU has been at ${cpu.round()}% on ${active?.name}';
    if (_ramHigh >= 5) msg = 'Memory usage is ${ram.round()}% on ${active?.name}';
    for (final disk in (s['disks'] as List? ?? [])) {
      if ((disk['percent'] as num) >= 95) msg ??= 'Disk ${disk['mount']} is ${(disk['percent'] as num).round()}% full';
    }
    if (msg != null) {
      _lastAlert = DateTime.now();
      alerts.insert(0, '${fmtTime(DateTime.now())} · $msg');
      if (alerts.length > 20) alerts.removeLast();
      if (settings.notifications) Notifier.instance.showNow('ops-alert', 'Desktop alert', msg);
    }
  }

  // ───────── API wrappers ─────────

  Future<List<Map<String, dynamic>>> processes({String sort = 'cpu', int limit = 150}) async {
    final r = await _req('GET', '/api/processes?sort=$sort&limit=$limit');
    return List<Map<String, dynamic>>.from(r['processes']);
  }

  Future<String> killProcess(int pid, {bool tree = false}) async {
    final r = await _req('POST', '/api/processes/kill', body: {'pid': pid, 'tree': tree});
    return r['message'] ?? 'Done';
  }

  Future<Map<String, dynamic>> network() async => Map<String, dynamic>.from(await _req('GET', '/api/network'));

  Future<List<Map<String, dynamic>>> ports() async {
    final r = await _req('GET', '/api/ports');
    return List<Map<String, dynamic>>.from(r['ports']);
  }

  Future<List<Map<String, dynamic>>> servers() async {
    final r = await _req('GET', '/api/servers', timeout: const Duration(seconds: 15));
    return List<Map<String, dynamic>>.from(r['servers']);
  }

  Future<void> saveServer(Map<String, dynamic> s) => _req('POST', '/api/servers', body: s);
  Future<void> deleteServer(String id) => _req('DELETE', '/api/servers/$id');

  Future<String> serverAction(String id, String action) async {
    final r = await _req('POST', '/api/servers/$id/$action', timeout: const Duration(seconds: 20));
    return r['message'] ?? 'Done';
  }

  Future<List<String>> serverLogs(String id, {int lines = 300}) async {
    final r = await _req('GET', '/api/servers/$id/logs?lines=$lines');
    return List<String>.from(r['lines']);
  }

  Future<Map<String, dynamic>> exec(String command, {String? cwd, int timeout = 60, String shell = 'powershell'}) async {
    final r = await _req('POST', '/api/exec',
        body: {'command': command, 'cwd': cwd, 'timeout': timeout, 'shell': shell},
        timeout: Duration(seconds: timeout + 10));
    return Map<String, dynamic>.from(r);
  }

  Future<String> action(String action, [String? value]) async {
    final r = await _req('POST', '/api/action', body: {'action': action, 'value': value}, timeout: const Duration(seconds: 15));
    return r['message'] ?? 'Done';
  }

  // ───────── Files ─────────

  Future<Map<String, dynamic>> listFiles(String path) async =>
      Map<String, dynamic>.from(await _req('GET', '/api/files/list?path=${Uri.encodeComponent(path)}', timeout: const Duration(seconds: 15)));

  /// Streams a PC file into [target], reporting progress 0..1.
  Future<File> downloadFile(String remotePath, File target, {void Function(double)? onProgress}) async {
    final d = active;
    if (d == null) throw OpsException('No PC paired.');
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse('${d.baseUrl}/api/files/download?path=${Uri.encodeComponent(remotePath)}'))
        ..headers['X-Token'] = d.token;
      final res = await client.send(req).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        final body = await res.stream.bytesToString();
        String msg = 'Download failed (${res.statusCode})';
        try {
          msg = jsonDecode(body)['error'] ?? msg;
        } catch (_) {}
        throw OpsException(msg);
      }
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = target.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress?.call(got / total);
      }
      await sink.close();
      return target;
    } on SocketException {
      throw OpsException('Lost connection to your PC during the download.');
    } finally {
      client.close();
    }
  }

  Future<String> uploadFile(String folder, String name, File file) async {
    final d = active;
    if (d == null) throw OpsException('No PC paired.');
    final uri = Uri.parse('${d.baseUrl}/api/files/upload?dir=${Uri.encodeComponent(folder)}&name=${Uri.encodeComponent(name)}');
    final req = http.StreamedRequest('POST', uri)
      ..headers['X-Token'] = d.token
      ..contentLength = await file.length();
    try {
      final sending = http.Client().send(req);
      await req.sink.addStream(file.openRead());
      await req.sink.close();
      final res = await sending.timeout(const Duration(minutes: 10));
      final body = jsonDecode(await res.stream.bytesToString());
      if (res.statusCode != 200) throw OpsException(body['error'] ?? 'Upload failed');
      return body['message'] ?? 'Sent to your PC';
    } on OpsException {
      rethrow;
    } catch (_) {
      throw OpsException('Couldn’t send the file. Windows may not allow saving in this folder — try Downloads or Desktop.');
    }
  }

  Future<Map<String, dynamic>> media() async => Map<String, dynamic>.from(await _req('GET', '/api/media', timeout: const Duration(seconds: 6)));

  Future<Map<String, dynamic>> mediaAction(String action) async =>
      Map<String, dynamic>.from(await _req('POST', '/api/media', body: {'action': action}, timeout: const Duration(seconds: 8)));

  Future<String> clipboard() async => (await _req('GET', '/api/clipboard'))['text'] ?? '';

  Future<Uint8List> screenshot() async =>
      await _req('GET', '/api/screenshot', raw: true, timeout: const Duration(seconds: 20)) as Uint8List;

  Future<Map<String, dynamic>> health(String url) async =>
      Map<String, dynamic>.from(await _req('GET', '/api/health?url=${Uri.encodeComponent(url)}'));

  // ───────── Snippets ─────────

  Future<void> saveSnippet(CommandSnippet s) async {
    snippets.removeWhere((x) => x.id == s.id);
    snippets.add(s);
    snippets.sort((a, b) => a.name.compareTo(b.name));
    await _db.put('snippets', s.id, s.toJson());
    notifyListeners();
  }

  Future<void> deleteSnippet(CommandSnippet s) async {
    snippets.removeWhere((x) => x.id == s.id);
    await _db.remove('snippets', s.id);
    notifyListeners();
  }

  // ───────── AI ─────────

  String statusSummary({List<Map<String, dynamic>>? procs}) {
    final s = stats;
    if (s == null) return 'Desktop: not connected.';
    final b = StringBuffer();
    b.writeln('Desktop "${active?.name}" — ${s['os']}, host ${s['hostname']}, uptime ${fmtDuration((s['uptime'] as num).toInt())}');
    b.writeln('CPU ${s['cpu']['name']}: ${(s['cpu']['percent'] as num).toStringAsFixed(0)}% '
        '(${s['cpu']['cores']} cores / ${s['cpu']['threads']} threads${s['cpu']['freq'] != null ? ', ${(s['cpu']['freq'] as num).round()} MHz' : ''})');
    b.writeln('RAM: ${fmtBytes(s['mem']['used'])} / ${fmtBytes(s['mem']['total'])} (${s['mem']['percent']}%), swap ${fmtBytes(s['mem']['swap_used'])}/${fmtBytes(s['mem']['swap_total'])}');
    for (final g in (s['gpus'] as List)) {
      b.writeln('GPU ${g['name']}: ${g['util']}%${g['temp'] != null ? ', ${g['temp']}°C' : ''}'
          '${g['mem_total'] != null ? ', VRAM ${fmtBytes(g['mem_used'] ?? 0)}/${fmtBytes(g['mem_total'])}' : ''}');
    }
    for (final d in (s['disks'] as List)) {
      b.writeln('Disk ${d['mount']}: ${d['percent']}% used, ${fmtBytes(d['free'])} free');
    }
    b.writeln('Disk IO: read ${fmtRate(s['disk_io']['read'])}, write ${fmtRate(s['disk_io']['write'])}');
    b.writeln('Network: ↑ ${fmtRate(s['net']['up'])} ↓ ${fmtRate(s['net']['down'])}');
    if (s['battery'] != null) b.writeln('Battery ${s['battery']['percent']}% ${s['battery']['plugged'] == true ? '(plugged)' : ''}');
    b.writeln('Processes: ${s['process_count']}');
    if (history.length > 10) {
      final recent = history.sublist(history.length > 120 ? history.length - 120 : 0);
      final avgCpu = recent.fold<double>(0, (a, b) => a + b.cpu) / recent.length;
      final maxCpu = recent.fold<double>(0, (a, b) => b.cpu > a ? b.cpu : a);
      b.writeln('Recent CPU avg ${avgCpu.toStringAsFixed(0)}%, peak ${maxCpu.toStringAsFixed(0)}%');
    }
    if (procs != null) {
      b.writeln('\nTop processes by CPU:');
      for (final p in procs.take(15)) {
        b.writeln('- ${p['name']} (pid ${p['pid']}): CPU ${p['cpu']}%, RAM ${fmtBytes(p['rss'])}');
      }
    }
    return b.toString();
  }

  Future<String> aiDiagnose({String? question}) async {
    if (stats == null) throw OpsException('Connect to your desktop first.');
    List<Map<String, dynamic>>? procs;
    List<Map<String, dynamic>>? memProcs;
    try {
      procs = await processes(sort: 'cpu', limit: 20);
      memProcs = await processes(sort: 'mem', limit: 10);
    } catch (_) {}
    final ctx = StringBuffer(statusSummary(procs: procs));
    if (memProcs != null) {
      ctx.writeln('\nTop processes by memory:');
      for (final p in memProcs) {
        ctx.writeln('- ${p['name']} (pid ${p['pid']}): RAM ${fmtBytes(p['rss'])}');
      }
    }
    return ai.ask(
      '$ctx\n\n${question ?? 'Diagnose the health of this developer workstation.'}\n'
      'Respond with: **Health score** (0-100 with one-line verdict), **Findings** (bullets, cite numbers), '
      '**Likely causes**, **Recommended actions** (concrete, Windows-specific where possible, including PowerShell commands in code blocks if useful). Max 250 words.',
      system: 'You are PocketOps, an expert Windows systems engineer and DevOps assistant. Be precise and practical.',
    );
  }

  Future<String> aiExplainOutput(String command, Map<String, dynamic> result) => ai.ask(
        'I ran this on my Windows PC:\n```\n$command\n```\nExit code: ${result['code']}\n'
        'STDOUT:\n```\n${truncate(result['stdout'] ?? '', 6000)}\n```\nSTDERR:\n```\n${truncate(result['stderr'] ?? '', 4000)}\n```\n'
        'Explain the result briefly. If there is an error, explain the cause and give the fix (with exact commands).',
        system: 'You are an expert developer and Windows/PowerShell power user. Be concise.',
      );

  Future<String> aiCommand(String goal) async {
    final r = await ai.askJson(
      'Write a single Windows PowerShell command for this goal: "$goal". It must be safe and non-interactive. '
      'Prefer built-in cmdlets. Explain it in one sentence.',
      {
        'type': 'object',
        'properties': {
          'command': {'type': 'string'},
          'explanation': {'type': 'string'},
          'dangerous': {'type': 'boolean'},
        },
        'required': ['command', 'explanation'],
      },
    );
    return jsonEncode(r);
  }

  Future<String> aiExplainLogs(String name, List<String> lines) => ai.ask(
        'These are the latest logs of my dev server "$name":\n```\n${truncate(lines.join('\n'), 9000)}\n```\n'
        'Summarize status, highlight errors/warnings and how to fix them. Be brief.',
        system: 'You are an expert full-stack developer.',
      );

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
