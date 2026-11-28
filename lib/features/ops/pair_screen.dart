import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/ops_store.dart';

class PairScreen extends StatefulWidget {
  final Device? edit;
  const PairScreen({super.key, this.edit});
  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  late final _host = TextEditingController(text: widget.edit?.host ?? '');
  late final _port = TextEditingController(text: '${widget.edit?.port ?? 47800}');
  late final _code = TextEditingController(text: widget.edit?.token ?? '');
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  bool _scanning = false;
  bool _connecting = false;
  List<DiscoveredAgent> _found = [];
  bool _scanned = false;

  @override
  void initState() {
    super.initState();
    if (widget.edit == null) WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    try {
      final r = await context.read<OpsStore>().discover();
      setState(() {
        _found = r;
        _scanned = true;
        if (r.length == 1 && _host.text.isEmpty) {
          _host.text = r.first.host;
          _port.text = '${r.first.port}';
          _name.text = r.first.name;
        }
      });
    } catch (e) {
      if (mounted) toast(context, 'Scan failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _connect() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 47800;
    final code = _code.text.trim();
    if (host.isEmpty || code.isEmpty) {
      toast(context, 'Enter the address and pairing code', error: true);
      return;
    }
    setState(() => _connecting = true);
    final ops = context.read<OpsStore>();
    try {
      final agentName = await ops.testDevice(host, port, code);
      await ops.addDevice(_name.text.trim().isEmpty ? agentName : _name.text.trim(), host, port, code);
      if (mounted) {
        toast(context, 'Connected to $agentName');
        Navigator.pop(context);
      }
    } on OpsException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? 'Add desktop' : 'Edit connection')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          SectionHeader('Found on your network',
              trailing: _scanning
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton.icon(onPressed: _scan, icon: const Icon(Icons.radar_rounded, size: 18), label: const Text('Scan'))),
          if (_found.isEmpty)
            AppCard(
              child: Row(children: [
                Icon(_scanning ? Icons.wifi_find_rounded : Icons.search_off_rounded, color: AppColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _scanning
                        ? 'Looking for PocketOps agents on this Wi-Fi…'
                        : _scanned
                            ? 'No agent found. Make sure start_agent.bat is running and the PC is on the same Wi-Fi — or enter the address shown in the agent window below.'
                            : 'Tap Scan to search your Wi-Fi.',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.35),
                  ),
                ),
              ]),
            )
          else
            for (final a in _found)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  borderColor: _host.text == a.host ? AppColors.primary : null,
                  onTap: () => setState(() {
                    _host.text = a.host;
                    _port.text = '${a.port}';
                    _name.text = a.name;
                  }),
                  child: Row(children: [
                    const IconBadge(Icons.desktop_windows_rounded, color: AppColors.ops),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${a.host}:${a.port}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      ]),
                    ),
                    if (_host.text == a.host) const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                  ]),
                ),
              ),
          const SectionHeader('Connection'),
          Row(children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _host,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'PC address', hintText: '192.168.1.20'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(controller: _port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Port')),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(letterSpacing: 2, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Pairing code', hintText: 'ABCD-1234', prefixIcon: Icon(Icons.password_rounded)),
          ),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name (optional)', hintText: 'Work PC')),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _connecting ? null : _connect,
            icon: _connecting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.link_rounded),
            label: const Text('Connect'),
          ),
          const SizedBox(height: 16),
          const Text(
            'The pairing code is shown in the agent window on your PC. All traffic stays on your local network.',
            style: TextStyle(color: AppColors.muted, fontSize: 12.5),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
