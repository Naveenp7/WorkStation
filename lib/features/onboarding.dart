import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/icons.dart';
import '../core/mascot.dart';
import '../core/notifications.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../core/voice.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  final _key = TextEditingController();
  bool _obscure = true;
  bool _saving = false;

  Future<void> _finish() async {
    setState(() => _saving = true);
    final s = context.read<SettingsStore>();
    await s.setUserName(_name.text);
    if (_key.text.trim().isNotEmpty) await s.setApiKey(_key.text);
    await Notifier.instance.requestPermissions();
    await s.setBool('onboarded', true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset('assets/brand/logo.png', width: 56, height: 56),
              ),
              const Spacer(),
              const Mascot(mood: Mood.wave, size: 96),
            ]),
            const SizedBox(height: 28),
            Text('Workstation', style: t.displaySmall),
            const SizedBox(height: 10),
            Text('Your tasks, your PC and everything you save — in one calm place, kept on this phone.',
                style: t.bodyLarge?.copyWith(color: AppColors.muted, fontSize: 16.5, height: 1.45)),
            const SizedBox(height: 30),
            const _Feature(Ic.work, 'Plan your work', 'Tasks, projects, schedule, focus timer and a daily journal.'),
            const _Feature(Ic.pc, 'Watch your PC', 'Live CPU, memory, GPU, processes and dev servers over Wi-Fi.'),
            const _Feature(Ic.vault, 'Remember everything', 'Notes, voice memos, screenshots, links and files — searchable.'),
            const SizedBox(height: 26),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(suffixIcon: MicButton(controller: _name), labelText: 'Your name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _key,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Gemini API key · optional',
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Ic.eye : Ic.eyeOff, size: 20),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Text('Used for planning, summaries and chat. Stored encrypted on this device.',
                    style: t.bodySmall?.copyWith(height: 1.4)),
              ),
              TextButton(
                onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
                child: const Text('Get a key'),
              ),
            ]),
            const SizedBox(height: 26),
            FilledButton(
              onPressed: _saving ? null : _finish,
              child: _saving
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onInk))
                  : const Text('Get started'),
            ),
            const SizedBox(height: 10),
            Center(child: Text('You can change all of this later in Settings.', style: t.bodySmall)),
          ],
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  const _Feature(this.icon, this.title, this.sub);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: AppColors.text),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );
}
