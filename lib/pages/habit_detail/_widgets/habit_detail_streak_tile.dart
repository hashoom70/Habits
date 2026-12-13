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

import '../../../models/habit_color.dart';
import '../../../models/habit_date.dart';
import '../../../models/habit_insights.dart';
import '../../../models/habit_streak.dart';
import '../../../utils/jalali_date.dart';
import 'habit_detail_chart_title.dart';
import 'habit_detail_tile_list.dart';

const _streakGreenAccent = Color(0xFF4CAF50);

/// Loop-inspired streak summary card with Green accent (`#4CAF50`),
/// Jalali/Gregorian dates, dynamic days-ago badges, and top-6 horizontal
/// single-line streak bars.
class HabitDetailStreakTile extends StatelessWidget {
  final HabitStreakStats stats;
  final String? localeName;
  final HabitColor? habitColor;
  final HabitSummaryStats? summaryStats;
  final List<({HabitDate date, HabitDayStatus status})> recentDays;
  final HabitDate? today;

  const HabitDetailStreakTile({
    super.key,
    required this.stats,
    this.localeName,
    this.habitColor,
    this.summaryStats,
    this.recentDays = const [],
    this.today,
  });

  @override
  Widget build(BuildContext context) {
    const accent = _streakGreenAccent;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = _StreakStrings.of(localeName);
    final fa = isPersianLocale(localeName);
    final useJalali = isJalaliEnabled(localeName);
    final refToday = today ?? HabitDate.now();

    String fmtNum(Object n) => fa ? toPersianDigits(n) : '$n';

    final adherenceText = summaryStats?.adherencePercent == null
        ? '—'
        : '${fmtNum(summaryStats!.adherencePercent!.round())}%';

    final latestEndedDaysAgo = (stats.current == 0 && stats.latestSpan != null)
        ? (refToday.epochDay - stats.latestSpan!.end.epochDay)
        : null;

    return HabitDetailTileList(
      title: HabitDetailChartTitle(title: strings.title),
      contentChildren: [
        // Compact 3-metric KPI strip
        Row(
          children: [
            Expanded(
              child: _MetricChip(
                label: strings.current,
                value: strings.format(stats.current, stats.unit, fa: fa),
                accent: accent,
                highlighted: stats.current > 0,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MetricChip(
                label: strings.best,
                value: strings.format(stats.best, stats.unit, fa: fa),
                accent: accent,
              ),
            ),
            if (summaryStats != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _MetricChip(
                  label: strings.adherence,
                  value: adherenceText,
                  accent: accent,
                ),
              ),
            ],
          ],
        ),
        if (summaryStats != null || latestEndedDaysAgo != null) ...[
          const SizedBox(height: 6),
          _PeriodMetaRow(
            summaryStats: summaryStats,
            latestEndedDaysAgo: latestEndedDaysAgo,
            strings: strings,
            accent: accent,
            fmtNum: fmtNum,
            scheme: scheme,
            theme: theme,
          ),
        ],
        if (stats.topSpans.isNotEmpty)
          _BestStreakList(
            stats: stats,
            strings: strings,
            accent: accent,
            useJalali: useJalali,
            fa: fa,
            today: refToday,
          ),
      ],
    );
  }
}

