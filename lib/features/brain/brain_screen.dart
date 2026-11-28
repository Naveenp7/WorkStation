import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/mascot.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/brain_store.dart';
import 'ask_brain.dart';
import 'brain_common.dart';
import 'capture.dart';
import 'item_detail.dart';

class BrainScreen extends StatefulWidget {
  const BrainScreen({super.key});
  @override
  State<BrainScreen> createState() => _BrainScreenState();
}

class _BrainScreenState extends State<BrainScreen> {
  String? _type;
  String? _tag;
  String? _collection;
  String _q = '';
  final _searchC = TextEditingController();
  String? _digest;
  bool _digestBusy = false;

  @override
  void initState() {
    super.initState();
    _searchC.addListener(() {
      if (_searchC.text != _q) setState(() => _q = _searchC.text);
    });
  }

  @override
  void dispose() {
    _searchC.dispose();
    super.dispose();
  }

  Future<void> _filters(BrainStore brain) async {
    final options = <(String?, String)>[
      (null, 'Everything'),
      for (final c in brain.collections) ('c:$c', c),
      for (final t in brain.allTags.take(30)) ('t:$t', '#$t'),
    ];
    final cur = _collection != null ? 'c:$_collection' : (_tag != null ? 't:$_tag' : null);
    final r = await pickOption<String?>(context, 'Show', options, cur);
    if (r == null) return;
    setState(() {
      _tag = null;
      _collection = null;
      final v = r.value;
      if (v == null) return;
      if (v.startsWith('c:')) {
        _collection = v.substring(2);
      } else {
        _tag = v.substring(2);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final brain = context.watch<BrainStore>();
    final hasKey = context.read<GeminiService>().ready;
    final items = brain.search(_q, type: _type, tag: _tag, collection: _collection);
    final processing = brain.items.where((i) => i.aiStatus == 'processing').length;
    final filtered = _tag != null || _collection != null;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'brain-fab',
        onPressed: () => showCaptureSheet(context),
        icon: const Icon(Ic.add, size: 20),
        label: const Text('Save'),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            PageHeader('Vault', actions: [
              if (brain.items.isNotEmpty) HeaderButton(Ic.filter, tooltip: 'Filter', onTap: () => _filters(brain)),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (brain.items.isNotEmpty) ...[
                  TextField(
                    controller: _searchC,
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      hintText: 'Search notes, transcripts, files…',
                      prefixIcon: Icon(Ic.search, size: 20, color: AppColors.muted),
                      suffixIcon: _q.isEmpty
                          ? MicButton(controller: _searchC)
                          : IconButton(
                              icon: Icon(Ic.close, size: 18, color: AppColors.muted),
                              onPressed: () => setState(() {
                                _q = '';
                                _searchC.clear();
                              })),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (hasKey && brain.items.isNotEmpty && _q.isEmpty)
                  FadeIn(
                    child: AppCard(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AskBrainScreen())),
                      color: AppColors.ink,
                      borderColor: AppColors.ink,
                      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Ask your vault', style: TextStyle(color: AppColors.onInk, fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.3)),
                            const SizedBox(height: 3),
                            Text('Get answers from everything you’ve saved, with sources.',
                                style: TextStyle(color: AppColors.onInk.withValues(alpha: 0.65), fontSize: 13, height: 1.35)),
                          ]),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: AppColors.onInk.withValues(alpha: 0.12), shape: BoxShape.circle),
                          child: Icon(Ic.ask, color: AppColors.onInk, size: 20),
                        ),
                      ]),
                    ),
                  ),
                if (brain.items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ChipRow(children: [
                    SelectChip(label: 'All', count: brain.items.length, selected: _type == null, onTap: () => setState(() => _type = null)),
                    for (final t in brainTypes)
                      if (brain.countOf(t.key) > 0)
                        SelectChip(
                          label: t.label,
                          count: brain.countOf(t.key),
                          selected: _type == t.key,
                          onTap: () => setState(() => _type = _type == t.key ? null : t.key),
                        ),
                  ]),
                ],
                if (filtered)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      Pill(_collection ?? '#$_tag'),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() {
                          _tag = null;
                          _collection = null;
                        }),
                        child: Text('Clear', style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                    ]),
                  ),
                if (processing > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(children: [
                      const Mascot(mood: Mood.thinking, size: 36),
                      const SizedBox(width: 4),
                      Text('Reading and tagging $processing item${processing > 1 ? 's' : ''}…', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    ]),
                  ),
                Swap(
                  child: _digest == null
                      ? const SizedBox(key: ValueKey('n'), width: double.infinity)
                      : Padding(
                          key: ValueKey(_digest),
                          padding: const EdgeInsets.only(top: 12),
                          child: AiResultCard(title: 'This week in your vault', text: _digest!, onClose: () => setState(() => _digest = null)),
                        ),
                ),
                if (brain.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: EmptyState(
                      icon: Ic.vault,
                      title: 'Save anything worth remembering',
                      message: 'Notes, voice memos, screenshots, links, PDFs and code. Everything is summarized, tagged and searchable.',
                      actionLabel: 'Save something',
                      onAction: () => showCaptureSheet(context),
                    ),
                  )
                else if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 30),
                    child: EmptyState(icon: Ic.search, title: 'No matches', message: 'Try another word or clear the filters.'),
                  )
                else ...[
                  SectionHeader(
                    _q.isNotEmpty ? '${items.length} results' : 'Recent',
                    action: hasKey && _q.isEmpty && !_digestBusy ? 'Weekly digest' : null,
                    onAction: () async {
                      setState(() => _digestBusy = true);
                      try {
                        final d = await brain.aiDigest();
                        setState(() => _digest = d);
                      } on GeminiException catch (e) {
                        if (context.mounted) toast(context, e.message, error: true);
                      } finally {
                        if (mounted) setState(() => _digestBusy = false);
                      }
                    },
                    trailing: _digestBusy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8)) : null,
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: KeyedSubtree(key: ValueKey('$_type$_tag$_collection${_q.isEmpty}'), child: BrainList(items)),
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grouped card list of vault items.
class BrainList extends StatelessWidget {
  final List<BrainItem> items;
  const BrainList(this.items, {super.key});
  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < items.length; i++) ...[
          FadeIn(index: i, offset: 8, child: BrainTile(item: items[i])),
          if (i < items.length - 1) Divider(indent: 70, color: AppColors.border),
        ],
      ]),
    );
  }
}

