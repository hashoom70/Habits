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

import 'habit_date.dart';
import 'habit_form.dart';
import 'habit_freq.dart';
import 'habit_stats_calendar.dart';
import 'habit_streak.dart';
import 'habit_summary.dart';

/// Completions expected for [days] consecutive eligible days under [habit]'s
/// frequency.
///
/// The expectation is proportional to the number of days: "4 times per week"
/// over 30 days is `4 * 30 / 7`.
double expectedCompletions(
  HabitSummaryData habit,
  int days, {
  int monthLength = 30,
}) {
  if (days <= 0) return 0;
  final frequency = habit.frequency;
  if (frequency.isDaily) return days.toDouble();
  return switch (frequency.type) {
    HabitFrequencyType.weekly => frequency.freq * days / DateTime.daysPerWeek,
    // Proportional to the real number of days in the month.
    HabitFrequencyType.monthly => frequency.freq * days / monthLength,
    HabitFrequencyType.custom =>
      frequency.days > 0 ? frequency.freq * days / frequency.days : 0,
    HabitFrequencyType.unknown => days.toDouble(),
  };
}

/// Computes completions expected in a span of `totalDays` after subtracting
/// explicitly skipped days:
/// - Daily habits: skip days are neutral and subtracted from expected days
///   (`totalDays - skipCount`).
/// - Non-daily habits (`4/week`, `20/month`, custom): subtracts `skipCount` from
///   the baseline expected completions (e.g. `4/week` with 1 skip -> `3`;
///   `20/month` with 1 skip -> `19`), clamped to `[0, eligibleDays]`.
double expectedPeriodCompletions(
  HabitSummaryData habit, {
  required int totalDays,
  required int skipCount,
  int monthLength = 30,
}) {
  final eligibleDays = math.max(0, totalDays - skipCount);
  if (eligibleDays <= 0) return 0;
  if (habit.frequency.isDaily) return eligibleDays.toDouble();
  final baseExpected = expectedCompletions(
    habit,
    totalDays,
    monthLength: monthLength,
  );
  return math.min(
    eligibleDays.toDouble(),
    math.max(0.0, baseExpected - skipCount),
  );
}

/// Computes baseline expected completions across `[from..to]` honoring real
/// calendar month lengths (of [calendar]) when the habit uses monthly
/// frequency, then subtracts [skipCount].
double expectedCompletionsOverSpan(
  HabitSummaryData habit, {
  required HabitDate from,
  required HabitDate to,
  required int skipCount,
  StatsCalendar calendar = const StatsCalendar(false),
}) {
  if (from > to) return 0;
  final totalDays = to.epochDay - from.epochDay + 1;
  final eligibleDays = math.max(0, totalDays - skipCount);
  if (eligibleDays <= 0) return 0;
  if (habit.frequency.isDaily) return eligibleDays.toDouble();

  if (habit.frequency.type != HabitFrequencyType.monthly) {
    return expectedPeriodCompletions(
      habit,
      totalDays: totalDays,
      skipCount: skipCount,
    );
  }

  var baseMonthly = 0.0;
  var cur = from;
  while (cur <= to) {
    final monthEnd = calendar.monthEndOf(cur);
    final len = calendar.monthLength(
      calendar.yearOf(cur),
      calendar.monthOf(cur),
    );
    final segEnd = monthEnd > to ? to : monthEnd;
    final segDays = segEnd.epochDay - cur.epochDay + 1;
    baseMonthly += habit.frequency.freq * segDays / len;
    cur = segEnd.addDays(1);
  }

  return math.min(
    eligibleDays.toDouble(),
    math.max(0.0, baseMonthly - skipCount),
  );
}

/// One calendar day as seen by every statistic.
final class HabitStatsDay {
  final HabitDate date;

  /// Single classification used everywhere: done / failed / skipped /
  /// unlogged / future (see [HabitDayStatus]).
  final HabitDayStatus status;

  /// Quantity the day contributes: the logged value for quantitative habits,
  /// `1` for a qualified boolean day, `0` otherwise.
  final double value;

  /// Whether the day carries progress (goal met, or value > 0 for
  /// quantitative habits).
  final bool active;

  const HabitStatsDay({
    required this.date,
    required this.status,
    required this.value,
    required this.active,
  });
}

/// Aggregate of a date range computed by [HabitStatsEngine.span].
final class HabitStatsSpan {
  /// Counted range (clamped to `[habit.startDate, today]`).
  final HabitDate from;
  final HabitDate to;

  /// Calendar days in the counted range.
  final int totalDays;

  /// Calendar days of the whole period the expectation is computed for (can be
  /// longer than [totalDays] when the period has not ended yet).
  final int periodDays;

  /// Goal met.
  final int doneDays;

  /// Logged, but goal not met (partial value, zero, over a limit...).
  final int failedDays;

  /// Explicitly skipped.
  final int skippedDays;

  /// Past days with nothing entered (today is never counted: it is in
  /// progress).
  final int unloggedDays;

  /// Days that carry progress (goal met, or value > 0 for quantitative).
  final int activeDays;

  /// Sum of day values (see [HabitStatsDay.value]).
  final double totalValue;

  /// Frequency- and skip-aware expected completions for the period.
  final double expected;

  const HabitStatsSpan({
    required this.from,
    required this.to,
    required this.totalDays,
    required this.periodDays,
    required this.doneDays,
    required this.failedDays,
    required this.skippedDays,
    required this.unloggedDays,
    required this.activeDays,
    required this.totalValue,
    required this.expected,
  });

  int get loggedDays => doneDays + failedDays + skippedDays;

