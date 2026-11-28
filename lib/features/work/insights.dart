import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/gemini.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../stores/work_store.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _days = 14;
  String? _review;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkStore>();
    final hasKey = context.read<GeminiService>().ready;
    final days = List.generate(_days, (i) => today.subtract(Duration(days: _days - 1 - i)));
    final done = days.map((d) => work.completedOn(d).length).toList();
    final focus = days.map((d) => work.focusMinutesOn(d)).toList();
    final totalDone = done.fold(0, (a, b) => a + b);
    final totalFocus = focus.fold(0, (a, b) => a + b);
    final created = work.tasks.where((t) => !t.createdAt.isBefore(days.first)).length;

    // hour-of-day productivity
    final hours = List.filled(24, 0);
    for (final t in work.tasks.where((t) => t.completedAt != null)) {
      hours[t.completedAt!.hour]++;
    }
    for (final f in work.focus) {
      hours[f.start.hour] += (f.minutes / 25).round();
    }
    final peak = hours.indexOf(hours.reduce((a, b) => a > b ? a : b));
    final hasHours = hours.any((h) => h > 0);

    // weekday
    final weekday = List.filled(7, 0);
    for (final t in work.tasks.where((t) => t.completedAt != null)) {
      weekday[t.completedAt!.weekday - 1]++;
    }

    // tags
    final tagCount = <String, int>{};
    for (final t in work.tasks.where((t) => t.isDone && t.completedAt != null && !t.completedAt!.isBefore(days.first))) {
      for (final tag in t.tags) {
        tagCount[tag] = (tagCount[tag] ?? 0) + 1;
      }
    }
    final topTags = tagCount.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final moods = days.map((d) => work.entryFor(d)).toList();
    final hasMood = moods.any((m) => m != null);

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 14, label: Text('14 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {_days},
            onSelectionChanged: (s) => setState(() => _days = s.first),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [
              StatTile(label: 'Tasks completed', value: '$totalDone', icon: Icons.check_circle_rounded, color: AppColors.success,
                  sub: '${(totalDone / _days).toStringAsFixed(1)}/day'),
              StatTile(label: 'Focus time', value: fmtMinutes(totalFocus), icon: Icons.timer_rounded, color: AppColors.primary,
                  sub: '${fmtMinutes(totalFocus ~/ _days)}/day'),
              StatTile(label: 'Tasks created', value: '$created', icon: Icons.add_task_rounded, color: AppColors.info,
                  sub: created == 0 ? null : 'completion ${(totalDone / created * 100).clamp(0, 999).round()}%'),
              StatTile(label: 'Streak', value: '${work.streak} days', icon: Icons.local_fire_department_rounded, color: AppColors.warning,
                  sub: '${work.overdueTasks.length} overdue now'),
            ],
          ),
          if (hasKey) ...[
            const SizedBox(height: 14),
            AiButton(
              label: 'AI weekly review',
              icon: Icons.psychology_alt_rounded,
              loading: _busy,
              onPressed: () async {
                setState(() => _busy = true);
                try {
                  final r = await work.aiWeeklyReview();
                  setState(() => _review = r);
                } on GeminiException catch (e) {
                  if (context.mounted) toast(context, e.message, error: true);
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
            ),
          ],
          if (_review != null) ...[
            const SizedBox(height: 12),
            AiResultCard(title: 'Weekly review', text: _review!, onClose: () => setState(() => _review = null)),
          ],
          const SectionHeader('Completed per day'),
          _ChartCard(child: _bars(days, done.map((e) => e.toDouble()).toList(), AppColors.success)),
          const SectionHeader('Focus minutes per day'),
          _ChartCard(child: _bars(days, focus.map((e) => e.toDouble()).toList(), AppColors.primary)),
          if (hasMood) ...[
            const SectionHeader('Mood & energy'),
            _ChartCard(
              child: Column(children: [
                SizedBox(
                  height: 150,
                  child: LineChart(LineChartData(
                    minY: 1,
                    maxY: 5,
                    minX: 0,
                    maxX: (_days - 1).toDouble(),
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    lineTouchData: const LineTouchData(enabled: false),
                    lineBarsData: [
                      _line([for (var i = 0; i < _days; i++) if (moods[i] != null) FlSpot(i.toDouble(), moods[i]!.mood.toDouble())], AppColors.pink),
                      _line([for (var i = 0; i < _days; i++) if (moods[i] != null) FlSpot(i.toDouble(), moods[i]!.energy.toDouble())], AppColors.warning),
                    ],
                  )),
                ),
                const SizedBox(height: 8),
                const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.circle, size: 10, color: AppColors.pink),
                  SizedBox(width: 4),
                  Text('Mood', style: TextStyle(fontSize: 12)),
                  SizedBox(width: 16),
                  Icon(Icons.circle, size: 10, color: AppColors.warning),
                  SizedBox(width: 4),
                  Text('Energy', style: TextStyle(fontSize: 12)),
                ]),
              ]),
            ),
          ],
          if (hasHours) ...[
            SectionHeader('Most productive around ${peak == 0 ? 12 : (peak > 12 ? peak - 12 : peak)} ${peak < 12 ? 'AM' : 'PM'}'),
            _ChartCard(
              child: SizedBox(
                height: 120,
                child: BarChart(BarChartData(
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(enabled: false),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 20,
                        getTitlesWidget: (v, m) => v.toInt() % 6 == 0
                            ? Padding(padding: const EdgeInsets.only(top: 4), child: Text('${v.toInt()}h', style: const TextStyle(fontSize: 10, color: AppColors.muted)))
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var h = 0; h < 24; h++)
                      BarChartGroupData(x: h, barRods: [
                        BarChartRodData(
                          toY: hours[h].toDouble(),
                          width: 7,
                          color: h == peak ? AppColors.violet : AppColors.violet.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ]),
                  ],
                )),
              ),
            ),
            const SectionHeader('By weekday'),
            _ChartCard(
              child: Row(children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(children: [
                      Text('${weekday[i]}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Container(
                        height: 60,
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: weekday.reduce((a, b) => a > b ? a : b) == 0
                              ? 0.02
                              : (weekday[i] / weekday.reduce((a, b) => a > b ? a : b)).clamp(0.04, 1.0),
                          child: Container(
                            width: 18,
                            decoration: BoxDecoration(color: AppColors.info, borderRadius: BorderRadius.circular(5)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i], style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                    ]),
                  ),
              ]),
            ),
          ],
          if (topTags.isNotEmpty) ...[
            const SectionHeader('What you worked on'),
            _ChartCard(
              child: Column(children: [
                for (final t in topTags.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      SizedBox(width: 90, child: Text('#${t.key}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                      Expanded(child: UsageBar(t.value / topTags.first.value, color: AppColors.violet, height: 8)),
                      SizedBox(width: 32, child: Text('${t.value}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
                    ]),
                  ),
              ]),
            ),
          ],
          if (totalDone == 0 && totalFocus == 0)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text('Complete tasks and run focus sessions — your insights will build up here.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            ),
        ],
      ),
    );
  }

  LineChartBarData _line(List<FlSpot> spots, Color c) => LineChartBarData(
        spots: spots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: c,
        barWidth: 3,
        dotData: const FlDotData(show: true),
      );

  Widget _bars(List<DateTime> days, List<double> values, Color color) {
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 150,
      child: BarChart(BarChartData(
        maxY: maxV == 0 ? 1 : maxV * 1.15,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
              '${DateFormat('d MMM').format(days[g.x])}\n${rod.toY.toInt()}',
              const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, m) {
                final i = v.toInt();
                final step = days.length > 14 ? 5 : (days.length > 7 ? 2 : 1);
                if (i < 0 || i >= days.length || (days.length - 1 - i) % step != 0) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(days.length <= 7 ? DateFormat('E').format(days[i]).substring(0, 2) : '${days[i].day}',
                      style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: values[i],
                width: days.length > 14 ? 6 : 12,
                color: sameDay(days[i], DateTime.now()) ? color : color.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(4),
              ),
            ]),
        ],
      )),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final Widget child;
  const _ChartCard({required this.child});
  @override
  Widget build(BuildContext context) => AppCard(padding: const EdgeInsets.fromLTRB(14, 18, 14, 10), child: child);
}
