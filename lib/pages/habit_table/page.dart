// Copyright 2026 mhabit fork contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'package:collection/collection.dart';
import 'package:intl/intl.dart';
import 'package:linked_scroll_controller/linked_scroll_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/localizations.dart';
import '../../logging/helper.dart';
import '../../models/_habit_repo_actions/change_record_status_action.dart';
import '../../models/app_event.dart';
import '../../models/habit_date.dart';
import '../../models/habit_form.dart';
import '../../models/habit_streak.dart' show isHabitRecordQualified;
import '../../models/habit_summary.dart';
import '../../extensions/custom_color_extensions.dart';
import '../../providers/app_ui/app_first_day.dart';
import '../../providers/workflow/app_event.dart';
import '../../providers/workflow/habits_manager.dart';
import '../../utils/jalali_date.dart';
import '../../theme/color.dart';

/// Multi-day overview of all active habits, similar to the table view of Loop
/// Habit Tracker: one row per habit, one column per day (newest first), and
/// tapping a cell changes that day's status like the main list does.
class HabitTablePage extends StatefulWidget {
  const HabitTablePage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(builder: (_) => const HabitTablePage()),
      );

  @override
  State<HabitTablePage> createState() => _HabitTablePageState();
}

class _HabitTablePageState extends State<HabitTablePage> {
  static const _dayCount = 90;
  static const _cellWidth = 56.0;
  static const _rowHeight = 56.0;
  static const _headerHeight = 76.0;
  static const _nameWidth = 132.0;

  final _scrollGroup = LinkedScrollControllerGroup();
  late final ScrollController _headerController = _scrollGroup.addAndGet();
  late final ScrollController _bodyController = _scrollGroup.addAndGet();

  late final HabitsDisplayAccess _access;
  late final AppEventBus _events;
  late final int _firstDay;
  List<HabitSummaryData>? _habits;
  bool _jalali = false;

  @override
  void initState() {
    super.initState();
    _access = context.read<HabitsDisplayAccess>();
    _events = context.read<AppEventBus>();
    _firstDay = context.read<AppFirstDayViewModel>().firstDay;
    _loadCalendar();
    _load();
  }

  Future<void> _loadCalendar() async {
    await loadJalaliPreference();
    if (!mounted) return;
    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final jalali = isJalaliEnabled(localeTag);
    if (jalali != _jalali) setState(() => _jalali = jalali);
  }

  Future<void> _setJalali(bool value) async {
    setState(() => _jalali = value);
    await setJalaliPreference(value);
  }

