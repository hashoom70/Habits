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

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/consts.dart';
import '../../../models/habit_color.dart';
import '../../../models/habit_date.dart';
import '../../../models/habit_insights.dart';
import '../../../models/habit_stats_calendar.dart';
import '../../../models/habit_summary.dart';
import '../../../utils/jalali_date.dart';
import 'habit_detail_chart_title.dart';
import 'habit_detail_tile_list.dart';

const _insightGreen = Color(0xFF4CAF50);
const _insightYellow = Color(0xFFFFC107);
const _insightRed = Color(0xFFF44336);

Color _colorByPercent(double percent) {
  if (percent >= 80) return _insightGreen;
  if (percent >= 50) return _insightYellow;
  return _insightRed;
}

/// Remembers the selected ranges per habit while the tiles are scrolled out of
/// the list and rebuilt, so scrolling never resets them to "all period".
final Map<String, HabitWeekdayRange> _weekdayRangeStore =
    <String, HabitWeekdayRange>{};
final Map<String, HabitAdherencePeriodMode> _adherenceModeStore =
    <String, HabitAdherencePeriodMode>{};

/// Loop Habit Tracker style Target section showing Day, Week, Month,
/// independent Jalali Season, Year, and All Time targets with skip-adjusted
/// expectations and "روزهای ثبت‌شده" counts.
class HabitDetailTargetTile extends StatelessWidget {
  final HabitSummaryData habit;
  final HabitDate today;
  final int firstDay;
  final String? localeName;
  final String? dailyGoalUnit;
  final bool? isQuantitative;

  const HabitDetailTargetTile({
    super.key,
    required this.habit,
    required this.today,
    this.firstDay = defaultFirstDay,
    this.localeName,
    this.dailyGoalUnit,
    this.isQuantitative,
  });

