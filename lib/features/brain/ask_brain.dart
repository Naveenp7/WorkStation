import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/brain_store.dart';
import 'brain_common.dart';
import 'item_detail.dart';

class _QA {
  final String q;
  String? a;
  List<BrainItem> sources = [];
  bool error = false;
  _QA(this.q);
}

class AskBrainScreen extends StatefulWidget {
  const AskBrainScreen({super.key});
  @override
  State<AskBrainScreen> createState() => _AskBrainScreenState();
}

class _AskBrainScreenState extends State<AskBrainScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  final List<_QA> _items = [];
  bool _busy = false;

  Future<void> _ask([String? text]) async {
    final q = (text ?? _c.text).trim();
    if (q.isEmpty || _busy) return;
    final qa = _QA(q);
    setState(() {
      _items.add(qa);
      _busy = true;
    });
    _c.clear();
    _bottom();
    final history = <Map<String, dynamic>>[];
    for (final p in _items.where((x) => x != qa && x.a != null && !x.error).take(6)) {
      history.add(GeminiService.userText(p.q));
      history.add({
        'role': 'model',
        'parts': [
          {'text': p.a}
        ]
      });
    }
    try {
      final r = await context.read<BrainStore>().ask(q, history: history);
      qa
        ..a = r.answer
        ..sources = r.sources;
    } on GeminiException catch (e) {
      qa
        ..a = e.message
        ..error = true;
    } catch (e) {
      qa
        ..a = e.toString()
        ..error = true;
    } finally {
      if (mounted) setState(() => _busy = false);
      _bottom();
    }
  }

  void _bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) {
    final brain = context.watch<BrainStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Ask your vault')),
      body: Column(children: [
        Expanded(
          child: _items.isEmpty
              ? ListView(padding: const EdgeInsets.all(20), children: [
                  const SizedBox(height: 20),
                  Center(child: IconBadge(Ic.vault, size: 56)),
                  const SizedBox(height: 14),
                  Text('Ask anything about your ${brain.items.length} saved items',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('Answers come only from your notes, transcripts, screenshots, links, PDFs and code — with sources.',
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 20),
                  for (final s in const [
                    'What did I save about authentication?',
                    'Summarize my research notes from this week',
                    'Which code snippets do I have for API calls?',
                    'What were the action items in my voice notes?',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        onTap: () => _ask(s),
                        child: Row(children: [
                          Icon(Ic.ask, size: 18, color: AppColors.muted),
                          const SizedBox(width: 10),
                          Expanded(child: Text(s)),
                        ]),
                      ),
                    ),
                ])
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final qa = _items[i];
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10, left: 50),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(20)),
                          child: Text(qa.q, style: TextStyle(color: AppColors.onInk, fontSize: 15)),
                        ),
                      ),
                      if (qa.a == null)
                        Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: Row(children: [
                            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 10),
                            Text('Searching your vault…', style: TextStyle(color: AppColors.muted)),
                          ]),
                        )
                      else ...[
                        AppCard(
                          borderColor: qa.error ? AppColors.danger.withValues(alpha: 0.4) : null,
                          child: MarkdownView(qa.a!),
                        ),
                        if (qa.sources.isNotEmpty && !qa.error) ...[
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            for (var k = 0; k < qa.sources.length; k++)
                              ActionChip(
                                avatar: Icon(brainType(qa.sources[k].type).icon, size: 15, color: brainType(qa.sources[k].type).color),
                                label: Text('[${k + 1}] ${qa.sources[k].displayTitle}', overflow: TextOverflow.ellipsis),
                                onPressed: () => Navigator.push(
                                    context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: qa.sources[k].id))),
                              ),
                          ]),
                        ],
                        const SizedBox(height: 18),
                      ],
                    ]);
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _ask(),
                  decoration: InputDecoration(suffixIcon: MicButton(controller: _c), hintText: 'Ask about anything you’ve saved'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _busy ? null : _ask, icon: const Icon(Ic.send, size: 18)),
            ]),
          ),
        ),
      ]),
    );
  }
}