  Future<void> _openSettings(_TableStrings strings) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.calendar, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(strings.gregorian)),
                    ButtonSegment(value: true, label: Text(strings.jalali)),
                  ],
                  selected: {_jalali},
                  onSelectionChanged: (v) {
                    _setJalali(v.first);
                    setSheetState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _headerController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final collection = await _access.loadHabitSummaryCollectionData();
      final habits = collection.values.where((h) => h.isActived).toList()
        ..sort((a, b) => a.sortPostion.compareTo(b.sortPostion));
      for (final habit in habits) {
        habit.reCalculateAutoComplateRecords(firstDay: _firstDay);
      }
      if (!mounted) return;
      setState(() => _habits = habits);
    } on Object catch (e) {
      appLog.habit.error('HabitTablePage.load', ex: ['load failed'], error: e);
      if (mounted) setState(() => _habits = const []);
    }
  }

  Future<void> _toggle(HabitSummaryData habit, HabitDate date) async {
    try {
      final results = await _access.changeHabitRecordStatus(
        preAction: AutoChangeRecordStatusAction(data: habit, dateList: [date]),
        postActionBuilder: (results) =>
            ChangeRecordStatusPostAction(data: habit, results: results),
        beforeReminderUpdate: (changedHabit, _) {
          changedHabit.reCalculateAutoComplateRecords(firstDay: _firstDay);
          if (mounted) setState(() {});
        },
      );
      final result = results.firstOrNull;
      if (result == null) return;
      _events.push(
        HabitRecordsChangedEvent(
          msg: 'habit_table.record.changed',
          uuidList: [habit.uuid],
          dateList: [result.date],
          status: result.status,
        ),
      );
    } on Object catch (e) {
      appLog.habit.error('HabitTablePage.toggle', ex: ['toggle failed'], error: e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = _TableStrings.of(L10n.of(context)?.localeName);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: strings.settings,
            onPressed: () => _openSettings(strings),
          ),
        ],
      ),
      body: _buildBody(context, strings),
    );
  }

  Widget _buildBody(BuildContext context, _TableStrings strings) {
    final habits = _habits;
    if (habits == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (habits.isEmpty) {
      return Center(child: Text(strings.empty));
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final customColors = theme.extension<CustomColors>();
    final locale = Localizations.localeOf(context).toString();
    final today = HabitDate.now();
    final days = [for (var i = 0; i < _dayCount; i++) today.subtractDays(i)];
    final lineColor = scheme.outlineVariant.withValues(alpha: 0.4);

    Widget headerCell(HabitDate date) {
      final plain = DateTime(date.year, date.month, date.day);
      final isToday = date == today;
      final j = _jalali ? toJalali(plain) : null;
      final fa = isPersianLocale(locale);
      final weekday = (j != null && fa)
          ? persianWeekdayFull(plain)
          : DateFormat.E(locale).format(plain);
      final dayText = j != null ? toPersianDigits(j.day) : '${date.day}';
      final isMonthStart = (j?.day ?? date.day) == 1;
      final dayNum = j?.day ?? date.day;
      final showMonthLabel = dayNum == 10 || (isToday && dayNum >= 2 && dayNum < 10);
      final monthText = !showMonthLabel
          ? ''
          : (j != null
                ? persianMonthName(j.month, latinFallback: !fa)
                : DateFormat.MMM(locale).format(plain));
      final yearText = !showMonthLabel
          ? ''
          : (j != null ? toPersianDigits(j.year) : '${date.year}');
      return SizedBox(
        width: _cellWidth,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 24,
              child: showMonthLabel
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          monthText,
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                            height: 1.05,
                          ),
                        ),
                        Text(
                          yearText,
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 8.5,
                            color: scheme.outline,
                            height: 1.05,
                          ),
                        ),
                      ],
                    )
                  : null,
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                weekday,
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: isMonthStart
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: scheme.tertiary, width: 2.6),
                    )
                  : null,
              child: Text(
                dayText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isMonthStart
                      ? FontWeight.w900
                      : (isToday ? FontWeight.bold : FontWeight.normal),
                  fontSize: isMonthStart
                      ? (theme.textTheme.bodyMedium?.fontSize ?? 14) + 2
                      : null,
                  color: isToday
                      ? scheme.primary
                      : (isMonthStart ? scheme.tertiary : null),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget cell(HabitSummaryData habit, HabitDate date) {
      final color =
          customColors?.getColor(habit.color, brightness: theme.brightness) ??
          scheme.primary;
      final record = habit.getRecordByDate(date);
      // Thin divider after the first day of each week (Saturday in Jalali).
      final isWeekStart = _jalali
          ? date.weekday == DateTime.saturday
          : date.weekday == _firstDay;
      final enabled = date >= habit.startDate;
      final isDone = record?.status == HabitRecordStatus.done;
      final isSkip = record?.status == HabitRecordStatus.skip;
      final isAuto = !isDone && !isSkip && habit.isRecordAutoComplated(date);

      final Widget icon;
      if (isDone) {
        final qualified = isHabitRecordQualified(habit, record!);
        icon = Icon(
          Icons.check_rounded,
          size: 28,
          color: qualified ? color : color.withValues(alpha: 0.45),
        );
      } else if (isSkip) {
        icon = Icon(Icons.remove_rounded, size: 24, color: scheme.outline);
      } else if (isAuto) {
        icon = Icon(
          Icons.check_rounded,
          size: 28,
          color: color.withValues(alpha: 0.3),
        );
      } else {
        icon = Icon(
          Icons.circle,
          size: 6,
          color: scheme.outlineVariant.withValues(alpha: enabled ? 1 : 0.4),
        );
      }
      return InkResponse(
        onTap: enabled ? () => _toggle(habit, date) : null,
        child: Container(
          width: _cellWidth,
          height: _rowHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: BorderDirectional(
              bottom: BorderSide(color: lineColor),
              end: isWeekStart ? BorderSide(color: lineColor) : BorderSide.none,
            ),
          ),
          child: icon,
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: _headerHeight,
          child: Row(
            children: [
              const SizedBox(width: _nameWidth),
              Expanded(
                child: SingleChildScrollView(
                  controller: _headerController,
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [for (final d in days) headerCell(d)]),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: lineColor),
        Expanded(
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _nameWidth,
                  child: Column(
                    children: [
                      for (final habit in habits)
                        Container(
                          height: _rowHeight,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: AlignmentDirectional.centerStart,
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: lineColor)),
                          ),
                          child: Text(
                            habit.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _bodyController,
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      children: [
                        for (final habit in habits)
                          Row(children: [for (final d in days) cell(habit, d)]),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Built-in Persian/English strings so the feature needs no regenerated
/// localization files. Other locales fall back to English.
class _TableStrings {
  final String title;
  final String empty;
  final String settings;
  final String calendar;
  final String gregorian;
  final String jalali;

  const _TableStrings({
    required this.title,
    required this.empty,
    required this.settings,
    required this.calendar,
    required this.gregorian,
    required this.jalali,
  });

  static const _fa = _TableStrings(
    title: 'جدول عادت‌ها',
    empty: 'عادت فعالی وجود ندارد',
    settings: 'تنظیمات جدول',
    calendar: 'تقویم',
    gregorian: 'میلادی',
    jalali: 'شمسی',
  );

  static const _en = _TableStrings(
    title: 'Habit table',
    empty: 'No active habits',
    settings: 'Table settings',
    calendar: 'Calendar',
    gregorian: 'Gregorian',
    jalali: 'Jalali',
  );

  static _TableStrings of(String? localeName) =>
      (localeName?.startsWith('fa') ?? false) ? _fa : _en;
}
