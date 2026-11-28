import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';

const moodEmoji = ['😞', '😕', '😐', '🙂', '😄'];
const energyEmoji = ['🪫', '🔋', '⚡', '⚡⚡', '🚀'];

class JournalTab extends StatelessWidget {
  const JournalTab({super.key});
  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final todayEntry = work.entryFor(DateTime.now());
    final doneToday = work.completedOn(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        AppCard(
          color: AppColors.primarySoft,
          borderColor: const Color(0xFFD9DCFF),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: today))),
          child: Row(children: [
            const IconBadge(Icons.edit_note_rounded, color: AppColors.primary, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(todayEntry == null ? 'Write today\'s log' : 'Continue today\'s log',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text('${doneToday.length} tasks done · ${fmtMinutes(work.focusMinutesOn(DateTime.now()))} focus',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ]),
            ),
            if (todayEntry != null) Text(moodEmoji[todayEntry.mood - 1], style: const TextStyle(fontSize: 22)),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ]),
        ),
        if (work.journal.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 30),
            child: EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Your work journal',
              message: 'Log what you did, blockers, what you learned, mood and energy. AI turns it into stand-ups and weekly reviews.',
            ),
          )
        else ...[
          const SectionHeader('Entries'),
          for (final j in work.journal)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: j.date))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(fmtDate(j.date), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Text('${moodEmoji[j.mood - 1]}  ${energyEmoji[j.energy - 1]}'),
                  ]),
                  if (j.content.isNotEmpty || j.wins.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(j.content.isNotEmpty ? j.content : j.wins,
                        maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, height: 1.4)),
                  ],
                  if (j.blockers.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Pill('Blocker: ${truncate(j.blockers.split('\n').first, 40)}', color: AppColors.danger, icon: Icons.block_rounded),
                  ],
                ]),
              ),
            ),
        ],
      ],
    );
  }
}

class JournalEditorScreen extends StatefulWidget {
  final DateTime date;
  const JournalEditorScreen({super.key, required this.date});
  @override
  State<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends State<JournalEditorScreen> {
  late JournalEntry _entry;
  late final TextEditingController _content, _wins, _blockers, _learned;
  bool _isNew = false;
  bool _busy = false;
  String? _ai;

  @override
  void initState() {
    super.initState();
    final work = context.read<WorkStore>();
    final e = work.entryFor(widget.date);
    _isNew = e == null;
    _entry = e ?? JournalEntry(date: dateOnly(widget.date));
    _content = TextEditingController(text: _entry.content);
    _wins = TextEditingController(text: _entry.wins);
    _blockers = TextEditingController(text: _entry.blockers);
    _learned = TextEditingController(text: _entry.learned);
    _ai = _entry.aiSummary.isEmpty ? null : _entry.aiSummary;
  }

  bool get _empty =>
      _content.text.trim().isEmpty && _wins.text.trim().isEmpty && _blockers.text.trim().isEmpty && _learned.text.trim().isEmpty;

  Future<void> _save({bool pop = true}) async {
    _entry
      ..content = _content.text.trim()
      ..wins = _wins.text.trim()
      ..blockers = _blockers.text.trim()
      ..learned = _learned.text.trim()
      ..aiSummary = _ai ?? '';
    if (_isNew && _empty && _ai == null) {
      if (pop && mounted) Navigator.pop(context);
      return;
    }
    await context.read<WorkStore>().saveJournal(_entry);
    _isNew = false;
    if (pop && mounted) Navigator.pop(context);
  }

  Future<void> _run(Future<String> Function() f) async {
    setState(() => _busy = true);
    try {
      await _save(pop: false);
      final r = await f();
      setState(() => _ai = r);
      await _save(pop: false);
    } on GeminiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    final done = work.completedOn(widget.date);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _save();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(fmtDay(widget.date)),
          actions: [
            if (!_isNew)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  if (await confirmDialog(context, 'Delete entry?', 'This journal entry will be removed.')) {
                    if (!context.mounted) return;
                    await context.read<WorkStore>().deleteJournal(_entry);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            Padding(padding: const EdgeInsets.only(right: 8), child: FilledButton(onPressed: _save, child: const Text('Save'))),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            AppCard(
              child: Column(children: [
                _scale('Mood', moodEmoji, _entry.mood, (v) => setState(() => _entry.mood = v)),
                const SizedBox(height: 12),
                _scale('Energy', energyEmoji, _entry.energy, (v) => setState(() => _entry.energy = v)),
              ]),
            ),
            if (done.isNotEmpty) ...[
              SectionHeader('Completed · ${done.length}'),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final t in done)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        const Icon(Icons.check_circle_rounded, size: 16, color: AppColors.success),
                        const SizedBox(width: 8),
                        Expanded(child: Text(t.title, style: const TextStyle(fontSize: 13.5))),
                      ]),
                    ),
                ]),
              ),
            ],
            const SectionHeader('What did you work on?'),
            TextField(controller: _content, maxLines: null, minLines: 4, textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Notes, thoughts, decisions…')),
            const SectionHeader('Wins'),
            TextField(controller: _wins, maxLines: null, minLines: 2, textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'What went well?')),
            const SectionHeader('Blockers'),
            TextField(controller: _blockers, maxLines: null, minLines: 2, textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'What slowed you down?')),
            const SectionHeader('Learned'),
            TextField(controller: _learned, maxLines: null, minLines: 2, textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'New things you learned')),
            if (hasKey) ...[
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: AiButton(
                    label: 'Stand-up summary',
                    icon: Icons.summarize_rounded,
                    loading: _busy,
                    onPressed: () => _run(() => work.aiSummarizeDay(widget.date)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AiButton(
                    label: 'Reflect',
                    icon: Icons.self_improvement_rounded,
                    onPressed: _busy ? null : () => _run(() => work.aiJournalReflect(_entry)),
                  ),
                ),
              ]),
            ],
            if (_ai != null) ...[
              const SizedBox(height: 12),
              AiResultCard(title: 'AI summary', text: _ai!, onClose: () => setState(() => _ai = null)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scale(String label, List<String> emoji, int value, ValueChanged<int> onChanged) => Row(children: [
        SizedBox(width: 64, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        for (var i = 1; i <= 5; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: value == i ? AppColors.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: value == i ? AppColors.primary : AppColors.border),
                ),
                alignment: Alignment.center,
                child: Text(emoji[i - 1], style: const TextStyle(fontSize: 18)),
              ),
            ),
          ),
      ]);
}