class BrainTile extends StatelessWidget {
  final BrainItem item;
  const BrainTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final t = brainType(item.type);
    final path = context.read<BrainStore>().filePathOf(item);
    final preview = item.aiSummary.isNotEmpty
        ? item.aiSummary.replaceAll(RegExp(r'[#*_`>]'), '').replaceAll(RegExp(r'^\s*-\s*', multiLine: true), '').trim()
        : (item.content.isNotEmpty ? item.content : item.extracted);
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: item.id))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (item.type == 'image' && path != null && File(path).existsSync())
            Hero(
              tag: 'img-${item.id}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(path), width: 44, height: 44, fit: BoxFit.cover, cacheWidth: 132),
              ),
            )
          else
            IconBadge(t.icon, color: t.color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(item.displayTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text, letterSpacing: -0.2)),
                ),
                if (item.pinned) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Ic.pinFill, size: 13, color: AppColors.accent)),
                if (item.aiStatus == 'processing') const Padding(padding: EdgeInsets.only(left: 6), child: PulseDot(AppColors.accent, size: 5)),
              ]),
              if (preview.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(preview.trim().replaceAll('\n', ' '), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.4)),
              ],
              const SizedBox(height: 4),
              Text(
                [timeAgo(item.createdAt), if (item.collection.isNotEmpty) item.collection, ...item.tags.take(2).map((e) => '#$e')].join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.faint),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
