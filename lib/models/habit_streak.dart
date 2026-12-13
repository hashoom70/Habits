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

import 'habit_daily_record_form.dart';
import 'habit_date.dart';
import 'habit_form.dart';
import 'habit_freq.dart';
import 'habit_stats_calendar.dart';
import 'habit_summary.dart';

enum HabitStreakUnit { day, week, month }

/// Classification of a calendar day relative to a habit and reference `today`.
enum HabitDayStatus {
  /// Explicitly logged and meets daily goal.
  done,

  /// Explicitly logged but failed to meet daily goal (e.g. partial or over limit).
  failed,

  /// Explicitly skipped (neither counts as success nor breaks streak).
  skipped,

  /// No record logged yet on today or a past day (never counted as success).
  unlogged,

  /// Date in the future relative to `today` (never counted as failure).
  future,
}

/// A run of consecutive successful periods, from [start] to [end] (inclusive).
final class HabitStreakSpan {
  final HabitDate start;
  final HabitDate end;
  final int length;

  const HabitStreakSpan({
    required this.start,
    required this.end,
    required this.length,
  });
}

final class HabitStreakStats {
  final HabitStreakUnit unit;
  final int current;
  final int best;
  final HabitStreakSpan? bestSpan;

  /// The chronologically most recent streak run (even if it already ended
  /// before `today`). Useful for showing how many days have elapsed since the
  /// last streak ended when `current == 0`.
  final HabitStreakSpan? latestSpan;

  /// The longest runs, longest first (the most recent first among equals).
  final List<HabitStreakSpan> topSpans;

  const HabitStreakStats({
    required this.unit,
    required this.current,
    required this.best,
    this.bestSpan,
    this.latestSpan,
    this.topSpans = const [],
  });
}

enum _PeriodState {
  /// The period's requirement is met.
  met,

  /// Neither met nor failed: a skipped day, all-skipped period, or in-progress.
  neutral,

  /// A finished period whose requirement was not met; it ends the streak.
  missed,
}

final class _Period {
  final HabitDate start;
  final HabitDate end;
  final _PeriodState state;

  const _Period(this.start, this.end, this.state);
}

/// Whether [record] is a completed record that meets the habit's daily goal.
bool isHabitRecordQualified(HabitSummaryData habit, HabitSummaryRecord record) =>
    _isQualified(habit, record);

bool _isQualified(HabitSummaryData habit, HabitSummaryRecord record) {
  if (record.status != HabitRecordStatus.done) return false;
  final status = HabitDailyRecordForm.getImp(
    type: habit.type,
    value: record.value,
    targetValue: habit.dailyGoal,
    extraTargetValue: habit.dailyGoalExtra,
  ).complateStatus;
  return status == HabitDailyComplateStatus.goodjob ||
      status == HabitDailyComplateStatus.ok;
}

/// Classifies a single calendar [day] for [habit] relative to [today].
HabitDayStatus classifyHabitDay({
  required HabitSummaryData habit,
  required HabitDate day,
  required HabitDate today,
}) {
  if (day > today) return HabitDayStatus.future;
  final record = habit.getRecordByDate(day);
  if (record == null || record.status == HabitRecordStatus.unknown) {
    return HabitDayStatus.unlogged;
  }
  if (record.status == HabitRecordStatus.skip) {
    return HabitDayStatus.skipped;
  }
  return _isQualified(habit, record)
      ? HabitDayStatus.done
      : HabitDayStatus.failed;
}

/// Returns the last [days] days up to [today] (oldest first), clamped at
/// `habit.startDate`.
List<({HabitDate date, HabitDayStatus status})> calculateRecentHabitDays({
  required HabitSummaryData habit,
  required HabitDate today,
  int days = 14,
}) {
  if (habit.startDate > today || days <= 0) return const [];
  var from = today.subtractDays(days - 1);
  if (from < habit.startDate) from = habit.startDate;
  final result = <({HabitDate date, HabitDayStatus status})>[];
  for (var d = from; d <= today; d = d.addDays(1)) {
    result.add((
      date: d,
      status: classifyHabitDay(habit: habit, day: d, today: today),
    ));
  }
  return result;
}