class _MetricChip extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final bool highlighted;

  const _MetricChip({
    required this.label,
    required this.value,
    required this.accent,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.13)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: 0.45)
              : scheme.outlineVariant.withValues(alpha: 0.45),
          width: 0.9,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: highlighted ? accent : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodMetaRow extends StatelessWidget {
  final HabitSummaryStats? summaryStats;
  final int? latestEndedDaysAgo;
  final _StreakStrings strings;
  final Color accent;
  final String Function(Object) fmtNum;
  final ColorScheme scheme;
  final ThemeData theme;

  const _PeriodMetaRow({
    required this.summaryStats,
    required this.latestEndedDaysAgo,
    required this.strings,
    required this.accent,
    required this.fmtNum,
    required this.scheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final style = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    final items = <Widget>[];
    if (summaryStats != null) {
      final weekStr =
          '${strings.thisWeek}: ${fmtNum(summaryStats!.weeklyDone)}/${fmtNum(summaryStats!.weeklyTarget)}';
      final monthStr =
          '${strings.thisMonth}: ${fmtNum(summaryStats!.monthlyDone)}/${fmtNum(summaryStats!.monthlyTarget)}';
      final doneStr = '${strings.doneTotal}: ${fmtNum(summaryStats!.doneDays)}';
      items.addAll([
        Text(weekStr, style: style),
        Text('•', style: style),
        Text(monthStr, style: style),
        Text('•', style: style),
        Text(
          doneStr,
          style: style?.copyWith(color: accent, fontWeight: FontWeight.w600),
        ),
      ]);
    }

    if (latestEndedDaysAgo != null && latestEndedDaysAgo! > 0) {
      if (items.isNotEmpty) items.add(Text('•', style: style));
      items.add(
        Text(
          '${strings.lastStreakEnded}: ${fmtNum(latestEndedDaysAgo!)} ${strings.daysAgo}',
          style: style?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: items,
    );
  }
}

/// Compact longest streaks list (top 6) on a single line per bar:
/// `[start date] [short green bar] [end date (X روز قبل)]`.
class _BestStreakList extends StatelessWidget {
  final HabitStreakStats stats;
  final _StreakStrings strings;
  final Color accent;
  final bool useJalali;
  final bool fa;
  final HabitDate today;

  const _BestStreakList({
    required this.stats,
    required this.strings,
    required this.accent,
    required this.useJalali,
    required this.fa,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final dateFormat = DateFormat.yMMMd(locale);

    String fmtNum(Object n) => fa ? toPersianDigits(n) : '$n';

    String formatDate(DateTime value) {
      if (useJalali) {
        return formatJalaliNumericYmd(value, persianDigits: fa);
      }
      return dateFormat.format(DateTime(value.year, value.month, value.day));
    }

    String formatEndWithAgo(HabitDate endDate) {
      final base = formatDate(endDate);
      final diff = today.epochDay - endDate.epochDay;
      if (diff <= 0) {
        return '$base (${strings.todayLabel})';
      }
      return '$base (${fmtNum(diff)} ${strings.daysAgo})';
    }

    final visibleSpans = stats.topSpans.take(6).toList();
    final longest = visibleSpans.first.length;
    final unit = switch (stats.unit) {
      HabitStreakUnit.day => strings.dayLong,
      HabitStreakUnit.week => strings.weekLong,
      HabitStreakUnit.month => strings.monthLong,
    };
    final dateStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: 10.0,
      color: scheme.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${strings.bestList} ($unit)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          for (final span in visibleSpans)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: Row(
                children: [
                  SizedBox(
                    width: 66,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        formatDate(span.start),
                        maxLines: 1,
                        style: dateStyle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 5,
                    child: Align(
                      alignment: AlignmentDirectional.center,
                      child: FractionallySizedBox(
                        widthFactor:
                            (span.length / longest).clamp(0.24, 1.0).toDouble(),
                        child: Builder(
                          builder: (context) {
                            final t = ((span.length - 1) /
                                    (longest <= 1 ? 1 : longest - 1))
                                .clamp(0.0, 1.0)
                                .toDouble();
                            final barColor = Color.lerp(
                              accent.withValues(alpha: 0.45),
                              accent,
                              t,
                            )!;
                            final effectiveBarColor =
                                Color.alphaBlend(barColor, scheme.surface);
                            final labelColor =
                                effectiveBarColor.computeLuminance() > 0.48
                                    ? Colors.black87
                                    : Colors.white;
                            return Container(
                              height: 15,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: barColor,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                fmtNum(span.length),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.0,
                                  color: labelColor,
                                  fontWeight: FontWeight.bold,
                                  height: 1.0,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 6,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        formatEndWithAgo(span.end),
                        maxLines: 1,
                        style: dateStyle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StreakStrings {
  final String title;
  final String current;
  final String best;
  final String adherence;
  final String thisWeek;
  final String thisMonth;
  final String doneTotal;
  final String day;
  final String week;
  final String month;
  final String bestList;
  final String dayLong;
  final String weekLong;
  final String monthLong;
  final String todayLabel;
  final String daysAgo;
  final String lastStreakEnded;

  const _StreakStrings({
    required this.title,
    required this.current,
    required this.best,
    required this.adherence,
    required this.thisWeek,
    required this.thisMonth,
    required this.doneTotal,
    required this.day,
    required this.week,
    required this.month,
    required this.bestList,
    required this.dayLong,
    required this.weekLong,
    required this.monthLong,
    required this.todayLabel,
    required this.daysAgo,
    required this.lastStreakEnded,
  });

  String format(int value, HabitStreakUnit unit, {required bool fa}) {
    final v = fa ? toPersianDigits(value) : '$value';
    return switch (unit) {
      HabitStreakUnit.day => '$v $day',
      HabitStreakUnit.week => '$v $week',
      HabitStreakUnit.month => '$v $month',
    };
  }

  static const _fa = _StreakStrings(
    title: 'استمرار',
    current: 'استمرار فعلی',
    best: 'بهترین استمرار',
    adherence: 'پایبندی',
    thisWeek: 'این هفته',
    thisMonth: 'این ماه',
    doneTotal: 'روز موفق',
    day: 'روز',
    week: 'هفته',
    month: 'ماه',
    bestList: 'بهترین دوره‌های استمرار',
    dayLong: 'روزهای متوالی',
    weekLong: 'هفته‌های متوالی',
    monthLong: 'ماه‌های متوالی',
    todayLabel: 'امروز',
    daysAgo: 'روز قبل',
    lastStreakEnded: 'آخرین استمرار',
  );

  static const _en = _StreakStrings(
    title: 'Streak',
    current: 'Current',
    best: 'Best',
    adherence: 'Adherence',
    thisWeek: 'This week',
    thisMonth: 'This month',
    doneTotal: 'Done',
    day: 'd',
    week: 'wk',
    month: 'mo',
    bestList: 'Best streaks',
    dayLong: 'days',
    weekLong: 'weeks',
    monthLong: 'months',
    todayLabel: 'Today',
    daysAgo: 'days ago',
    lastStreakEnded: 'Last streak',
  );

  static _StreakStrings of(String? localeName) =>
      (localeName?.startsWith('fa') ?? false) ? _fa : _en;
}
