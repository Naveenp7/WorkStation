import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backup.dart';
import '../../core/db.dart';
import '../../core/gemini.dart';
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

class _SettingsScreenState extends State<SettingsScreen> {
  bool _testing = false;
  bool _busy = false;

  Future<void> _editKey() async {
    final s = context.read<SettingsStore>();
    final v = await promptText(context, 'Gemini API key', initial: s.apiKey, hint: 'AIza…');
    if (v == null) return;
    await s.setApiKey(v);
    if (mounted) toast(context, v.trim().isEmpty ? 'API key removed' : 'API key saved');
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      final r = await context.read<GeminiService>().testConnection();
      if (mounted) toast(context, 'Gemini responded: ${truncate(r, 40)}');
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
        if (uri != null && mounted) toast(context, 'Backup saved (${fmtBytes(bytes.length)})');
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
    final ok = await confirmDialog(context, 'Restore backup?',
        'This replaces ALL current data on this phone with the backup contents.', confirm: 'Restore');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await f.readAsBytes();
      final n = await BackupService.restore(bytes, context.read<SettingsStore>());
      await _reloadAll();
      if (mounted) toast(context, 'Restored $n records');
    } catch (e) {
      if (mounted) toast(context, 'Restore failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wipe() async {
    final ok = await confirmDialog(context, 'Erase everything?',
        'All tasks, projects, notes, files, chats and paired desktops will be permanently deleted from this phone. This cannot be undone.',
        confirm: 'Erase');
    if (!ok || !mounted) return;
    await LocalDb.instance.wipe();
    await Notifier.instance.cancelAll();
    await _reloadAll();
    if (mounted) toast(context, 'All data erased');
  }

  Future<void> _pickInt(String key, String title, int current, List<int> options, String Function(int) label) async {
    final v = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            for (final o in options)
              ListTile(
                title: Text(label(o)),
                trailing: o == current ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
                onTap: () => Navigator.pop(c, o),
              ),
          ],
        ),
      ),
    );
    if (v != null && mounted) {
      await context.read<SettingsStore>().setInt(key, v);
      if (key == 'pollSeconds' && mounted) context.read<OpsStore>().startPolling();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (_busy) const LinearProgressIndicator(),
            const SectionHeader('Profile'),
            _Group(children: [
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Name'),
                subtitle: Text(s.userName.isEmpty ? 'Not set' : s.userName),
                onTap: () async {
                  final v = await promptText(context, 'Your name', initial: s.userName);
                  if (v != null) await s.setUserName(v);
                },
              ),
            ]),
            const SectionHeader('AI · Gemini'),
            _Group(children: [
              ListTile(
                leading: const Icon(Icons.key_rounded),
                title: const Text('API key'),
                subtitle: Text(s.hasKey ? '••••••••${s.apiKey.length > 4 ? s.apiKey.substring(s.apiKey.length - 4) : ''}' : 'Not set — AI features disabled'),
                trailing: const Icon(Icons.edit_outlined, size: 20),
                onTap: _editKey,
              ),
              ListTile(
                leading: const Icon(Icons.memory_rounded),
                title: const Text('Model'),
                subtitle: Text(s.model),
                trailing: const Icon(Icons.edit_outlined, size: 20),
                onTap: () async {
                  final v = await promptText(context, 'Gemini model id', initial: s.model, hint: kDefaultModel);
                  if (v != null) await s.setModel(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.bolt_rounded),
                title: const Text('Auto-process BrainVault items'),
                subtitle: const Text('Summarize, tag and transcribe new items'),
                value: s.autoAi,
                onChanged: (v) => s.setBool('autoAi', v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: s.hasKey && !_testing ? _test : null,
                        icon: _testing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.wifi_tethering_rounded, size: 18),
                        label: const Text('Test connection'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Get key'),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
            const SectionHeader('Work'),
            _Group(children: [
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Focus session length'),
                trailing: Text('${s.focusMinutes} min'),
                onTap: () => _pickInt('focusMinutes', 'Focus length', s.focusMinutes, [15, 20, 25, 30, 45, 50, 60, 90], (v) => '$v minutes'),
              ),
              ListTile(
                leading: const Icon(Icons.coffee_outlined),
                title: const Text('Break length'),
                trailing: Text('${s.breakMinutes} min'),
                onTap: () => _pickInt('breakMinutes', 'Break length', s.breakMinutes, [3, 5, 10, 15, 20], (v) => '$v minutes'),
              ),
              ListTile(
                leading: const Icon(Icons.wb_sunny_outlined),
                title: const Text('Work day starts'),
                trailing: Text('${s.workStartHour}:00'),
                onTap: () => _pickInt('workStartHour', 'Work day starts', s.workStartHour, List.generate(12, (i) => i + 5), (v) => '$v:00'),
              ),
              ListTile(
                leading: const Icon(Icons.nightlight_outlined),
                title: const Text('Work day ends'),
                trailing: Text('${s.workEndHour}:00'),
                onTap: () => _pickInt('workEndHour', 'Work day ends', s.workEndHour, List.generate(12, (i) => i + 13), (v) => '$v:00'),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('Notifications'),
                subtitle: const Text('Reminders, focus timer and desktop alerts'),
                value: s.notifications,
                onChanged: (v) async {
                  await s.setBool('notifications', v);
                  if (v) await Notifier.instance.requestPermissions();
                },
              ),
            ]),
            const SectionHeader('PocketOps'),
            _Group(children: [
              ListTile(
                leading: const Icon(Icons.speed_rounded),
                title: const Text('Refresh interval'),
                trailing: Text('${s.pollSeconds}s'),
                onTap: () => _pickInt('pollSeconds', 'Refresh every', s.pollSeconds, [1, 2, 3, 5, 10], (v) => '$v seconds'),
              ),
              ListTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: const Text('CPU alert threshold'),
                trailing: Text('${s.cpuAlert}%'),
                onTap: () => _pickInt('cpuAlert', 'Alert when CPU stays above', s.cpuAlert, [70, 80, 85, 90, 95], (v) => '$v%'),
              ),
              ListTile(
                leading: const Icon(Icons.memory_outlined),
                title: const Text('RAM alert threshold'),
                trailing: Text('${s.ramAlert}%'),
                onTap: () => _pickInt('ramAlert', 'Alert when RAM stays above', s.ramAlert, [70, 80, 85, 90, 95], (v) => '$v%'),
              ),
            ]),
            const SectionHeader('Data · stored only on this phone'),
            _Group(children: [
              ListTile(
                leading: const Icon(Icons.save_alt_rounded),
                title: const Text('Save backup to device'),
                subtitle: const Text('All data + files as a .zip'),
                onTap: () => _export(share: false),
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share backup'),
                onTap: () => _export(share: true),
              ),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Restore from backup'),
                onTap: _import,
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: AppColors.danger),
                title: const Text('Erase all data', style: TextStyle(color: AppColors.danger)),
                onTap: _wipe,
              ),
            ]),
            const SizedBox(height: 18),
            Center(
              child: Text('Workstation · local-first · ${Platform.operatingSystem}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: children),
      );
}