/// Computes the current and best streak of [habit] up to [today].
///
/// Rules:
/// - Only real records on or before [today] count; future dates never break a
///   streak or add completions.
/// - Weekly and monthly periods subtract skipped days from expected target
///   completions (`max(0, min(freq - skipCount, eligibleDays))`), so skipping
///   days acts as neutral / pause without causing false streak breaks.
/// - A finished period in which the habit had unfulfilled expected days ends
///   the streak.
/// - The period containing [today] never breaks the streak while in progress.
HabitStreakStats calculateHabitStreak({
  required HabitSummaryData habit,
  required HabitDate today,
  required int firstDay,
  bool useJalali = false,
}) {
  final frequency = habit.frequency;
  final HabitStreakUnit unit;
  if (frequency.isDaily) {
    unit = HabitStreakUnit.day;
  } else {
    unit = switch (frequency.type) {
      HabitFrequencyType.weekly => HabitStreakUnit.week,
      HabitFrequencyType.monthly => HabitStreakUnit.month,
      HabitFrequencyType.custom ||
      HabitFrequencyType.unknown => HabitStreakUnit.day,
    };
  }

  // If the habit has not started yet relative to `today`, there are no
  // elapsed periods to evaluate.
  if (habit.startDate > today) {
    return HabitStreakStats(
      unit: unit,
      current: 0,
      best: 0,
    );
  }

  final startDay = habit.startDate;

  final periods = switch (unit) {
    HabitStreakUnit.day => _dayPeriods(habit, startDay, today),
    HabitStreakUnit.week => _weekPeriods(habit, startDay, today, firstDay),
    HabitStreakUnit.month => _monthPeriods(
      habit,
      startDay,
      today,
      useJalali: useJalali,
    ),
  };

  var run = 0;
  HabitDate? runStart;
  HabitDate? runEnd;
  var best = 0;
  HabitStreakSpan? bestSpan;
  final spans = <HabitStreakSpan>[];

  void closeRun() {
    final start = runStart;
    final end = runEnd;
    if (run > 0 && start != null && end != null) {
      spans.add(HabitStreakSpan(start: start, end: end, length: run));
    }
  }

  for (final period in periods) {
    switch (period.state) {
      case _PeriodState.met:
        run += 1;
        runStart ??= period.start;
        runEnd = period.end;
        // `>=` keeps the most recent run when several runs tie for best.
        if (run >= best) {
          best = run;
          bestSpan = HabitStreakSpan(
            start: runStart,
            end: runEnd,
            length: run,
          );
        }
      case _PeriodState.neutral:
        break;
      case _PeriodState.missed:
        closeRun();
        run = 0;
        runStart = null;
        runEnd = null;
    }
  }

  closeRun();
  final latestSpan = spans.isNotEmpty ? spans.last : null;
  // Stable sort on a list that is oldest-first: reverse first so the most
  // recent run wins ties.
  final ranked = spans.reversed.toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  return HabitStreakStats(
    unit: unit,
    current: run,
    best: best,
    bestSpan: bestSpan,
    latestSpan: latestSpan,
    topSpans: ranked.take(10).toList(),
  );
}

List<_Period> _dayPeriods(
  HabitSummaryData habit,
  HabitDate startDay,
  HabitDate today,
) {
  final isCustomMultiDay =
      habit.frequency.type == HabitFrequencyType.custom &&
      !habit.frequency.isDaily &&
      habit.frequency.days > 1;
  final result = <_Period>[];
  for (var day = startDay; day <= today; day = day.addDays(1)) {
    final record = habit.getRecordByDate(day);
    var met =
        (record != null && _isQualified(habit, record)) ||
        habit.isRecordAutoComplated(day);
    if (!met && isCustomMultiDay && record?.status != HabitRecordStatus.skip) {
      // Fallback sliding window evaluation when auto-complete cache was not
      // pre-populated (for instance in isolated unit tests).
      final winStartCandidate = day.subtractDays(habit.frequency.days - 1);
      final winStart =
          winStartCandidate < startDay ? startDay : winStartCandidate;
      var windowQualified = 0;
      for (var d = winStart; d <= day; d = d.addDays(1)) {
        final r = habit.getRecordByDate(d);
        if (r != null && _isQualified(habit, r)) {
          windowQualified += 1;
        }
      }
      if (windowQualified >= habit.frequency.freq) {
        met = true;
      }
    }

    final _PeriodState state;
    if (met) {
      state = _PeriodState.met;
    } else if (record?.status == HabitRecordStatus.skip || day >= today) {
      state = _PeriodState.neutral;
    } else {
      state = _PeriodState.missed;
    }
    result.add(_Period(day, day, state));
  }
  return result;
}