  @override
  Widget build(BuildContext context) {
    final strings = _InsightStrings.of(localeName);
    final locale = Localizations.localeOf(context).toString();
    final useJalali = isJalaliEnabled(localeName ?? locale);
    final fa = isPersianLocale(localeName ?? locale);
    String fmtNum(Object v) => fa ? toPersianDigits(v) : '$v';

    String fmtVal(double v) => v == v.roundToDouble()
        ? fmtNum(v.toInt())
        : fmtNum(v.toStringAsFixed(1));

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final unit = dailyGoalUnit?.trim() ?? '';
    final hasUnit = unit.isNotEmpty;

    final targets = calculateHabitTargets(
      habit: habit,
      today: today,
      firstDay: firstDay,
      useJalali: useJalali,
      isQuantitative: isQuantitative,
    );

    String labelFor(HabitTargetProgress item) {
      switch (item.period) {
        case HabitTargetPeriodType.day:
          return strings.targetDay;
        case HabitTargetPeriodType.week:
          return strings.targetWeek;
        case HabitTargetPeriodType.month:
          final mName = useJalali
              ? persianMonthName(toJalali(item.start).month, latinFallback: !fa)
              : DateFormat.MMM(locale).format(item.start);
          return '${strings.targetMonth} ($mName ${fmtNum(item.year)})';
        case HabitTargetPeriodType.season:
          final sName = strings.seasons[(item.seasonIndex ?? 0).clamp(0, 3)];
          return '${strings.targetSeason} ($sName ${fmtNum(item.year)})';
        case HabitTargetPeriodType.year:
          return '${strings.targetYear} (${fmtNum(item.year)})';
        case HabitTargetPeriodType.allTime:
          return strings.targetAllTime;
      }
    }

    return HabitDetailTileList(
      title: HabitDetailChartTitle(
        title: hasUnit ? '${strings.targetTitle} ($unit)' : strings.targetTitle,
      ),
      contentChildren: [
        for (final item in targets)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        labelFor(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${fmtNum(item.doneDays)} ${strings.loggedDaysSuffix}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      hasUnit && item.isQuantitative
                          ? '${fmtVal(item.actual)}/${fmtVal(item.expected)} $unit'
                          : '${fmtVal(item.actual)}/${fmtVal(item.expected)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _colorByPercent(item.percent),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3.5),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: (item.percent / 100.0).clamp(0.0, 1.0),
                          minHeight: 8,
                          color: _colorByPercent(item.percent),
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '${fmtNum(item.percent.round())}%',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _colorByPercent(item.percent),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Interactive adherence bar chart supporting Weekly, Monthly, independent
/// Jalali Seasonal (never merged across years), and Yearly periods, scrollable
/// all the way back to `habit.startDate`, with percentage labels above every bar.
class HabitDetailAdherenceTile extends StatefulWidget {
  final HabitSummaryData habit;
  final HabitDate today;
  final int firstDay;
  final String? localeName;
  final HabitColor? habitColor;

  const HabitDetailAdherenceTile({
    super.key,
    required this.habit,
    required this.today,
    this.firstDay = defaultFirstDay,
    this.localeName,
    this.habitColor,
  });

  @override
  State<HabitDetailAdherenceTile> createState() =>
      _HabitDetailAdherenceTileState();
}

class _Bar {
  final String line1;
  final String? line2;
  final String fullLabel;
  final double expected;
  final int actual;

  const _Bar({
    required this.line1,
    this.line2,
    required this.fullLabel,
    required this.expected,
    required this.actual,
  });

  double? get percent =>
      expected > 0 ? (actual / expected * 100).clamp(0.0, 100.0) : null;
}

class _HabitDetailAdherenceTileState extends State<HabitDetailAdherenceTile> {
  static const _topPercentHeight = 16.0;
  static const _chartHeight = 84.0;
  static const _bottomLabelHeight = 28.0;

  late HabitAdherencePeriodMode _mode =
      _adherenceModeStore['${widget.habit.uuid}'] ??
      HabitAdherencePeriodMode.monthly;
  int? _selected;

  List<_Bar> _buildBars(
    _InsightStrings strings,
    String locale, {
    required bool useJalali,
    required bool fa,
    required String Function(Object) fmtNum,
  }) {
    final periods = calculateHabitAdherencePeriods(
      habit: widget.habit,
      today: widget.today,
      mode: _mode,
      firstDay: widget.firstDay,
      useJalali: useJalali,
    );

    return [
      for (final p in periods)
        switch (_mode) {
          HabitAdherencePeriodMode.weekly => () {
              final shortStart = useJalali
                  ? formatJalaliCompactMd(
                      p.start,
                      persianDigits: fa,
                      leadingZero: false,
                    )
                  : DateFormat.Md(locale).format(p.start);
              return _Bar(
                line1: shortStart,
                line2: fmtNum(p.year),
                fullLabel: '$shortStart (${fmtNum(p.year)})',
                expected: p.expected,
                actual: p.actual,
              );
            }(),
          HabitAdherencePeriodMode.monthly => () {
              final mName = useJalali
                  ? persianMonthName(p.monthOrUnit, latinFallback: !fa)
                  : DateFormat.MMM(locale).format(DateTime(p.year, p.monthOrUnit));
              final yrStr = fmtNum(p.year);
              return _Bar(
                line1: mName,
                line2: yrStr,
                fullLabel: '$mName $yrStr',
                expected: p.expected,
                actual: p.actual,
              );
            }(),
          HabitAdherencePeriodMode.seasonal => () {
              final sName = strings.seasons[p.monthOrUnit.clamp(0, 3)];
              final yrStr = fmtNum(p.year);
              return _Bar(
                line1: sName,
                line2: yrStr,
                fullLabel: '$sName $yrStr',
                expected: p.expected,
                actual: p.actual,
              );
            }(),
          HabitAdherencePeriodMode.yearly => () {
              final yrStr = fmtNum(p.year);
              return _Bar(
                line1: yrStr,
                fullLabel: yrStr,
                expected: p.expected,
                actual: p.actual,
              );
            }(),
        },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = _InsightStrings.of(widget.localeName);
    final locale = Localizations.localeOf(context).toString();
    final useJalali = isJalaliEnabled(widget.localeName ?? locale);
    final fa = isPersianLocale(widget.localeName ?? locale);
    String fmtNum(Object v) => fa ? toPersianDigits(v) : '$v';

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final bars = _buildBars(
      strings,
      locale,
      useJalali: useJalali,
      fa: fa,
      fmtNum: fmtNum,
    );
    final selected = (_selected != null && _selected! < bars.length)
        ? bars[_selected!]
        : null;
    final lineColor = scheme.outlineVariant.withValues(alpha: 0.45);
    final totalExpected = bars.fold<double>(0, (a, b) => a + b.expected);
    final totalActual = bars.fold<int>(0, (a, b) => a + b.actual);
    final overallPercent = totalExpected > 0
        ? (totalActual / totalExpected * 100).clamp(0.0, 100.0)
        : null;

    Widget barWidget(int index, _Bar bar) {
      final percent = bar.percent;
      final fill = percent == null
          ? 0.0
          : (percent.clamp(0.0, 100.0) / 100).toDouble();
      final barColor = percent == null ? scheme.outlineVariant : _colorByPercent(percent);
      final isSelected = _selected == index;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _selected = isSelected ? null : index),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: _topPercentHeight,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      percent == null ? '—' : '${fmtNum(percent.round())}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: percent == null
                            ? scheme.onSurfaceVariant
                            : barColor,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: _chartHeight,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: percent == null
                        ? 0.02
                        : fill.clamp(0.04, 1.0).toDouble(),
                    widthFactor: 0.56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                        border: isSelected
                            ? Border.all(color: scheme.onSurface, width: 1.8)
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: _bottomLabelHeight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        bar.line1,
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: isSelected ? FontWeight.bold : null,
                          height: 1.1,
                        ),
                      ),
                    ),
                    if (bar.line2 != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          bar.line2!,
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 8.5,
                            color: scheme.onSurfaceVariant,
                            height: 1.05,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget axisLabel(String text, double fraction) => Positioned(
      bottom: _chartHeight * fraction - 7,
      left: 0,
      right: 0,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 9,
        ),
      ),
    );

    Widget gridLine(double fraction) => Positioned(
      bottom: _chartHeight * fraction,
      left: 0,
      right: 0,
      child: Divider(height: 1, thickness: 1, color: lineColor),
    );

    final modes = [
      (HabitAdherencePeriodMode.weekly, strings.weekly),
      (HabitAdherencePeriodMode.monthly, strings.monthly),
      (HabitAdherencePeriodMode.seasonal, strings.seasonal),
      (HabitAdherencePeriodMode.yearly, strings.yearly),
    ];

    return HabitDetailTileList(
      title: HabitDetailChartTitle(title: strings.adherenceTitle),
      contentChildren: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final entry in modes)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(entry.$2),
                  selected: _mode == entry.$1,
                  onSelected: (_) => setState(() {
                    _mode = entry.$1;
                    _adherenceModeStore['${widget.habit.uuid}'] = _mode;
                    _selected = null;
                  }),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                overallPercent == null
                    ? '—'
                    : '${fmtNum(overallPercent.toStringAsFixed(0))}%',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: overallPercent == null
                      ? null
                      : _colorByPercent(overallPercent),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(strings.overall, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ),
        SizedBox(
          height: _topPercentHeight + _chartHeight + 3 + _bottomLabelHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: _topPercentHeight),
                child: SizedBox(
                  width: 30,
                  height: _chartHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      axisLabel('${fmtNum(100)}%', 1),
                      axisLabel('${fmtNum(50)}%', 0.5),
                      axisLabel(fmtNum(0), 0),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final perPage = switch (_mode) {
                      HabitAdherencePeriodMode.weekly => 6,
                      HabitAdherencePeriodMode.monthly => 6,
                      HabitAdherencePeriodMode.seasonal => 4,
                      HabitAdherencePeriodMode.yearly => 4,
                    };
                    final barWidth = constraints.maxWidth / perPage;
                    return Stack(
                      children: [
                        Positioned(
                          top: _topPercentHeight,
                          left: 0,
                          right: 0,
                          height: _chartHeight,
                          child: Stack(
                            children: [
                              gridLine(0),
                              gridLine(0.5),
                              gridLine(1),
                            ],
                          ),
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < bars.length; i++)
                                SizedBox(
                                  width: barWidth,
                                  child: Row(children: [barWidget(i, bars[i])]),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: selected == null
              ? Text(
                  strings.tapHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : _buildInfo(strings, theme, selected, fmtNum),
        ),
      ],
    );
  }

  Widget _buildInfo(
    _InsightStrings strings,
    ThemeData theme,
    _Bar bar,
    String Function(Object) fmtNum,
  ) {
    final percent = bar.percent;
    String number(double v) =>
        v == v.roundToDouble() ? fmtNum(v.toInt()) : fmtNum(v.toStringAsFixed(1));
    if (percent == null) {
      return Text(
        '${bar.fullLabel}: ${strings.notTracked}',
        style: theme.textTheme.bodyMedium,
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(
          bar.fullLabel,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          '${strings.expected}: ${number(bar.expected)}',
          style: theme.textTheme.bodySmall,
        ),
        Text(
          '${strings.actual}: ${fmtNum(bar.actual)}',
          style: theme.textTheme.bodySmall,
        ),
        Text(
          '${strings.percent}: ${fmtNum(percent.toStringAsFixed(0))}%',
          style: theme.textTheme.bodySmall?.copyWith(
            color: _colorByPercent(percent),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

/// Weekdays ranked by expected average, using Green (`#4CAF50`) for top
/// days, Yellow (`#FFC107`), and Red (`#F44336`) without clipping, followed by
/// a "whole week" total row.
///
/// The range menu has four modes: recent day ranges, a month of the year pooled
/// across all years, a season pooled across all years, and a single year.
class HabitDetailWeekdayTile extends StatefulWidget {
  final HabitSummaryData habit;
  final HabitDate today;
  final String? localeName;
  final HabitColor? habitColor;
  final bool? isQuantitative;
  final String? dailyGoalUnit;

  const HabitDetailWeekdayTile({
    super.key,
    required this.habit,
    required this.today,
    this.localeName,
    this.habitColor,
    this.isQuantitative,
    this.dailyGoalUnit,
  });

  @override
  State<HabitDetailWeekdayTile> createState() => _HabitDetailWeekdayTileState();
}

class _HabitDetailWeekdayTileState extends State<HabitDetailWeekdayTile> {
  // null means the whole period.
  static const _recentRanges = <int?>[30, 45, 60, 90, 120, 365, null];

  late HabitWeekdayRange _range =
      _weekdayRangeStore['${widget.habit.uuid}'] ??
      const HabitWeekdayRange.recent();

  void _setRange(HabitWeekdayRange range) {
    setState(() {
      _range = range;
      _weekdayRangeStore['${widget.habit.uuid}'] = range;
    });
  }

  /// Default selection when the user switches to [kind] from the menu.
  HabitWeekdayRange _defaultFor(HabitWeekdayRangeKind kind, StatsCalendar cal) =>
      switch (kind) {
        HabitWeekdayRangeKind.recent => const HabitWeekdayRange.recent(),
        HabitWeekdayRangeKind.month => HabitWeekdayRange.month(
          cal.monthOf(widget.today),
        ),
        HabitWeekdayRangeKind.season => HabitWeekdayRange.season(
          cal.seasonOf(widget.today),
        ),
        HabitWeekdayRangeKind.year => HabitWeekdayRange.year(
          cal.yearOf(widget.today),
        ),
      };

  @override
  Widget build(BuildContext context) {
    final strings = _InsightStrings.of(widget.localeName);
    final locale = Localizations.localeOf(context).toString();
    final fa = isPersianLocale(widget.localeName ?? locale);
    final useJalali = isJalaliEnabled(widget.localeName ?? locale);
    final calendar = StatsCalendar(useJalali);
    String fmtNum(Object v) => fa ? toPersianDigits(v) : '$v';

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final unit = widget.dailyGoalUnit?.trim() ?? '';
    final hasUnit = unit.isNotEmpty;

    final counts = calculateHabitWeekdayCounts(
      habit: widget.habit,
      today: widget.today,
      range: _range,
      useJalali: useJalali,
      isQuantitative: widget.isQuantitative,
    );
    final weekTotal = calculateHabitWeekTotal(counts);
    final maxAverage = counts.isNotEmpty ? counts.first.average : 0.0;

    String weekdayName(int weekday) {
      if (fa) return persianWeekdayFullByIndex(weekday);
      // 2024-01-01 was a Monday, so day N of January 2024 has weekday N.
      return DateFormat.EEEE(locale).format(DateTime(2024, 1, weekday));
    }

    String monthName(int month) => useJalali
        ? persianMonthName(month, latinFallback: !fa)
        : DateFormat.MMM(locale).format(DateTime(2024, month, 1));

    const gold = Color(0xFFFFB300);
    const silver = Color(0xFF9E9E9E);
    const bronze = Color(0xFFB87333);

    Widget? medal(int index) => switch (index) {
      0 => const Icon(Icons.emoji_events, size: 17, color: gold),
      1 => const Icon(Icons.emoji_events, size: 17, color: silver),
      2 => const Icon(Icons.emoji_events, size: 17, color: bronze),
      3 => const Icon(Icons.workspace_premium, size: 17, color: _insightGreen),
      _ => null,
    };

    String fmtVal(double v) => v == v.roundToDouble()
        ? fmtNum(v.toInt())
        : fmtNum(v.toStringAsFixed(1));

    Widget row({
      required Widget? leading,
      required String label,
      required double fill,
      required Color color,
      required HabitWeekdayCount item,
      bool bold = false,
    }) {
      final totalText = hasUnit
          ? '${fmtVal(item.totalValue)} $unit'
          : fmtVal(item.totalValue);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          children: [
            SizedBox(width: 22, child: leading),
            SizedBox(
              width: 72,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: bold ? FontWeight.bold : null,
                ),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: fill.clamp(0.0, 1.0),
                  minHeight: 10,
                  color: color,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: hasUnit ? 132 : 104,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  '$totalText (${strings.average} ${fmtVal(item.average)})',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: bold ? FontWeight.bold : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget weekdayRow(int index, HabitWeekdayCount item) {
      final color = index < 2
          ? _insightGreen
          : (index < 5 ? _insightYellow : _insightRed);
      return row(
        leading: medal(index),
        label: weekdayName(item.weekday),
        fill: maxAverage <= 0 ? 0.0 : item.average / maxAverage,
        color: color,
        item: item,
        bold: index == 0,
      );
    }

    Widget modeMenu() => PopupMenuButton<HabitWeekdayRangeKind>(
      icon: Padding(
        padding: const EdgeInsets.only(left: 12.0),
        child: Row(
          children: [
            Text(strings.weekdayModes[_range.kind.index]),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
      padding: EdgeInsets.zero,
      initialValue: _range.kind,
      onSelected: (kind) {
        if (kind != _range.kind) _setRange(_defaultFor(kind, calendar));
      },
      itemBuilder: (context) => [
        for (final kind in HabitWeekdayRangeKind.values)
          CheckedPopupMenuItem<HabitWeekdayRangeKind>(
            padding: const EdgeInsets.symmetric(horizontal: 1.0),
            checked: _range.kind == kind,
            value: kind,
            child: Text(strings.weekdayModes[kind.index]),
          ),
      ],
    );

    Widget chip(String label, HabitWeekdayRange range) => ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label),
      selected: _range == range,
      onSelected: (_) => _setRange(range),
    );

    final startYear = calendar.yearOf(widget.habit.startDate);
    final endYear = calendar.yearOf(widget.today);
    final List<Widget> chips = switch (_range.kind) {
      HabitWeekdayRangeKind.recent => [
        for (var i = 0; i < _recentRanges.length; i++)
          chip(strings.ranges[i], HabitWeekdayRange.recent(_recentRanges[i])),
      ],
      HabitWeekdayRangeKind.month => [
        for (var m = 1; m <= 12; m++) chip(monthName(m), HabitWeekdayRange.month(m)),
      ],
      HabitWeekdayRangeKind.season => [
        for (var q = 0; q < 4; q++) chip(strings.seasons[q], HabitWeekdayRange.season(q)),
      ],
      HabitWeekdayRangeKind.year => [
        for (var y = startYear; y <= endYear; y++)
          chip(fmtNum(y), HabitWeekdayRange.year(y)),
      ],
    };

    final hint = switch (_range.kind) {
      HabitWeekdayRangeKind.month => strings.pooledMonthHint,
      HabitWeekdayRangeKind.season => strings.pooledSeasonHint,
      _ => null,
    };

    return HabitDetailTileList(
      title: HabitDetailChartTitle(
        title: hasUnit ? '${strings.weekdayTitle} ($unit)' : strings.weekdayTitle,
        rightChild: modeMenu(),
      ),
      contentChildren: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(spacing: 6, runSpacing: 4, children: chips),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              hint,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        for (var i = 0; i < counts.length; i++) weekdayRow(i, counts[i]),
        const Divider(height: 12),
        row(
          leading: const Icon(Icons.date_range, size: 17),
          label: strings.wholeWeek,
          fill: maxAverage <= 0 ? 0.0 : weekTotal.average / maxAverage,
          color: scheme.primary,
          item: weekTotal,
          bold: true,
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _InsightStrings {
  final String targetTitle;
  final String targetDay;
  final String targetWeek;
  final String targetMonth;
  final String targetSeason;
  final String targetYear;
  final String targetAllTime;
  final String loggedDaysSuffix;
  final String adherenceTitle;
  final String weekly;
  final String monthly;
  final String seasonal;
  final String yearly;
  final String expected;
  final String actual;
  final String percent;
  final String overall;
  final String notTracked;
  final String tapHint;
  final List<String> seasons;
  final String weekdayTitle;
  final List<String> ranges;
  final String average;
  final List<String> weekdayModes;
  final String wholeWeek;
  final String pooledMonthHint;
  final String pooledSeasonHint;

  const _InsightStrings({
    required this.targetTitle,
    required this.targetDay,
    required this.targetWeek,
    required this.targetMonth,
    required this.targetSeason,
    required this.targetYear,
    required this.targetAllTime,
    required this.loggedDaysSuffix,
    required this.adherenceTitle,
    required this.weekly,
    required this.monthly,
    required this.seasonal,
    required this.yearly,
    required this.expected,
    required this.actual,
    required this.percent,
    required this.overall,
    required this.notTracked,
    required this.tapHint,
    required this.seasons,
    required this.weekdayTitle,
    required this.ranges,
    required this.average,
    required this.weekdayModes,
    required this.wholeWeek,
    required this.pooledMonthHint,
    required this.pooledSeasonHint,
  });

  static const _fa = _InsightStrings(
    targetTitle: 'اهداف دوره',
    targetDay: 'امروز',
    targetWeek: 'این هفته',
    targetMonth: 'این ماه',
    targetSeason: 'این فصل',
    targetYear: 'امسال',
    targetAllTime: 'تمام دوره',
    loggedDaysSuffix: 'روز ثبت‌شده',
    adherenceTitle: 'درصد پایبندی و انضباط شخصی',
    weekly: 'هفتگی',
    monthly: 'ماهانه',
    seasonal: 'فصلی',
    yearly: 'سالانه',
    expected: 'هدف مورد انتظار',
    actual: 'انجام‌شده',
    percent: 'پایبندی',
    overall: 'پایبندی از شروع عادت',
    notTracked: 'عادت هنوز شروع نشده بود',
    tapHint: 'برای دیدن جزئیات روی یک ستون بزنید',
    seasons: ['بهار', 'تابستان', 'پاییز', 'زمستان'],
    weekdayTitle: 'بهترین روزهای هفته',
    ranges: ['۳۰ روز', '۴۵ روز', '۶۰ روز', '۹۰ روز', '۱۲۰ روز', 'یک سال', 'کل دوره'],
    average: 'میانگین',
    weekdayModes: ['بازه‌های اخیر', 'ماه‌های سال', 'فصل‌ها', 'سال‌ها'],
    wholeWeek: 'کل هفته',
    pooledMonthHint: 'میانگین این ماه در همهٔ سال‌ها با هم',
    pooledSeasonHint: 'میانگین این فصل در همهٔ سال‌ها با هم',
  );

  static const _en = _InsightStrings(
    targetTitle: 'Targets',
    targetDay: 'Today',
    targetWeek: 'This week',
    targetMonth: 'This month',
    targetSeason: 'This season',
    targetYear: 'This year',
    targetAllTime: 'All time',
    loggedDaysSuffix: 'days logged',
    adherenceTitle: 'Adherence',
    weekly: 'Weekly',
    monthly: 'Monthly',
    seasonal: 'Seasonal',
    yearly: 'Yearly',
    expected: 'Expected',
    actual: 'Done',
    percent: 'Adherence',
    overall: 'completion since the habit started',
    notTracked: 'Habit had not started yet',
    tapHint: 'Tap a bar for details',
    seasons: ['Spring', 'Summer', 'Autumn', 'Winter'],
    weekdayTitle: 'Best weekdays',
    ranges: ['30d', '45d', '60d', '90d', '120d', '1y', 'All'],
    average: 'avg',
    weekdayModes: ['Recent ranges', 'Months', 'Seasons', 'Years'],
    wholeWeek: 'Whole week',
    pooledMonthHint: 'Average of this month across all years',
    pooledSeasonHint: 'Average of this season across all years',
  );

  static _InsightStrings of(String? localeName) =>
      (localeName?.startsWith('fa') ?? false) ? _fa : _en;
}
