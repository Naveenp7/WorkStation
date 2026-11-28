import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/chat_store.dart';
import '../settings/settings_screen.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  int _lastCount = 0;

  static const _prompts = [
    (Icons.wb_sunny_rounded, 'Plan my day', 'Look at my tasks and schedule and plan the rest of my day with time blocks.'),
    (Icons.monitor_heart_rounded, 'How is my PC?', 'Check my desktop status. Anything unusual or worth fixing?'),
    (Icons.task_alt_rounded, 'What did I finish?', 'What did I complete this week? Write it as a short status update.'),
    (Icons.psychology_rounded, 'Search my brain', 'What have I saved recently? Group it by theme.'),
    (Icons.add_task_rounded, 'Add a task', 'Add a task: review pull requests tomorrow at 10am, high priority'),
    (Icons.insights_rounded, 'How am I doing?', 'Analyse my productivity, focus and mood for the last 14 days. How do I work best?'),
  ];

  @override
  void initState() {
    super.initState();
    context.read<ChatStore>().confirm = (title, detail) async {
      final r = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(10)),
            child: SelectableText(detail, style: const TextStyle(fontFamily: 'monospace', color: Colors.white, fontSize: 12.5)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
          ],
        ),
      );
      return r ?? false;
    };
  }

  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = (text ?? _c.text).trim();
    if (t.isEmpty) return;
    _c.clear();
    context.read<ChatStore>().send(t);
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  void _history() {
    final chat = context.read<ChatStore>();
    showAppSheet(
      context,
      SheetScaffold(
        title: 'Conversations',
        actions: [
          if (chat.conversations.isNotEmpty)
            TextButton(
              onPressed: () async {
                if (await confirmDialog(context, 'Delete all chats?', 'All conversation history will be removed.')) {
                  await chat.clearAll();
                  if (context.mounted) Navigator.pop(context);
                }
              },
              child: const Text('Clear all'),
            ),
        ],
        child: chat.conversations.isEmpty
            ? const Padding(padding: EdgeInsets.all(24), child: Text('No conversations yet', textAlign: TextAlign.center))
            : ListView(shrinkWrap: true, children: [
                for (final c in chat.conversations)
                  ListTile(
                    leading: const Icon(Icons.chat_bubble_outline_rounded),
                    title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${c.messages.length} messages · ${timeAgo(c.updatedAt)}'),
                    selected: c.id == chat.currentId,
                    trailing: IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => chat.deleteChat(c).then((_) {
                          if (context.mounted) Navigator.pop(context);
                        })),
                    onTap: () {
                      chat.open(c);
                      Navigator.pop(context);
                      _toBottom();
                    },
                  ),
              ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatStore>();
    final settings = context.watch<SettingsStore>();
    final conv = chat.current;
    final msgs = conv?.messages ?? <ChatMessage>[];
    if (msgs.length != _lastCount || chat.busy) {
      _lastCount = msgs.length;
      _toBottom();
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(gradient: AppColors.aiGradient, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 10),
          const Text('Assistant'),
        ]),
        actions: [
          IconButton(tooltip: 'History', icon: const Icon(Icons.history_rounded), onPressed: _history),
          IconButton(tooltip: 'New chat', icon: const Icon(Icons.add_comment_outlined), onPressed: chat.busy ? null : chat.newChat),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: !settings.hasKey
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const EmptyState(
                      icon: Icons.auto_awesome,
                      title: 'Your central AI assistant',
                      message: 'It can plan your day, create tasks and events, search your BrainVault, check your PC and run dev servers — just by chatting.',
                    ),
                    NoKeyBanner(
                      onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                    ),
                  ]),
                )
              : msgs.isEmpty
                  ? ListView(padding: const EdgeInsets.all(16), children: [
                      const SizedBox(height: 12),
                      Text('${greeting()}${settings.userName.isNotEmpty ? ', ${settings.userName.split(' ').first}' : ''} 👋',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                      const SizedBox(height: 6),
                      const Text('I know your tasks, projects, schedule, journal, knowledge base and your PC. What do you need?',
                          style: TextStyle(color: AppColors.muted, height: 1.4)),
                      const SizedBox(height: 20),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.9,
                        children: [
                          for (final p in _prompts)
                            AppCard(
                              padding: const EdgeInsets.all(12),
                              onTap: () => _send(p.$3),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Icon(p.$1, color: AppColors.primary, size: 22),
                                Text(p.$2, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                              ]),
                            ),
                        ],
                      ),
                    ])
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                      itemCount: msgs.length + (chat.busy ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (i == msgs.length) return _Typing(chat.status);
                        return _Bubble(msgs[i]);
                      },
                    ),
        ),
        if (settings.hasKey)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(color: AppColors.bg),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: _c,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Ask or tell me to do something…',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.border)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.primary)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: IconButton.filled(
                    onPressed: chat.busy ? null : _send,
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  const _Bubble(this.m);
  @override
  Widget build(BuildContext context) {
    final user = m.role == 'user';
    if (user) {
      return Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: m.text));
            toast(context, 'Copied');
          },
          child: Container(
            margin: const EdgeInsets.only(left: 48, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Text(m.text, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.4)),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 24, bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (m.actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in m.actions) Pill(a, color: AppColors.success, icon: Icons.check_circle_rounded),
            ]),
          ),
        GestureDetector(
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: m.text));
            toast(context, 'Copied');
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: m.error ? const Color(0xFFFEF2F2) : Colors.white,
              border: Border.all(color: m.error ? const Color(0xFFFECACA) : AppColors.border),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: m.error ? Text(m.text, style: const TextStyle(color: AppColors.danger)) : MarkdownView(m.text),
          ),
        ),
      ]),
    );
  }
}

class _Typing extends StatelessWidget {
  final String status;
  const _Typing(this.status);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text(status.isEmpty ? 'Thinking…' : status, style: const TextStyle(color: AppColors.muted)),
        ]),
      );
}
