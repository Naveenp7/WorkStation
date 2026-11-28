import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/notifications.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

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
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(gradient: AppColors.aiGradient, borderRadius: BorderRadius.circular(20)),
                child: const Icon(Icons.auto_awesome, color: Colors.white, size: 32),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Your Personal\nAI Workstation',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1, letterSpacing: -1)),
            const SizedBox(height: 12),
            const Text('Plan your work, monitor your PC and build a second brain — all stored privately on this phone.',
                style: TextStyle(color: AppColors.muted, fontSize: 15.5, height: 1.45)),
            const SizedBox(height: 28),
            const _Feature(Icons.check_circle_rounded, AppColors.work, 'Work Assistant',
                'Tasks, projects, schedule, focus timer, journal & AI daily plans'),
            const _Feature(Icons.monitor_heart_rounded, AppColors.ops, 'PocketOps',
                'Live CPU, RAM, GPU, processes & dev servers on your Windows PC'),
            const _Feature(Icons.psychology_rounded, AppColors.brain, 'BrainVault',
                'Notes, voice, screenshots, links, PDFs & code — searchable and askable'),
            const SizedBox(height: 28),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _key,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Gemini API key (optional)',
                prefixIcon: const Icon(Icons.key_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
              onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Get a free key from Google AI Studio'),
            ),
            const Text('Your key is stored in encrypted device storage and only sent to Google\'s Gemini API.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _saving ? null : _finish,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Get started'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  const _Feature(this.icon, this.color, this.title, this.sub);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          children: [
            IconBadge(icon, color: color, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      );
}
