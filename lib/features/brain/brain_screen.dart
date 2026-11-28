import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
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
  bool _searching = false;
  final _searchC = TextEditingController();
  String? _digest;
  bool _digestBusy = false;

  @override
  Widget build(BuildContext context) {
    final brain = context.watch<BrainStore>();
    final hasKey = context.read<GeminiService>().ready;
    final items = brain.search(_q, type: _type, tag: _tag, collection: _collection);
    final processing = brain.items.where((i) => i.aiStatus == 'processing').length;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchC,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search everything…',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
                onChanged: (v) => setState(() => _q = v),
              )
            : const Text('BrainVault'),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _q = '';
                _searchC.clear();
              }
            }),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list_rounded),
            onSelected: (v) => setState(() {
              if (v == '__clear') {
                _tag = null;
                _collection = null;
              } else if (v.startsWith('c:')) {
                _collection = v.substring(2);
              } else {
                _tag = v.substring(2);
              }
            }),
            itemBuilder: (_) => [
              if (_tag != null || _collection != null) const PopupMenuItem(value: '__clear', child: Text('Clear filters')),
              if (brain.collections.isNotEmpty) const PopupMenuItem(enabled: false, child: Text('COLLECTIONS', style: TextStyle(fontSize: 11))),
              for (final c in brain.collections) PopupMenuItem(value: 'c:$c', child: Text(c)),
              if (brain.allTags.isNotEmpty) const PopupMenuItem(enabled: false, child: Text('TAGS', style: TextStyle(fontSize: 11))),
              for (final t in brain.allTags.take(30)) PopupMenuItem(value: 't:$t', child: Text('#$t')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'brain-fab',
        onPressed: () => showCaptureSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Capture'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          if (hasKey && brain.items.isNotEmpty && !_searching) ...[
            AppCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AskBrainScreen())),
              padding: EdgeInsets.zero,
              child: Container(
                decoration: BoxDecoration(gradient: AppColors.aiGradient, borderRadius: BorderRadius.circular(17)),
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.forum_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Ask your second brain', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                      Text('Answers from your own notes, voice, files & links', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ]),
                  ),
                  const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                ]),
              ),
            ),
            const SizedBox(height: 10),
          ],
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(label: Text('All ${brain.items.length}'), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
              ),
              for (final t in brainTypes)
                if (brain.countOf(t.key) > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(t.icon, size: 16, color: t.color),
                      label: Text('${t.label} ${brain.countOf(t.key)}'),
                      selected: _type == t.key,
                      onSelected: (_) => setState(() => _type = _type == t.key ? null : t.key),
                    ),
                  ),
            ]),
          ),
          if (_tag != null || _collection != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, children: [
                if (_collection != null) InputChip(label: Text(_collection!), onDeleted: () => setState(() => _collection = null)),
                if (_tag != null) InputChip(label: Text('#$_tag'), onDeleted: () => setState(() => _tag = null)),
              ]),
            ),
          if (processing > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Text('AI is processing $processing item${processing > 1 ? 's' : ''}…', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ]),
            ),
          if (_digest != null) ...[
            const SizedBox(height: 12),
            AiResultCard(title: 'Weekly digest', text: _digest!, onClose: () => setState(() => _digest = null)),
          ],
          if (brain.items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.psychology_rounded,
                title: 'Your second brain is empty',
                message: 'Save notes, voice memos, screenshots, links, PDFs and code. AI summarizes, tags and makes everything searchable and askable.',
                actionLabel: 'Capture something',
                onAction: () => showCaptureSheet(context),
              ),
            )
          else if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found', message: 'Try another word or clear the filters.'),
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
              trailing: _digestBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : null,
            ),
            for (final i in items) BrainTile(item: i, query: _q),
          ],
        ],
      ),
    );
  }
}

class BrainTile extends StatelessWidget {
  final BrainItem item;
  final String query;
  const BrainTile({super.key, required this.item, this.query = ''});

  @override
  Widget build(BuildContext context) {
    final t = brainType(item.type);
    final brain = context.read<BrainStore>();
    final path = brain.filePathOf(item);
    final preview = item.aiSummary.isNotEmpty
        ? item.aiSummary.replaceAll(RegExp(r'[#*_`>\-]'), '').trim()
        : (item.content.isNotEmpty ? item.content : item.extracted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BrainItemScreen(itemId: item.id))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (item.type == 'image' && path != null && File(path).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(File(path), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168),
            )
          else
            IconBadge(t.icon, color: t.color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                ),
                if (item.pinned) const Icon(Icons.push_pin_rounded, size: 14, color: AppColors.warning),
                if (item.aiStatus == 'processing')
                  const Padding(padding: EdgeInsets.only(left: 6), child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))),
                if (item.aiStatus == 'done') const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.auto_awesome, size: 13, color: AppColors.violet)),
              ]),
              if (preview.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(preview.trim(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35)),
              ],
              const SizedBox(height: 5),
              Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(timeAgo(item.createdAt), style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                if (item.collection.isNotEmpty) Text(item.collection, style: const TextStyle(fontSize: 11.5, color: AppColors.info, fontWeight: FontWeight.w600)),
                for (final tag in item.tags.take(3)) Text('#$tag', style: const TextStyle(fontSize: 11.5, color: AppColors.violet)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