  int get eligibleDays => math.max(0, periodDays - skippedDays);

  bool get isEmpty => totalDays <= 0 && periodDays <= 0;
}

/// The one place that decides what a day *is* (done / failed / skipped /
/// unlogged), what it is worth and how many completions a habit's frequency
/// expects. Insights, summaries, targets, weekday stats, adherence bars and
/// streaks are all built on top of it so they can never disagree.
final class HabitStatsEngine {
  final HabitSummaryData habit;

  /// Last day statistics are calculated for (today, or the habit's end date).
  final HabitDate today;

  final bool isQuantitative;

  final StatsCalendar calendar;

  HabitStatsEngine({
    required this.habit,
    required this.today,
    bool? isQuantitative,
    bool useJalali = false,
  }) : isQuantitative =
           isQuantitative ??
           (habit.type != HabitType.negative && habit.dailyGoal != 1),
       calendar = StatsCalendar(useJalali);

  HabitStatsDay dayAt(HabitDate d) {
    final status = classifyHabitDay(habit: habit, day: d, today: today);
    var value = 0.0;
    var active = false;
    if (status != HabitDayStatus.future) {
      final record = habit.getRecordByDate(d);
      if (record != null && record.status == HabitRecordStatus.done) {
        if (isQuantitative) {
          value = record.value.toDouble();
          active = record.value > 0 || habit.dailyGoal <= 0;
        } else if (isHabitRecordQualified(habit, record)) {
          value = 1.0;
          active = true;
        }
      }
    }
    return HabitStatsDay(date: d, status: status, value: value, active: active);
  }

  /// Every day in `[from..to]` clamped to `[habit.startDate, today]`.
  Iterable<HabitStatsDay> days(HabitDate from, HabitDate to) sync* {
    final start = from < habit.startDate ? habit.startDate : from;
    final end = to > today ? today : to;
    for (var d = start; d <= end; d = d.addDays(1)) {
      yield dayAt(d);
    }
  }

  /// Aggregates `[rawFrom..rawTo]`.
  ///
  /// Days are counted up to [today]; the expectation covers `[from..expectedTo]`
  /// (defaults to the counted range) so a running week/month/year can be
  /// compared against its whole target.
  ///
  /// Expectation rules:
  /// - [singleWeek]/[singleMonth]: a `N/week` (resp. `N/month`) habit expects
  ///   `min(N - skips, eligible days)` in that period;
  /// - [fixedMonthLength]: proportional to the given month length;
  /// - otherwise proportional to the real calendar months covered.
  HabitStatsSpan span(
    HabitDate rawFrom,
    HabitDate rawTo, {
    HabitDate? expectedTo,
    int? fixedMonthLength,
    bool singleWeek = false,
    bool singleMonth = false,
  }) {
    final from = rawFrom < habit.startDate ? habit.startDate : rawFrom;
    final countTo = rawTo > today ? today : rawTo;
    final periodTo = expectedTo ?? countTo;
    if (habit.startDate > today || from > periodTo) {
      return HabitStatsSpan(
        from: from,
        to: countTo,
        totalDays: 0,
        periodDays: 0,
        doneDays: 0,
        failedDays: 0,
        skippedDays: 0,
        unloggedDays: 0,
        activeDays: 0,
        totalValue: 0,
        expected: 0,
      );
    }

    var counted = 0;
    var done = 0;
    var failed = 0;
    var skipped = 0;
    var unlogged = 0;
    var active = 0;
    var total = 0.0;
    for (final day in days(from, countTo)) {
      counted += 1;
      switch (day.status) {
        case HabitDayStatus.done:
          done += 1;
        case HabitDayStatus.failed:
          failed += 1;
        case HabitDayStatus.skipped:
          skipped += 1;
        case HabitDayStatus.unlogged:
          if (day.date < today) unlogged += 1;
        case HabitDayStatus.future:
          break;
      }
      if (day.active) active += 1;
      total += day.value;
    }

    final periodDays = periodTo.epochDay - from.epochDay + 1;
    final eligible = math.max(0, periodDays - skipped);
    final type = habit.frequency.type;
    final double expected;
    if (singleWeek && type == HabitFrequencyType.weekly) {
      expected = math
          .max(0, math.min(habit.frequency.freq - skipped, eligible))
          .toDouble();
    } else if (singleMonth && type == HabitFrequencyType.monthly) {
      expected = math
          .max(0, math.min(habit.frequency.freq - skipped, eligible))
          .toDouble();
    } else if (fixedMonthLength != null) {
      expected = expectedPeriodCompletions(
        habit,
        totalDays: periodDays,
        skipCount: skipped,
        monthLength: fixedMonthLength,
      );
    } else {
      expected = expectedCompletionsOverSpan(
        habit,
        from: from,
        to: periodTo,
        skipCount: skipped,
        calendar: calendar,
      );
    }

    return HabitStatsSpan(
      from: from,
      to: countTo,
      totalDays: counted,
      periodDays: periodDays,
      doneDays: done,
      failedDays: failed,
      skippedDays: skipped,
      unloggedDays: unlogged,
      activeDays: active,
      totalValue: total,
      expected: expected,
    );
  }

  /// Expected completions over the habit's whole planned life
  /// `[startDate..endDate]` (e.g. a 21-day habit at 3/week -> 9), without
  /// subtracting skips that have not happened yet.
  double expectedForWholePlan(HabitDate endDate) {
    if (endDate < habit.startDate) return 0;
    return expectedCompletionsOverSpan(
      habit,
      from: habit.startDate,
      to: endDate,
      skipCount: 0,
      calendar: calendar,
    );
  }
}
