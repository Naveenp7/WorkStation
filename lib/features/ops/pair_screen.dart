import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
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
  bool _scanned = false;
  List<DiscoveredAgent> _found = [];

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
        if (r.length == 1 && _host.text.isEmpty) _select(r.first);
      });
    } catch (e) {
      if (mounted) toast(context, 'Scan failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _select(DiscoveredAgent a) {
    _host.text = a.host;
    _port.text = '${a.port}';
    _name.text = a.name;
  }

  Future<void> _connect() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 47800;
    final code = _code.text.trim();
    if (host.isEmpty || code.isEmpty) {
      toast(context, 'Enter the PC address and pairing code', error: true);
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
      appBar: AppBar(title: Text(widget.edit == null ? 'Pair your PC' : 'Edit connection')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          SectionHeader('On this Wi-Fi',
              trailing: _scanning
                  ? Padding(padding: const EdgeInsets.only(right: 8), child: PulseDot(AppColors.accent, size: 7))
                  : TextButton.icon(onPressed: _scan, icon: const Icon(Ic.scan, size: 16), label: const Text('Scan again'))),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _found.isEmpty
                ? AppCard(
                    key: ValueKey('$_scanning$_scanned'),
                    child: Row(children: [
                      if (_scanning) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) else Icon(Ic.pc, color: AppColors.faint),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _scanning
                              ? 'Looking for PCs running PocketOps…'
                              : _scanned
                                  ? 'Nothing found. Check that start_agent.bat is running and both devices share the same Wi-Fi — or type the address below.'
                                  : 'Tap Scan to look for your PC.',
                          style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.4),
                        ),
                      ),
                    ]),
                  )
                : Column(
                    key: const ValueKey('found'),
                    children: staggered([
                      for (final a in _found)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            borderColor: _host.text == a.host ? AppColors.ink : null,
                            onTap: () => setState(() => _select(a)),
                            child: Row(children: [
                              Icon(Ic.pc, color: AppColors.text),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(a.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
                                  Text('${a.host}:${a.port}', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                                ]),
                              ),
                              AnimatedOpacity(
                                opacity: _host.text == a.host ? 1 : 0,
                                duration: const Duration(milliseconds: 180),
                                child: Icon(Ic.check, size: 18, color: AppColors.text),
                              ),
                            ]),
                          ),
                        ),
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
            Expanded(child: TextField(controller: _port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Port'))),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            style: mono(size: 17, color: AppColors.text).copyWith(letterSpacing: 3, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(labelText: 'Pairing code', hintText: 'ABCD-1234'),
          ),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: InputDecoration(suffixIcon: MicButton(controller: _name), labelText: 'Name · optional', hintText: 'Work PC')),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _connecting ? null : _connect,
            child: _connecting
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onInk))
                : const Text('Connect'),
          ),
          const SizedBox(height: 14),
          Text('The code is shown in the agent window on your PC. Everything stays on your local network.',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
