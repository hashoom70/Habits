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

import 'dart:math' as math;

import '../utils/jalali_date.dart';
import 'habit_date.dart';
import 'habit_stats_calendar.dart';
import 'habit_stats_engine.dart';
import 'habit_streak.dart';
import 'habit_summary.dart';

// The expectation helpers now live in the shared engine; they stay available
// from this library for existing callers.
export 'habit_stats_engine.dart'
    show expectedCompletions, expectedPeriodCompletions;

/// Granularity options for the Adherence bar chart in habit detail.
enum HabitAdherencePeriodMode { weekly, monthly, seasonal, yearly }

/// Period options for the Loop-style Target breakdown and Group goals.
enum HabitTargetPeriodType { day, week, month, season, year, allTime }

/// Monthly adherence point aligning each calendar month to expected vs actual
/// completions over its tracked days (days in `[habit.startDate, today]`).
final class HabitAdherenceMonth {
  /// First calendar day of the month.
  final HabitDate month;

  /// Completions expected in the eligible tracked part of the month; 0 when the
  /// habit did not exist yet or all tracked days were skipped.
  final double expected;

  /// Completions actually logged and qualified in the tracked part of the month.
  final int actual;

  const HabitAdherenceMonth({
    required this.month,
    required this.expected,
    required this.actual,
  });

  bool get isTracked => expected > 0;

  /// `actual / expected * 100`, or null when nothing was expected.
  double? get percent =>
      isTracked ? (actual / expected * 100).clamp(0.0, 100.0) : null;
}

/// Generic period adherence bar supporting week, month, independent season per
/// year, and year views.
final class HabitAdherenceBar {
  final HabitDate start;
  final HabitDate end;
  final int year;
  final int monthOrUnit; // week start month, month (1..12), season (0..3), or year
  final double expected;
  final int actual;

  const HabitAdherenceBar({
    required this.start,
    required this.end,
    required this.year,
    required this.monthOrUnit,
    required this.expected,
    required this.actual,
  });

  bool get isTracked => expected > 0;

  double? get percent =>
      isTracked ? (actual / expected * 100).clamp(0.0, 100.0) : null;
}

/// Overall & current-period summary statistics computed strictly from calendar
/// date spans (never row counts).
final class HabitSummaryStats {
  final int doneDays;
  final int skipDays;
  final int failedDays;
  final int unloggedPastDays;
  final int totalElapsedDays;
  final double? adherencePercent;
  final int weeklyDone;
  final int weeklyTarget;
  final int monthlyDone;
  final int monthlyTarget;

  /// Expected successful days over the habit's whole planned life
  /// (`startDate..endDate`, or up to today when the habit has no end date),
  /// derived from its frequency (a 21-day habit at 3/week -> 9).
  final int planExpectedDays;

  /// Length of that planned life in calendar days.
  final int planTotalDays;

  /// Whether the habit has an explicit end date.
  final bool hasEndDate;

  const HabitSummaryStats({
    required this.doneDays,
    required this.skipDays,
    required this.failedDays,
    required this.unloggedPastDays,
    required this.totalElapsedDays,
    required this.adherencePercent,
    required this.weeklyDone,
    required this.weeklyTarget,
    required this.monthlyDone,
    required this.monthlyTarget,
    this.planExpectedDays = 0,
    this.planTotalDays = 0,
    this.hasEndDate = false,
  });

  int get loggedDays => doneDays + skipDays + failedDays;
}

/// Target breakdown for a single period (Day, Week, Month, Season, Year, All).
final class HabitTargetProgress {
  final HabitTargetPeriodType period;
  final HabitDate start;
  final HabitDate end;
  final int year;
  final int? seasonIndex; // 0=Spring .. 3=Winter (Jalali)
  final double actual;
  final double expected;
  final int doneDays;
  final int skipDays;
  final bool isQuantitative;