_PeriodState _evaluateEligiblePeriod({
  required HabitSummaryData habit,
  required HabitDate periodStart,
  required HabitDate periodEnd,
  required HabitDate startDay,
  required HabitDate today,
  required int qualifiedCount,
  required int skipCount,
}) {
  final effectiveStart = periodStart < startDay ? startDay : periodStart;
  final effectiveEnd = periodEnd > today ? today : periodEnd;
  if (effectiveStart > effectiveEnd) return _PeriodState.neutral;

  final activeDays = effectiveEnd.epochDay - effectiveStart.epochDay + 1;
  final eligibleDays = math.max(0, activeDays - skipCount);
  if (eligibleDays == 0) {
    // Every active day in the period was skipped: pause without breaking.
    return _PeriodState.neutral;
  }

  // Subtract skip count from the frequency target for non-daily periods
  // (e.g., 4/week with 1 skip -> 3 expected completions).
  final requiredCount = math.max(
    0,
    math.min(habit.frequency.freq - skipCount, eligibleDays),
  );
  if (requiredCount == 0) {
    return qualifiedCount > 0 ? _PeriodState.met : _PeriodState.neutral;
  }
  if (qualifiedCount >= requiredCount) {
    return _PeriodState.met;
  }
  if (periodEnd >= today) {
    // Current period is still in progress.
    return _PeriodState.neutral;
  }
  return _PeriodState.missed;
}

List<_Period> _weekPeriods(
  HabitSummaryData habit,
  HabitDate startDay,
  HabitDate today,
  int firstDay,
) {
  final qualifiedCounts = <int, int>{};
  final skipCounts = <int, int>{};
  for (final record in habit.records) {
    if (record.date < startDay || record.date > today) continue;
    final weekEpoch = record.date.getFirstDayOfWeekWithStartDay(firstDay).epochDay;
    if (_isQualified(habit, record)) {
      qualifiedCounts.update(weekEpoch, (v) => v + 1, ifAbsent: () => 1);
    } else if (record.status == HabitRecordStatus.skip) {
      skipCounts.update(weekEpoch, (v) => v + 1, ifAbsent: () => 1);
    }
  }

  final currentWeek = today.getFirstDayOfWeekWithStartDay(firstDay);
  final result = <_Period>[];
  for (
    var week = startDay.getFirstDayOfWeekWithStartDay(firstDay);
    week <= currentWeek;
    week = week.addDays(DateTime.daysPerWeek)
  ) {
    final end = week.addDays(DateTime.daysPerWeek - 1);
    final effectiveStart = week < startDay ? startDay : week;
    final effectiveEnd = end > today ? today : end;
    final state = _evaluateEligiblePeriod(
      habit: habit,
      periodStart: week,
      periodEnd: end,
      startDay: startDay,
      today: today,
      qualifiedCount: qualifiedCounts[week.epochDay] ?? 0,
      skipCount: skipCounts[week.epochDay] ?? 0,
    );
    result.add(_Period(effectiveStart, effectiveEnd, state));
  }
  return result;
}

List<_Period> _monthPeriods(
  HabitSummaryData habit,
  HabitDate startDay,
  HabitDate today, {
  bool useJalali = false,
}) {
  final calendar = StatsCalendar(useJalali);
  int monthKey(HabitDate date) =>
      calendar.yearOf(date) * 12 + calendar.monthOf(date) - 1;

  final qualifiedCounts = <int, int>{};
  final skipCounts = <int, int>{};
  for (final record in habit.records) {
    if (record.date < startDay || record.date > today) continue;
    final key = monthKey(record.date);
    if (_isQualified(habit, record)) {
      qualifiedCounts.update(key, (v) => v + 1, ifAbsent: () => 1);
    } else if (record.status == HabitRecordStatus.skip) {
      skipCounts.update(key, (v) => v + 1, ifAbsent: () => 1);
    }
  }

  final currentKey = monthKey(today);
  final result = <_Period>[];
  for (
    var first = calendar.monthStartOf(startDay);
    monthKey(first) <= currentKey;
    first = calendar.addMonths(first, 1)
  ) {
    final key = monthKey(first);
    final last = calendar.monthEndOf(first);
    final effectiveStart = first < startDay ? startDay : first;
    final effectiveEnd = last > today ? today : last;
    final state = _evaluateEligiblePeriod(
      habit: habit,
      periodStart: first,
      periodEnd: last,
      startDay: startDay,
      today: today,
      qualifiedCount: qualifiedCounts[key] ?? 0,
      skipCount: skipCounts[key] ?? 0,
    );
    result.add(_Period(effectiveStart, effectiveEnd, state));
  }
  return result;
}
