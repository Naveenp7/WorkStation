import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/db.dart';
import 'core/gemini.dart';
import 'core/notifications.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'features/shell.dart';
import 'features/onboarding.dart';
import 'stores/brain_store.dart';
import 'stores/chat_store.dart';
import 'stores/ops_store.dart';
import 'stores/work_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));

  await LocalDb.instance.open();
  await Notifier.instance.init();
  final settings = SettingsStore();
  await settings.load();
  final ai = GeminiService(settings);
  final work = WorkStore(ai, settings);
  final brain = BrainStore(ai, settings);
  final ops = OpsStore(ai, settings);
  await Future.wait([work.load(), brain.load(), ops.load()]);
  final chat = ChatStore(ai, settings, work, brain, ops);
  await chat.load();

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      Provider.value(value: ai),
      ChangeNotifierProvider.value(value: work),
      ChangeNotifierProvider.value(value: brain),
      ChangeNotifierProvider.value(value: ops),
      ChangeNotifierProvider.value(value: chat),
    ],
    child: const WorkstationApp(),
  ));
}

class WorkstationApp extends StatelessWidget {
  const WorkstationApp({super.key});

  @override
  Widget build(BuildContext context) {
    final onboarded = context.select<SettingsStore, bool>((s) => s.onboarded);
    return MaterialApp(
      title: 'Workstation',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: onboarded ? const AppShell() : const OnboardingScreen(),
    );
  }
}