  const HabitTargetProgress({
    required this.period,
    required this.start,
    required this.end,
    required this.year,
    this.seasonIndex,
    required this.actual,
    required this.expected,
    required this.doneDays,
    required this.skipDays,
    required this.isQuantitative,
  });

  double get percent {
    if (expected <= 0) return actual > 0 ? 100.0 : 0.0;
    return (actual / expected * 100).clamp(0.0, 100.0);
  }
}

/// Aggregated goal summary across a folder/group of habits.
final class GroupGoalStats {
  final int habitCount;
  final double totalDone;
  final double totalExpected;
  final int totalSkips;
  final double? averagePercent;

  const GroupGoalStats({
    required this.habitCount,
    required this.totalDone,
    required this.totalExpected,
    required this.totalSkips,
    required this.averagePercent,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupGoalStats &&
          habitCount == other.habitCount &&
          totalDone == other.totalDone &&
          totalExpected == other.totalExpected &&
          totalSkips == other.totalSkips &&
          averagePercent == other.averagePercent;

  @override
  int get hashCode => Object.hash(
    habitCount,
    totalDone,
    totalExpected,
    totalSkips,
    averagePercent,
  );
}

/// Returns the Jalali season index (`0=بهار, 1=تابستان, 2=پاییز, 3=زمستان`) for
/// Jalali month `1..12`.
int jalaliSeasonForMonth(int jm) => switch (jm) {
  1 || 2 || 3 => 0,
  4 || 5 || 6 => 1,
  7 || 8 || 9 => 2,
  _ => 3,
};

/// Returns the inclusive `[start, end]` calendar bounds of Jalali season
/// `seasonIndex` (`0..3`) in Jalali year [jy].
({HabitDate start, HabitDate end}) jalaliSeasonBounds(int jy, int seasonIndex) {
  final firstMonth = seasonIndex * 3 + 1;
  final lastMonth = firstMonth + 2;
  final start = HabitDate.dateTime(fromJalali(jy, firstMonth, 1, utc: true));
  final end = HabitDate.dateTime(
    fromJalali(jy, lastMonth, jalaliMonthLength(jy, lastMonth), utc: true),
  );
  return (start: start, end: end);
}

/// Returns the Gregorian meteorological-aligned season (`0..3`) and bounds for
/// non-Jalali locales.
int _gregorianSeasonForMonth(int m) => switch (m) {
  3 || 4 || 5 => 0,
  6 || 7 || 8 => 1,
  9 || 10 || 11 => 2,
  _ => 3,
};

({int year, int season}) _gregorianSeasonKey(HabitDate date) {
  final season = _gregorianSeasonForMonth(date.month);
  final year = date.month == 12 ? date.year + 1 : date.year;
  return (year: year, season: season);
}

({HabitDate start, HabitDate end}) _gregorianSeasonBounds(int year, int season) {
  return switch (season) {
    0 => (start: HabitDate(year, 3, 1), end: HabitDate(year, 5, 31)),
    1 => (start: HabitDate(year, 6, 1), end: HabitDate(year, 8, 31)),
    2 => (start: HabitDate(year, 9, 1), end: HabitDate(year, 11, 30)),
    _ => (
      start: HabitDate(year - 1, 12, 1),
      end: HabitDate(year, 3, 1).subtractDays(1),
    ),
  };
}

/// Adherence for the [months] calendar months ending with the month of
/// [today], oldest first.
List<HabitAdherenceMonth> calculateHabitAdherence({
  required HabitSummaryData habit,
  required HabitDate today,
  int months = 12,
  bool useJalali = false,
}) {
  final engine = HabitStatsEngine(
    habit: habit,
    today: today,
    isQuantitative: false,
    useJalali: useJalali,
  );
  final calendar = engine.calendar;
  final currentFirst = calendar.monthStartOf(today);
  final result = <HabitAdherenceMonth>[];
  for (var i = months - 1; i >= 0; i--) {
    final first = calendar.addMonths(currentFirst, -i);
    final last = calendar.monthEndOf(first);
    final span = engine.span(
      first,
      last,
      fixedMonthLength: calendar.monthLength(
        calendar.yearOf(first),
        calendar.monthOf(first),
      ),
    );
    result.add(
      HabitAdherenceMonth(
        month: first,
        expected: span.expected,
        actual: span.doneDays,
      ),
    );
  }
  return result;
}

/// Computes adherence bars from `habit.startDate` through [today] for [mode],
/// oldest first:
/// - `weekly`: every calendar week from start week to today's week
/// - `monthly`: every calendar month from start month to today's month
/// - `seasonal`: every independent season per year (`1404 بهار`, `1404 تابستان`, ...)
///   without ever merging seasons of different years
/// - `yearly`: every independent year from start year to today's year
List<HabitAdherenceBar> calculateHabitAdherencePeriods({
  required HabitSummaryData habit,
  required HabitDate today,
  required HabitAdherencePeriodMode mode,
  int firstDay = DateTime.saturday,
  bool useJalali = false,
}) {
  if (habit.startDate > today) return const [];

  final engine = HabitStatsEngine(
    habit: habit,
    today: today,
    isQuantitative: false,
    useJalali: useJalali,
  );
  final calendar = engine.calendar;

  HabitAdherenceBar buildBar({
    required HabitDate start,
    required HabitDate end,
    required int year,
    required int monthOrUnit,
    int? fixedMonthLength,
  }) {
    final span = engine.span(
      start,
      end,
      fixedMonthLength: fixedMonthLength,
    );
    return HabitAdherenceBar(
      start: start,
      end: end,
      year: year,
      monthOrUnit: monthOrUnit,
      expected: span.expected,
      actual: span.doneDays,
    );
  }

  final bars = <HabitAdherenceBar>[];
  switch (mode) {
    case HabitAdherencePeriodMode.weekly:
      final firstWeek = habit.startDate.getFirstDayOfWeekWithStartDay(firstDay);
      final currentWeek = today.getFirstDayOfWeekWithStartDay(firstDay);
      for (
        var w = firstWeek;
        w <= currentWeek;
        w = w.addDays(DateTime.daysPerWeek)
      ) {
        final end = w.addDays(DateTime.daysPerWeek - 1);
        final jw = useJalali ? toJalali(w) : null;
        bars.add(
          buildBar(
            start: w,
            end: end,
            year: jw?.year ?? w.year,
            monthOrUnit: jw?.month ?? w.month,
          ),
        );
      }
    case HabitAdherencePeriodMode.monthly:
      final lastMonth = calendar.monthStartOf(today);
      for (
        var start = calendar.monthStartOf(habit.startDate);
        start <= lastMonth;
        start = calendar.addMonths(start, 1)
      ) {
        final y = calendar.yearOf(start);
        final m = calendar.monthOf(start);
        bars.add(
          buildBar(
            start: start,
            end: calendar.monthEndOf(start),
            year: y,
            monthOrUnit: m,
            fixedMonthLength: calendar.monthLength(y, m),
          ),
        );
      }
    case HabitAdherencePeriodMode.seasonal:
      if (useJalali) {
        final jStart = toJalali(habit.startDate);
        final jToday = toJalali(today);
        var jy = jStart.year;
        var s = jalaliSeasonForMonth(jStart.month);
        final endSeason = jalaliSeasonForMonth(jToday.month);
        while (jy * 4 + s <= jToday.year * 4 + endSeason) {
          final bounds = jalaliSeasonBounds(jy, s);
          bars.add(
            buildBar(
              start: bounds.start,
              end: bounds.end,
              year: jy,
              monthOrUnit: s,
            ),
          );
          s += 1;
          if (s > 3) {
            s = 0;
            jy += 1;
          }
        }
      } else {
        final startKey = _gregorianSeasonKey(habit.startDate);
        final endKey = _gregorianSeasonKey(today);
        var y = startKey.year;
        var s = startKey.season;
        while (y * 4 + s <= endKey.year * 4 + endKey.season) {
          final bounds = _gregorianSeasonBounds(y, s);
          bars.add(
            buildBar(
              start: bounds.start,
              end: bounds.end,
              year: y,
              monthOrUnit: s,
            ),
          );
          s += 1;
          if (s > 3) {
            s = 0;
            y += 1;
          }
        }
      }
    case HabitAdherencePeriodMode.yearly:
      final startYear = calendar.yearOf(habit.startDate);
      final endYear = calendar.yearOf(today);
      for (var y = startYear; y <= endYear; y++) {
        final start = calendar.monthStart(y, 1);
        bars.add(
          buildBar(
            start: start,
            end: calendar.yearEndOf(start),
            year: y,
            monthOrUnit: y,
          ),
        );
      }
  }
  return bars;
}

/// Computes consistent date-span summary statistics for [habit] through [today].
HabitSummaryStats calculateHabitSummaryStats({
  required HabitSummaryData habit,
  required HabitDate today,
  int firstDay = DateTime.saturday,
  bool useJalali = false,
}) {
  if (habit.startDate > today) {
    return const HabitSummaryStats(
      doneDays: 0,
      skipDays: 0,
      failedDays: 0,
      unloggedPastDays: 0,
      totalElapsedDays: 0,
      adherencePercent: null,
      weeklyDone: 0,
      weeklyTarget: 0,
      monthlyDone: 0,
      monthlyTarget: 0,
    );
  }

  final engine = HabitStatsEngine(
    habit: habit,
    today: today,
    isQuantitative: false,
    useJalali: useJalali,
  );
  final calendar = engine.calendar;

  final overall = engine.span(habit.startDate, today);
  final adherencePercent = overall.expected > 0
      ? (overall.doneDays / overall.expected * 100).clamp(0.0, 100.0)
      : null;

  // Current week (elapsed up to today).
  final weekStart = today.getFirstDayOfWeekWithStartDay(firstDay);
  final week = engine.span(weekStart, today, singleWeek: true);

  // Current month (Jalali or Gregorian, elapsed up to today).
  final monthFirst = calendar.monthStartOf(today);
  final month = engine.span(
    monthFirst,
    today,
    singleMonth: true,
    fixedMonthLength: calendar.monthLength(
      calendar.yearOf(today),
      calendar.monthOf(today),
    ),
  );

  // Whole planned life of the habit.
  final hasEndDate = habit.targetDays > 0;
  final planEnd = hasEndDate
      ? habit.startDate.addDays(habit.targetDays - 1)
      : today;
  final planTotalDays = planEnd.epochDay - habit.startDate.epochDay + 1;

  return HabitSummaryStats(
    doneDays: overall.doneDays,
    skipDays: overall.skippedDays,
    failedDays: overall.failedDays,
    unloggedPastDays: overall.unloggedDays,
    totalElapsedDays: overall.totalDays,
    adherencePercent: adherencePercent,
    weeklyDone: week.doneDays,
    weeklyTarget: week.expected.round(),
    monthlyDone: month.doneDays,
    monthlyTarget: month.expected.round(),
    planExpectedDays: engine.expectedForWholePlan(planEnd).round(),
    planTotalDays: planTotalDays,
    hasEndDate: hasEndDate,
  );
}

/// Computes Loop-style Target progress entries for:
/// Day, Week, Month, Season (independent Jalali season of current year), Year,
/// and All Time, with skip-adjusted targets and `doneDays` ("چند روز ثبت کردم").
List<HabitTargetProgress> calculateHabitTargets({
  required HabitSummaryData habit,
  required HabitDate today,
  int firstDay = DateTime.saturday,
  bool useJalali = true,
  bool? isQuantitative,
}) {
  final engine = HabitStatsEngine(
    habit: habit,
    today: today,
    isQuantitative: isQuantitative,
    useJalali: useJalali,
  );
  final quant = engine.isQuantitative;
  final calendar = engine.calendar;

  // Period bounds (inclusive).
  final weekStart = today.getFirstDayOfWeekWithStartDay(firstDay);
  final weekEnd = weekStart.addDays(DateTime.daysPerWeek - 1);

  final monthStart = calendar.monthStartOf(today);
  final monthEnd = calendar.monthEndOf(today);
  final monthLen = calendar.monthLength(
    calendar.yearOf(today),
    calendar.monthOf(today),
  );

  final int seasonIdx;
  final int seasonYear;
  final ({HabitDate start, HabitDate end}) seasonBounds;
  if (useJalali) {
    final jToday = toJalali(today);
    seasonIdx = jalaliSeasonForMonth(jToday.month);
    seasonYear = jToday.year;
    seasonBounds = jalaliSeasonBounds(jToday.year, seasonIdx);
  } else {
    final gSeason = _gregorianSeasonKey(today);
    seasonIdx = gSeason.season;
    seasonYear = gSeason.year;
    seasonBounds = _gregorianSeasonBounds(gSeason.year, gSeason.season);
  }

  final int yearValue = calendar.yearOf(today);
  final HabitDate yearStart = calendar.yearStartOf(today);
  final HabitDate yearEnd = calendar.yearEndOf(today);

  HabitTargetProgress buildTarget(
    HabitTargetPeriodType period,
    HabitDate rawStart,
    HabitDate rawEnd, {
    required int year,
    int? seasonIndex,
    int? fixedMonthLength,
    bool forceSingleMonthTarget = false,
    bool forceSingleWeekTarget = false,
  }) {
    final span = engine.span(
      rawStart,
      rawEnd,
      expectedTo: rawEnd,
      fixedMonthLength: fixedMonthLength,
      singleWeek: forceSingleWeekTarget,
      singleMonth: forceSingleMonthTarget,
    );
    if (span.periodDays <= 0) {
      return HabitTargetProgress(
        period: period,
        start: rawStart,
        end: rawEnd,
        year: year,
        seasonIndex: seasonIndex,
        actual: 0,
        expected: 0,
        doneDays: 0,
        skipDays: 0,
        isQuantitative: quant,
      );
    }

    final double expectedUnits =
        period == HabitTargetPeriodType.day
        ? ((today >= habit.startDate && span.skippedDays == 0) ? 1.0 : 0.0)
        : span.expected;
    final expectedValue = quant ? expectedUnits * habit.dailyGoal : expectedUnits;

    return HabitTargetProgress(
      period: period,
      start: rawStart,
      end: rawEnd,
      year: year,
      seasonIndex: seasonIndex,
      actual: span.totalValue,
      expected: expectedValue,
      doneDays: span.activeDays,
      skipDays: span.skippedDays,
      isQuantitative: quant,
    );
  }

  return [
    buildTarget(
      HabitTargetPeriodType.day,
      today,
      today,
      year: yearValue,
    ),
    buildTarget(
      HabitTargetPeriodType.week,
      weekStart,
      weekEnd,
      year: yearValue,
      forceSingleWeekTarget: true,
    ),
    buildTarget(
      HabitTargetPeriodType.month,
      monthStart,
      monthEnd,
      year: yearValue,
      fixedMonthLength: monthLen,
      forceSingleMonthTarget: true,
    ),
    buildTarget(
      HabitTargetPeriodType.season,
      seasonBounds.start,
      seasonBounds.end,
      year: seasonYear,
      seasonIndex: seasonIdx,
    ),
    buildTarget(
      HabitTargetPeriodType.year,
      yearStart,
      yearEnd,
      year: yearValue,
    ),
    buildTarget(
      HabitTargetPeriodType.allTime,
      habit.startDate,
      today,
      year: yearValue,
    ),
  ];
}

/// Computes aggregate goal stats for a group/folder of active habits over [period].
GroupGoalStats calculateGroupGoalStats({
  required Iterable<HabitSummaryData> habits,
  required HabitDate today,
  int firstDay = DateTime.saturday,
  bool useJalali = true,
  HabitTargetPeriodType period = HabitTargetPeriodType.month,
}) {
  final habitList = habits.where((h) => h.isActived).toList();
  if (habitList.isEmpty) {
    return const GroupGoalStats(
      habitCount: 0,
      totalDone: 0,
      totalExpected: 0,
      totalSkips: 0,
      averagePercent: null,
    );
  }

  var totalDone = 0.0;
  var totalExpected = 0.0;
  var totalSkips = 0;

  for (final habit in habitList) {
    final targets = calculateHabitTargets(
      habit: habit,
      today: today,
      firstDay: firstDay,
      useJalali: useJalali,
      isQuantitative: false, // Normalize folder aggregation to completions/days.
    );
    final match = targets.firstWhere((t) => t.period == period);
    totalDone += match.actual;
    totalExpected += match.expected;
    totalSkips += match.skipDays;
  }

  final averagePercent = totalExpected > 0
      ? (totalDone / totalExpected * 100).clamp(0.0, 100.0)
      : null;

  return GroupGoalStats(
    habitCount: habitList.length,
    totalDone: totalDone,
    totalExpected: totalExpected,
    totalSkips: totalSkips,
    averagePercent: averagePercent,
  );
}

/// Number of completions and skip-adjusted expected average on one weekday.
final class HabitWeekdayCount {
  /// [DateTime.monday] .. [DateTime.sunday].
  final int weekday;
  final int count;
  final double totalValue;
  final int expectedDays;
  final double average;

  const HabitWeekdayCount({
    required this.weekday,
    required this.count,
    double? totalValue,
    this.expectedDays = 0,
    double? average,
  }) : totalValue = totalValue ?? 0,
       average = average ?? (expectedDays > 0 ? (totalValue ?? 0) / expectedDays : 0);
}

/// Which days a weekday breakdown covers.
enum HabitWeekdayRangeKind { recent, month, season, year }

/// Selection of days for [calculateHabitWeekdayCounts]:
/// - `recent`: the last N days (all time when N is null);
/// - `month`: one calendar month (`1..12`) pooled across every year, e.g.
///   Farvardin 1403 + 1404 + 1405;
/// - `season`: one season (`0=spring .. 3=winter`) pooled across every year;
/// - `year`: a single calendar year.
final class HabitWeekdayRange {
  final HabitWeekdayRangeKind kind;
  final int? value;

  const HabitWeekdayRange.recent([int? days])
    : kind = HabitWeekdayRangeKind.recent,
      value = days;

  const HabitWeekdayRange.month(int month)
    : kind = HabitWeekdayRangeKind.month,
      value = month;

  const HabitWeekdayRange.season(int season)
    : kind = HabitWeekdayRangeKind.season,
      value = season;

  const HabitWeekdayRange.year(int year)
    : kind = HabitWeekdayRangeKind.year,
      value = year;

  bool contains(HabitDate d, StatsCalendar calendar) => switch (kind) {
    HabitWeekdayRangeKind.recent => true,
    HabitWeekdayRangeKind.month => calendar.monthOf(d) == value,
    HabitWeekdayRangeKind.season => calendar.seasonOf(d) == value,
    HabitWeekdayRangeKind.year => calendar.yearOf(d) == value,
  };

  @override
  bool operator ==(Object other) =>
      other is HabitWeekdayRange && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);
}

/// Completions and expected averages per weekday for [range] (or the last
/// [days] days; all time when both are null), ranked best-average first. Equal
/// averages keep larger total first, then Monday-to-Sunday order.
///
/// Rules (all day classification comes from [HabitStatsEngine]):
/// - Expected days per weekday = calendar occurrences of that weekday minus
///   explicitly skipped occurrences of that weekday.
/// - Quantitative habits (`dailyGoal != 1` or `[isQuantitative] == true`) sum
///   ALL logged `done` values (including partial values < goal and zero) and
///   divide by `expectedDays` (e.g. `9 + 4 + 13 + 0 = 26 / 4 = 6.5`).
/// - Boolean / negative habits count qualified completions and divide by
///   `expectedDays`.
List<HabitWeekdayCount> calculateHabitWeekdayCounts({
  required HabitSummaryData habit,
  required HabitDate today,
  int? days,
  HabitWeekdayRange? range,
  bool useJalali = false,
  bool? isQuantitative,
}) {
  if (habit.startDate > today) {
    return [
      for (var i = 0; i < DateTime.daysPerWeek; i++)
        HabitWeekdayCount(weekday: i + 1, count: 0, totalValue: 0, expectedDays: 0),
    ];
  }
  final engine = HabitStatsEngine(
    habit: habit,
    today: today,
    isQuantitative: isQuantitative,
    useJalali: useJalali,
  );
  final quantitative = engine.isQuantitative;
  final recentDays = (range != null && range.kind == HabitWeekdayRangeKind.recent)
      ? range.value
      : (range == null ? days : null);
  final rawFrom = recentDays == null
      ? habit.startDate
      : today.subtractDays(recentDays - 1);
  final from = rawFrom < habit.startDate ? habit.startDate : rawFrom;

  final occurrences = List<int>.filled(DateTime.daysPerWeek, 0);
  final skipped = List<int>.filled(DateTime.daysPerWeek, 0);
  final totals = List<double>.filled(DateTime.daysPerWeek, 0);
  final doneCounts = List<int>.filled(DateTime.daysPerWeek, 0);

  for (final day in engine.days(from, today)) {
    if (range != null && !range.contains(day.date, engine.calendar)) continue;
    final idx = day.date.weekday - 1;
    occurrences[idx] += 1;
    if (day.status == HabitDayStatus.skipped) {
      skipped[idx] += 1;
      continue;
    }
    totals[idx] += day.value;
    if (day.active) doneCounts[idx] += 1;
  }

  final result = <HabitWeekdayCount>[];
  for (var i = 0; i < DateTime.daysPerWeek; i++) {
    final expectedDays = math.max(0, occurrences[i] - skipped[i]);
    final avg = expectedDays > 0 ? totals[i] / expectedDays : 0.0;
    result.add(
      HabitWeekdayCount(
        weekday: i + 1,
        count: quantitative ? totals[i].round() : doneCounts[i],
        totalValue: totals[i],
        expectedDays: expectedDays,
        average: avg,
      ),
    );
  }

  // List.sort is not guaranteed stable: break ties explicitly.
  result.sort((a, b) {
    final byAvg = b.average.compareTo(a.average);
    if (byAvg != 0) return byAvg;
    final byTotal = b.totalValue.compareTo(a.totalValue);
    return byTotal != 0 ? byTotal : a.weekday.compareTo(b.weekday);
  });
  return result;
}

/// "Whole week" row for [calculateHabitWeekdayCounts]: the same rules summed
/// over all seven weekdays (`weekday == 0`). Its [HabitWeekdayCount.average] is
/// the per-day average of the whole week.
HabitWeekdayCount calculateHabitWeekTotal(
  Iterable<HabitWeekdayCount> weekdays,
) {
  var count = 0;
  var total = 0.0;
  var expectedDays = 0;
  for (final w in weekdays) {
    count += w.count;
    total += w.totalValue;
    expectedDays += w.expectedDays;
  }
  return HabitWeekdayCount(
    weekday: 0,
    count: count,
    totalValue: total,
    expectedDays: expectedDays,
    average: expectedDays > 0 ? total / expectedDays : 0.0,
  );
}
