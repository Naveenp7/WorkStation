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
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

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

class WorkstationApp extends StatefulWidget {
  const WorkstationApp({super.key});
  @override
  State<WorkstationApp> createState() => _WorkstationAppState();
}

class _WorkstationAppState extends State<WorkstationApp> with WidgetsBindingObserver {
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
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsStore>();
    final dark = settings.themeMode == 'dark' ||
        (settings.themeMode == 'system' &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);
    final theme = buildTheme(dark);
    SystemChrome.setSystemUIOverlayStyle(theme.appBarTheme.systemOverlayStyle!);
    return MaterialApp(
      key: ValueKey(dark),
      title: 'Workstation',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: settings.onboarded ? const AppShell() : const OnboardingScreen(),
    );
  }
}
