// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../common/consts.dart';
import '../../extensions/context_extensions.dart';
import '../../models/habit_date.dart';
import '../../models/habit_form.dart';
import '../../models/habit_insights.dart';
import '../../models/habit_summary.dart';
import '../../providers/app_ui/app_first_day.dart';
import '../../providers/workflow/group_manager.dart';
import '../../providers/workflow/habits_manager.dart';
import '../../routes/app_router.dart';
import '../../routes/helpers/habit_detail_helper.dart';
import '../../utils/jalali_date.dart';

const _groupGreen = Color(0xFF4CAF50);
const _groupYellow = Color(0xFFFFC107);
const _groupRed = Color(0xFFF44336);

Color _groupColorForPercent(double percent) {
  if (percent >= 80) return _groupGreen;
  if (percent >= 50) return _groupYellow;
  return _groupRed;
}

/// A real folder view showing all active habits of [groupUUID], skip-adjusted
/// folder & habit goal statistics across Day/Week/Month/Season/Year/All-time,
/// and quick move-to-folder actions.
class GroupFolderPage extends StatefulWidget {
  final String groupUUID;
  final String groupName;

  const GroupFolderPage({
    super.key,
    required this.groupUUID,
    required this.groupName,
  });

  @override
  State<GroupFolderPage> createState() => _GroupFolderPageState();
}

class _GroupFolderPageState extends State<GroupFolderPage> {
  List<HabitSummaryData>? _habits;
  HabitTargetPeriodType _period = HabitTargetPeriodType.month;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final access = context.read<HabitsDisplayAccess>();
    final collection = await access.loadHabitSummaryCollectionData();
    final habits =
        collection.values
            .where((h) => h.isActived && h.groupId == widget.groupUUID)
            .toList()
          ..sort((a, b) => a.sortPostion.compareTo(b.sortPostion));
    if (mounted) setState(() => _habits = habits);
  }

  Future<void> _move(HabitSummaryData habit) async {
    final access = context.read<HabitsDisplayAccess>();
    final groups = await context.read<GroupManager>().loadAllActiveGroups();
    if (!mounted) return;
    // Value: a group uuid, '' for "no folder".
    final target = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('بدون پوشه'),
              onTap: () => Navigator.pop(context, ''),
            ),
            for (final group in groups)
              if (group.uuid != null && group.uuid != widget.groupUUID)
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(group.name ?? ''),
                  onTap: () => Navigator.pop(context, group.uuid),
                ),
          ],
        ),
      ),
    );
    if (target == null) return;
    await access.updateHabitGroupIds(
      [habit.uuid],
      [target.isEmpty ? null : target],
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final habits = _habits;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.groupName),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'ویرایش پوشه',
            onPressed: () => Navigator.of(context).pop('edit'),
          ),
        ],
      ),
      body: habits == null
          ? const Center(child: CircularProgressIndicator())
          : habits.isEmpty
          ? const Center(child: Text('این پوشه عادتی ندارد'))
          : _body(context, habits),
    );
  }

  String _freqLabel(HabitSummaryData habit) {
    final f = habit.frequency;
    if (f.isDaily) return 'روزانه';
    return switch (f.type) {
      HabitFrequencyType.weekly => 'هفته‌ای ${toPersianDigits(f.freq)} بار',
      HabitFrequencyType.monthly => 'ماهی ${toPersianDigits(f.freq)} بار',
      _ => '${toPersianDigits(f.freq)} بار در ${toPersianDigits(f.days)} روز',
    };
  }

  String _periodLabel(HabitTargetPeriodType p) => switch (p) {
    HabitTargetPeriodType.day => 'امروز',
    HabitTargetPeriodType.week => 'این هفته',
    HabitTargetPeriodType.month => 'این ماه',
    HabitTargetPeriodType.season => 'این فصل',
    HabitTargetPeriodType.year => 'امسال',
    HabitTargetPeriodType.allTime => 'تمام دوره',
  };

  Widget _body(BuildContext context, List<HabitSummaryData> habits) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final useJalali = isJalaliEnabled(localeTag);
    final fa = isPersianLocale(localeTag) || useJalali;
    final firstDay = context.maybeRead<AppFirstDayViewModel>()?.firstDay ?? defaultFirstDay;
    final today = HabitDate.now();

    String fmtNum(Object n) => fa ? toPersianDigits(n) : '$n';
    String fmtVal(double v) => v == v.roundToDouble()
        ? fmtNum(v.toInt())
        : fmtNum(v.toStringAsFixed(1));

    final groupStats = calculateGroupGoalStats(
      habits: habits,
      today: today,
      firstDay: firstDay,
      useJalali: useJalali,
      period: _period,
    );
    final overallPct = groupStats.averagePercent;
    final overallColor = overallPct == null
        ? scheme.primary
        : _groupColorForPercent(overallPct);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final p in HabitTargetPeriodType.values)
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(_periodLabel(p)),
                selected: _period == p,
                onSelected: (_) => setState(() => _period = p),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'آمار کلی پوشه: ${widget.groupName}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  overallPct == null
                      ? '${fmtNum(habits.length)} عادت'
                      : '${fmtNum(habits.length)} عادت  •  مشارکت ${_periodLabel(_period)}: '
                            '${fmtNum(overallPct.round())}٪  '
                            '(${fmtVal(groupStats.totalDone)} از ${fmtVal(groupStats.totalExpected)}'
                            '${groupStats.totalSkips > 0 ? '، با کسر ${fmtNum(groupStats.totalSkips)} ردشده' : ''})',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: overallPct == null
                        ? 0
                        : (overallPct / 100.0).clamp(0.0, 1.0),
                    minHeight: 8,
                    color: overallColor,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final habit in habits)
          _habitTile(
            context,
            habit,
            today: today,
            firstDay: firstDay,
            useJalali: useJalali,
            fmtNum: fmtNum,
            fmtVal: fmtVal,
          ),
      ],
    );
  }

  Widget _habitTile(
    BuildContext context,
    HabitSummaryData habit, {
    required HabitDate today,
    required int firstDay,
    required bool useJalali,
    required String Function(Object) fmtNum,
    required String Function(double) fmtVal,
  }) {
    final targets = calculateHabitTargets(
      habit: habit,
      today: today,
      firstDay: firstDay,
      useJalali: useJalali,
      isQuantitative: false,
    );
    final t = targets.firstWhere((item) => item.period == _period);
    final pct = t.expected > 0 ? t.percent : null;
    final barColor = pct == null ? null : _groupColorForPercent(pct);

    return ListTile(
      dense: true,
      title: Text('${habit.name}  ←  ${_freqLabel(habit)}'),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: pct == null ? 0 : (pct / 100.0).clamp(0.0, 1.0),
                  minHeight: 6,
                  color: barColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              pct == null
                  ? '—'
                  : '${fmtNum(pct.round())}٪ (${fmtVal(t.actual)}/${fmtVal(t.expected)})',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: barColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.drive_file_move_outlined),
        tooltip: 'انتقال به پوشه‌ی دیگر',
        onPressed: () => _move(habit),
      ),
      onTap: () => context.pushNamed<Object?>(
        AppRoute.habitDetail.name,
        pathParameters: {'habitId': habit.uuid},
        extra: const HabitDetailExtra(),
      ),
    );
  }
}
