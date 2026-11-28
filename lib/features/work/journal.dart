import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/icons.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../core/voice.dart';
import '../../stores/work_store.dart';

const moodLabels = ['Rough', 'Meh', 'Okay', 'Good', 'Great'];
const energyLabels = ['Drained', 'Low', 'Steady', 'High', 'Peak'];

class JournalTab extends StatelessWidget {
  const JournalTab({super.key});
  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final todayEntry = work.entryFor(DateTime.now());
    final doneToday = work.completedOn(DateTime.now());
    var i = 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: today))),
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(todayEntry == null ? 'How did today go?' : 'Today’s entry',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: AppColors.text, letterSpacing: -0.3)),
                const SizedBox(height: 3),
                Text('${doneToday.length} done · ${fmtMinutes(work.focusMinutesOn(DateTime.now()))} focused',
                    style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            if (todayEntry != null) ...[
              Icon(Ic.mood[todayEntry.mood - 1], color: AppColors.muted, size: 22),
              const SizedBox(width: 10),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(99)),
              child: Text(todayEntry == null ? 'Write' : 'Open', style: TextStyle(color: AppColors.onInk, fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
          ]),
        ),
        if (work.journal.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: EmptyState(
              icon: Ic.journal,
              title: 'Start a work log',
              message: 'A few lines a day about what you did, what blocked you and what you learned. It adds up fast.',
            ),
          )
        else ...[
          const SectionHeader('Past entries'),
          for (final j in work.journal)
            FadeIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalEditorScreen(date: j.date))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(fmtDate(j.date), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: AppColors.text))),
                      Icon(Ic.mood[j.mood - 1], size: 18, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Text(moodLabels[j.mood - 1], style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    ]),
                    if (j.content.isNotEmpty || j.wins.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(j.content.isNotEmpty ? j.content : j.wins,
                          maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14)),
                    ],
                    if (j.blockers.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Pill('Blocked: ${truncate(j.blockers.split('\n').first, 40)}', color: AppColors.danger),
                    ],
                  ]),
                ),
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
  String _aiTitle = 'Summary';

  @override
  void initState() {
    super.initState();
    final e = context.read<WorkStore>().entryFor(widget.date);
    _isNew = e == null;
    _entry = e ?? JournalEntry(date: dateOnly(widget.date));
    _content = TextEditingController(text: _entry.content);
    _wins = TextEditingController(text: _entry.wins);
    _blockers = TextEditingController(text: _entry.blockers);
    _learned = TextEditingController(text: _entry.learned);
    _ai = _entry.aiSummary.isEmpty ? null : _entry.aiSummary;
  }

  bool get _empty => _content.text.trim().isEmpty && _wins.text.trim().isEmpty && _blockers.text.trim().isEmpty && _learned.text.trim().isEmpty;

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

  Future<void> _run(String title, Future<String> Function() f) async {
    setState(() => _busy = true);
    try {
      await _save(pop: false);
      final r = await f();
      setState(() {
        _ai = r;
        _aiTitle = title;
      });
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
                icon: const Icon(Ic.trash, size: 21),
                onPressed: () async {
                  if (await confirmDialog(context, 'Delete entry?', 'This journal entry will be removed.')) {
                    if (!context.mounted) return;
                    await context.read<WorkStore>().deleteJournal(_entry);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: _save, child: const Text('Done')),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Scale(label: 'Mood', labels: moodLabels, icons: Ic.mood, value: _entry.mood, onChanged: (v) => setState(() => _entry.mood = v)),
                const SizedBox(height: 16),
                _Scale(label: 'Energy', labels: energyLabels, value: _entry.energy, onChanged: (v) => setState(() => _entry.energy = v)),
              ]),
            ),
            if (done.isNotEmpty) ...[
              SectionHeader('Completed  ${done.length}'),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final t in done)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Icon(Ic.check, size: 14, color: AppColors.success),
                        const SizedBox(width: 10),
                        Expanded(child: Text(t.title, style: TextStyle(fontSize: 14, color: AppColors.text))),
                      ]),
                    ),
                ]),
              ),
            ],
            _field('What did you work on?', _content, 'Notes, thoughts, decisions', 4),
            _field('Wins', _wins, 'What went well', 2),
            _field('Blockers', _blockers, 'What slowed you down', 2),
            _field('Learned', _learned, 'Something new', 2),
            if (hasKey) ...[
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: AiButton(label: 'Stand-up summary', icon: Ic.summary, loading: _busy, onPressed: () => _run('Stand-up summary', () => work.aiSummarizeDay(widget.date)))),
                const SizedBox(width: 10),
                Expanded(child: AiButton(label: 'Reflect', icon: Ic.ask, onPressed: _busy ? null : () => _run('Reflection', () => work.aiJournalReflect(_entry)))),
              ]),
            ],
            Swap(
              child: _ai == null
                  ? const SizedBox(key: ValueKey('n'), width: double.infinity)
                  : Padding(
                      key: ValueKey(_ai),
                      padding: const EdgeInsets.only(top: 12),
                      child: AiResultCard(title: _aiTitle, text: _ai!, onClose: () => setState(() => _ai = null)),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController c, String hint, int lines) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(label),
          TextField(controller: c, maxLines: null, minLines: lines, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(suffixIcon: MicButton(controller: c), hintText: hint)),
        ],
      );
}

class _Scale extends StatelessWidget {
  final String label;
  final List<String> labels;
  final List<IconData>? icons;
  final int value;
  final ValueChanged<int> onChanged;
  const _Scale({required this.label, required this.labels, this.icons, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppColors.text)),
          const Spacer(),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: Text(labels[value - 1], key: ValueKey(value), style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 1; i <= 5; i++)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: 42,
                  margin: EdgeInsets.only(right: i < 5 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: i <= value ? AppColors.ink.withValues(alpha: 0.12 + 0.88 * (i / 5)) : AppColors.surface2,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: icons != null
                      ? Icon(icons![i - 1], size: 20, color: i <= value && i >= 3 ? AppColors.onInk : AppColors.muted)
                      : Text('$i', style: TextStyle(fontWeight: FontWeight.w600, color: i <= value && i >= 3 ? AppColors.onInk : AppColors.muted)),
                ),
              ),
            ),
        ]),
      ]);
}
