import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backup.dart';
import '../../core/db.dart';
import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/notifications.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/brain_store.dart';
import '../../stores/chat_store.dart';
import '../../stores/ops_store.dart';
import '../../stores/work_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool _testing = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Notifier.instance.refreshExact().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _editKey() async {
    final s = context.read<SettingsStore>();
    final v = await promptText(context, 'Gemini API key', initial: s.apiKey, hint: 'Paste your key');
    if (v == null) return;
    await s.setApiKey(v);
    if (mounted) toast(context, v.trim().isEmpty ? 'API key removed' : 'API key saved');
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      await context.read<GeminiService>().testConnection();
      if (mounted) toast(context, 'Gemini is connected');
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _reloadAll() async {
    await context.read<WorkStore>().load();
    if (!mounted) return;
    await context.read<BrainStore>().load();
    if (!mounted) return;
    await context.read<OpsStore>().load();
    if (!mounted) return;
    await context.read<ChatStore>().load();
  }

  Future<void> _export({required bool share}) async {
    setState(() => _busy = true);
    try {
      final bytes = await BackupService.buildZip(context.read<SettingsStore>());
      final f = await BackupService.writeTemp(bytes);
      if (share) {
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Workstation backup'));
      } else {
        final uri = await FilePicker.saveFile(fileName: f.uri.pathSegments.last, bytes: bytes, mimeType: 'application/zip');
        if (uri != null && mounted) toast(context, 'Backup saved · ${fmtBytes(bytes.length)}');
      }
    } catch (e) {
      if (mounted) toast(context, 'Backup failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['zip']);
    if (f == null || !mounted) return;
    final ok = await confirmDialog(context, 'Restore backup?', 'Everything on this phone will be replaced with the backup.', confirm: 'Restore');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await f.readAsBytes();
      final n = await BackupService.restore(bytes, context.read<SettingsStore>());
      await _reloadAll();
      if (mounted) toast(context, 'Restored $n items');
    } catch (e) {
      if (mounted) toast(context, 'Restore failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wipe() async {
    final ok = await confirmDialog(context, 'Erase everything?',
        'All tasks, projects, notes, files, chats and paired PCs will be deleted from this phone. This can’t be undone.',
        confirm: 'Erase');
    if (!ok || !mounted) return;
    await LocalDb.instance.wipe();
    await Notifier.instance.cancelAll();
    await _reloadAll();
    if (mounted) toast(context, 'All data erased');
  }

  Future<void> _pickInt(String key, String title, int current, List<int> options, String Function(int) label) async {
    final r = await pickOption<int>(context, title, [for (final o in options) (o, label(o))], current);
    if (r != null && mounted) {
      await context.read<SettingsStore>().setInt(key, r.value);
      if (key == 'pollSeconds' && mounted) context.read<OpsStore>().startPolling();
    }
  }

  Widget _switch(bool v, ValueChanged<bool> on) => Transform.scale(scale: 0.85, child: Switch(value: v, onChanged: on));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsStore>();
    final exact = Notifier.instance.exactAllowed;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            AnimatedOpacity(opacity: _busy ? 1 : 0, duration: const Duration(milliseconds: 200), child: const LinearProgressIndicator(minHeight: 2)),
            const SectionHeader('You'),
            ListGroup(children: [
              ListRow(
                icon: Ic.user,
                title: 'Name',
                value: s.userName.isEmpty ? 'Not set' : s.userName,
                chevron: true,
                onTap: () async {
                  final v = await promptText(context, 'Your name', initial: s.userName);
                  if (v != null) await s.setUserName(v);
                },
              ),
              ListRow(
                icon: Ic.palette,
                title: 'Appearance',
                value: const {'light': 'Light', 'dark': 'Dark', 'system': 'System'}[s.themeMode],
                chevron: true,
                onTap: () async {
                  final r = await pickOption<String>(context, 'Appearance', const [('light', 'Light'), ('dark', 'Dark'), ('system', 'Match system')], s.themeMode);
                  if (r != null) await s.setThemeMode(r.value);
                },
              ),
            ]),
            const SectionHeader('Gemini'),
            ListGroup(children: [
              ListRow(
                icon: Ic.key,
                title: 'API key',
                subtitle: s.hasKey ? '••••••${s.apiKey.length > 4 ? s.apiKey.substring(s.apiKey.length - 4) : ''}' : 'Needed for planning, summaries and chat',
                chevron: true,
                onTap: _editKey,
              ),
              ListRow(
                icon: Ic.model,
                title: 'Model',
                value: s.model,
                onTap: () async {
                  final v = await promptText(context, 'Model id', initial: s.model, hint: kDefaultModel);
                  if (v != null) await s.setModel(v);
                },
              ),
              ListRow(
                icon: Ic.summary,
                title: 'Auto-summarize vault items',
                subtitle: 'Title, tag and transcribe new saves',
                trailing: _switch(s.autoAi, (v) => s.setBool('autoAi', v)),
              ),
              ListRow(
                icon: Ic.health,
                title: 'Test connection',
                trailing: _testing ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                onTap: s.hasKey && !_testing ? _test : null,
              ),
              ListRow(
                icon: Ic.open,
                title: 'Get a free API key',
                onTap: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
              ),
            ]),
            const SectionHeader('Work'),
            ListGroup(children: [
              ListRow(icon: Ic.focus, title: 'Focus length', value: '${s.focusMinutes} min', chevron: true,
                  onTap: () => _pickInt('focusMinutes', 'Focus length', s.focusMinutes, [15, 20, 25, 30, 45, 50, 60, 90], (v) => '$v minutes')),
              ListRow(icon: Ic.coffee, title: 'Break length', value: '${s.breakMinutes} min', chevron: true,
                  onTap: () => _pickInt('breakMinutes', 'Break length', s.breakMinutes, [3, 5, 10, 15, 20], (v) => '$v minutes')),
              ListRow(icon: Ic.sun, title: 'Day starts', value: '${s.workStartHour}:00', chevron: true,
                  onTap: () => _pickInt('workStartHour', 'Day starts', s.workStartHour, List.generate(12, (i) => i + 5), (v) => '$v:00')),
              ListRow(icon: Ic.moon, title: 'Day ends', value: '${s.workEndHour}:00', chevron: true,
                  onTap: () => _pickInt('workEndHour', 'Day ends', s.workEndHour, List.generate(12, (i) => i + 13), (v) => '$v:00')),
              ListRow(
                icon: Ic.bell,
                title: 'Notifications',
                subtitle: 'Reminders, focus timer and PC alerts',
                trailing: _switch(s.notifications, (v) async {
                  await s.setBool('notifications', v);
                  if (v) await Notifier.instance.requestPermissions();
                }),
              ),
              ListRow(
                icon: Ic.clock,
                title: 'On-time reminders',
                subtitle: exact ? 'Allowed' : 'Off — reminders may arrive a few minutes late',
                chevron: !exact,
                onTap: exact ? null : () => Notifier.instance.requestExact().then((_) => setState(() {})),
              ),
            ]),
            const SectionHeader('PC'),
            ListGroup(children: [
              ListRow(icon: Ic.speed, title: 'Refresh every', value: '${s.pollSeconds}s', chevron: true,
                  onTap: () => _pickInt('pollSeconds', 'Refresh every', s.pollSeconds, [1, 2, 3, 5, 10], (v) => '$v seconds')),
              ListRow(icon: Ic.cpu, title: 'CPU alert above', value: '${s.cpuAlert}%', chevron: true,
                  onTap: () => _pickInt('cpuAlert', 'Alert when CPU stays above', s.cpuAlert, [70, 80, 85, 90, 95], (v) => '$v%')),
              ListRow(icon: Ic.memory, title: 'Memory alert above', value: '${s.ramAlert}%', chevron: true,
                  onTap: () => _pickInt('ramAlert', 'Alert when memory stays above', s.ramAlert, [70, 80, 85, 90, 95], (v) => '$v%')),
            ]),
            const SectionHeader('Your data · stored only on this phone'),
            ListGroup(children: [
              ListRow(icon: Ic.download, title: 'Save a backup', subtitle: 'Everything, including files, as one .zip', onTap: () => _export(share: false)),
              ListRow(icon: Ic.share, title: 'Share a backup', onTap: () => _export(share: true)),
              ListRow(icon: Ic.restore, title: 'Restore from backup', onTap: _import),
              ListRow(icon: Ic.erase, title: 'Erase all data', destructive: true, onTap: _wipe),
            ]),
            const SizedBox(height: 28),
            Center(
              child: Column(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset('assets/brand/logo.png', width: 36, height: 36)),
                const SizedBox(height: 8),
                Text('Workstation', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                Text('Local-first · no account', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
