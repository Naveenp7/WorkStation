import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/mascot.dart';
import '../../core/models.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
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
    (Ic.plan, 'Plan the rest of my day', 'Look at my tasks and schedule and plan the rest of my day with time blocks.'),
    (Ic.pc, 'How is my PC doing?', 'Check my desktop status. Anything unusual or worth fixing?'),
    (Ic.task, 'What did I get done this week?', 'What did I complete this week? Write it as a short status update.'),
    (Ic.vault, 'What have I saved lately?', 'What have I saved recently in my vault? Group it by theme.'),
    (Ic.add, 'Add a task for tomorrow', 'Add a task: review pull requests tomorrow at 10am, high priority'),
    (Ic.insights, 'When do I work best?', 'Look at my productivity, focus and mood for the last 14 days. When and how do I work best?'),
  ];

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
    context.read<ChatStore>().confirm = (title, detail) async {
      final r = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.codeBg, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(detail, style: mono(size: 12.5, color: Colors.white)),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel', style: TextStyle(color: AppColors.muted))),
            FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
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
    HapticFeedback.lightImpact();
    _c.clear();
    context.read<ChatStore>().send(t);
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
        }
      });

  void _history() {
    final chat = context.read<ChatStore>();
    showAppSheet(
      context,
      SheetScaffold(
        title: 'Chats',
        actions: [
          if (chat.conversations.isNotEmpty)
            TextButton(
              onPressed: () async {
                if (await confirmDialog(context, 'Delete all chats?', 'Your whole chat history will be removed.')) {
                  await chat.clearAll();
                  if (context.mounted) Navigator.pop(context);
                }
              },
              child: Text('Clear all', style: TextStyle(color: AppColors.danger)),
            ),
        ],
        child: chat.conversations.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Text('No chats yet', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)))
            : ListView(shrinkWrap: true, children: [
                for (final c in chat.conversations)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      chat.open(c);
                      Navigator.pop(context);
                      _toBottom();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15, fontWeight: c.id == chat.currentId ? FontWeight.w600 : FontWeight.w500, color: AppColors.text)),
                            const SizedBox(height: 2),
                            Text('${c.messages.length} messages · ${timeAgo(c.updatedAt)}', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                          ]),
                        ),
                        IconButton(
                          icon: Icon(Ic.trash, size: 18, color: AppColors.faint),
                          onPressed: () => chat.deleteChat(c).then((_) {
                            if (context.mounted) Navigator.pop(context);
                          }),
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatStore>();
    final settings = context.watch<SettingsStore>();
    final msgs = chat.current?.messages ?? <ChatMessage>[];
    if (msgs.length != _lastCount || chat.busy) {
      _lastCount = msgs.length;
      _toBottom();
    }
    final name = settings.userName.isNotEmpty ? settings.userName.split(' ').first : '';

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          PageHeader('Assistant', actions: [
            HeaderButton(Ic.history, tooltip: 'Chats', onTap: _history),
            HeaderButton(Ic.newChat, tooltip: 'New chat', onTap: chat.busy ? null : chat.newChat),
          ]),
          Expanded(
            child: !settings.hasKey
                ? ListView(padding: const EdgeInsets.all(16), children: [
                    const EmptyState(
                      icon: Ic.assistant,
                      title: 'One assistant for everything',
                      message: 'Plan your day, add tasks and events, search your vault, check your PC and run dev servers — just by asking.',
                    ),
                    NoKeyBanner(onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
                  ])
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: msgs.isEmpty
                        ? ListView(key: const ValueKey('empty'), padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
                            FadeIn(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                                child: Text('Hi${name.isNotEmpty ? ' $name' : ''}. What can I help with?',
                                    style: Theme.of(context).textTheme.headlineSmall),
                              ),
                            ),
                            FadeIn(
                              index: 1,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(4, 8, 4, 18),
                                child: Text('I can see your tasks, projects, schedule, journal, vault and PC — and act on them.',
                                    style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14.5)),
                              ),
                            ),
                            FadeIn(
                              index: 2,
                              child: ListGroup(children: [
                                for (final p in _prompts) ListRow(icon: p.$1, title: p.$2, chevron: true, onTap: () => _send(p.$3)),
                              ]),
                            ),
                          ])
                        : ListView.builder(
                            key: ValueKey(chat.currentId),
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: msgs.length + (chat.busy ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i == msgs.length) return _Typing(chat.status);
                              return FadeIn(key: ValueKey(msgs[i].at.microsecondsSinceEpoch), offset: 10, child: _Message(msgs[i]));
                            },
                          ),
                  ),
          ),
          if (settings.hasKey)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: AppColors.border),
                  ),
                  padding: const EdgeInsets.only(left: 16, right: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: TextField(
                        controller: _c,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Ask anything, or tell me what to do',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ),
                    Padding(padding: const EdgeInsets.only(bottom: 4), child: MicButton(controller: _c)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: AnimatedScale(
                        scale: _c.text.trim().isEmpty ? 0.85 : 1,
                        duration: const Duration(milliseconds: 180),
                        child: IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _c.text.trim().isEmpty || chat.busy ? AppColors.surface2 : AppColors.ink,
                            foregroundColor: _c.text.trim().isEmpty || chat.busy ? AppColors.faint : AppColors.onInk,
                          ),
                          onPressed: chat.busy ? null : _send,
                          icon: const Icon(Ic.send, size: 18),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final ChatMessage m;
  const _Message(this.m);
  @override
  Widget build(BuildContext context) {
    void copy() {
      Clipboard.setData(ClipboardData(text: m.text));
      HapticFeedback.selectionClick();
      toast(context, 'Copied');
    }

    if (m.role == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onLongPress: copy,
          child: Container(
            margin: const EdgeInsets.only(left: 56, bottom: 16, top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(22)),
            child: Text(m.text, style: TextStyle(color: AppColors.onInk, fontSize: 15, height: 1.4)),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20, right: 8, left: 2),
      child: GestureDetector(
        onLongPress: copy,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (m.actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in m.actions)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: AppColors.border)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Ic.check, size: 12, color: AppColors.success),
                      const SizedBox(width: 6),
                      Flexible(child: Text(a, style: TextStyle(fontSize: 12.5, color: AppColors.text, fontWeight: FontWeight.w500))),
                    ]),
                  ),
              ]),
            ),
          if (m.error)
            AppCard(
              borderColor: AppColors.danger.withValues(alpha: 0.35),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Ic.warning, size: 18, color: AppColors.danger),
                const SizedBox(width: 10),
                Expanded(child: Text(m.text, style: TextStyle(color: AppColors.text, height: 1.45))),
              ]),
            )
          else
            MarkdownView(m.text, fontSize: 15),
        ]),
      ),
    );
  }
}

class _Typing extends StatefulWidget {
  final String status;
  const _Typing(this.status);
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18, left: 0),
        child: Row(children: [
          const Mascot(mood: Mood.thinking, size: 44),
          const SizedBox(width: 6),
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Row(children: [
              for (var i = 0; i < 3; i++)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  width: 7,
                  height: 7,
                  transform: Matrix4.translationValues(0, -3 * max(0, sin((_c.value * 2 * pi) - i * 0.9)), 0),
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.3 + 0.7 * max(0, sin((_c.value * 2 * pi) - i * 0.9))),
                    shape: BoxShape.circle,
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(widget.status.isEmpty ? 'Thinking' : widget.status.replaceAll('…', ''),
                key: ValueKey(widget.status), style: TextStyle(color: AppColors.muted, fontSize: 14)),
          ),
        ]),
      );
}
