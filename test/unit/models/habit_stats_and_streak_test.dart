// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter_test/flutter_test.dart';
import 'package:mhabit/models/habit_color.dart';
import 'package:mhabit/models/habit_color_type.dart';
import 'package:mhabit/models/habit_date.dart';
import 'package:mhabit/models/habit_form.dart';
import 'package:mhabit/models/habit_freq.dart';
import 'package:mhabit/models/habit_insights.dart';
import 'package:mhabit/models/habit_streak.dart';
import 'package:mhabit/models/habit_summary.dart';
import 'package:mhabit/utils/jalali_date.dart';

HabitSummaryData _buildHabit({
  HabitType type = HabitType.normal,
  double dailyGoal = 1,
  double? dailyGoalExtra,
  HabitFrequency frequency = HabitFrequency.daily,
  required HabitDate startDate,
  List<HabitSummaryRecord> records = const [],
}) {
  final habit = HabitSummaryData(
    id: 1,
    uuid: 'habit-test-uuid',
    type: type,
    name: 'Test Habit',
    desc: '',
    color: const HabitColor.builtIn(HabitColorType.cc1),
    dailyGoal: dailyGoal,
    dailyGoalExtra: dailyGoalExtra,
    targetDays: 30,
    frequency: frequency,
    startDate: startDate,
    status: HabitStatus.activated,
    sortPostion: 1,
    createTime: DateTime.utc(2025, 1, 1),
  );
  habit.initRecords(records);
  return habit;
}

HabitSummaryRecord _rec(
  HabitDate date, {
  HabitRecordStatus status = HabitRecordStatus.done,
  num value = 1,
}) =>
    HabitSummaryRecord('r-${date.epochDay}', date, status, value);

void main() {
  group('calculateHabitStreak and statistics consistency', () {
    test('separates current vs best streak and respects skips & unlogged past days', () {
      final start = HabitDate(2026, 3, 1);
      final today = HabitDate(2026, 3, 10);
      // Days 1..4 done (best=4), day 5 unlogged (breaks streak),
      // days 6..7 done, day 8 skip (pauses), day 9 done -> current=3,
      // day 10 (today) unlogged (neutral), day 11 future ignored.
      final habit = _buildHabit(
        startDate: start,
        records: [
          _rec(HabitDate(2026, 3, 1)),
          _rec(HabitDate(2026, 3, 2)),
          _rec(HabitDate(2026, 3, 3)),
          _rec(HabitDate(2026, 3, 4)),
          _rec(HabitDate(2026, 3, 6)),
          _rec(HabitDate(2026, 3, 7)),
          _rec(HabitDate(2026, 3, 8), status: HabitRecordStatus.skip, value: 0),
          _rec(HabitDate(2026, 3, 9)),
          _rec(HabitDate(2026, 3, 11)), // future day must be ignored
        ],
      );

      final stats = calculateHabitStreak(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(stats.best, 4);
      expect(stats.current, 3);

      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(summary.doneDays, 7);
      expect(summary.skipDays, 1);
      expect(summary.unloggedPastDays, 1);
      // Total elapsed 10 days minus 1 skip = 9 eligible days; 7/9 = 77.77...%
      expect(summary.adherencePercent, closeTo(700 / 9, 0.01));
    });

    test('future startDate yields zero streak and zero adherence failures', () {
      final today = HabitDate(2026, 3, 10);
      final habit = _buildHabit(startDate: HabitDate(2026, 3, 15));

      final stats = calculateHabitStreak(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(stats.current, 0);
      expect(stats.best, 0);
      expect(stats.topSpans, isEmpty);

      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(summary.totalElapsedDays, 0);
      expect(summary.adherencePercent, isNull);
    });

    test('quantitative habit ignores partial values as success', () {
      final start = HabitDate(2026, 3, 1);
      final today = HabitDate(2026, 3, 3);
      final habit = _buildHabit(
        startDate: start,
        dailyGoal: 8,
        records: [
          _rec(HabitDate(2026, 3, 1), value: 8),
          _rec(HabitDate(2026, 3, 2), value: 4), // partial -> failed
          _rec(HabitDate(2026, 3, 3), value: 10), // over goal -> done
        ],
      );

      final stats = calculateHabitStreak(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(stats.best, 1);
      expect(stats.current, 1);

      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(summary.doneDays, 2);
      expect(summary.failedDays, 1);
    });

    test('weekly habit evaluates partial starting week and skipped days by eligible days', () {
      // 2026-03-05 is Thursday; with Saturday week start, Thu+Fri = 2 active days in first week.
      // Weekly target is 5/week, so completing both eligible days (2/2) meets week 1!
      final start = HabitDate(2026, 3, 5);
      final today = HabitDate(2026, 3, 13); // Friday of next week
      final habit = _buildHabit(
        startDate: start,
        frequency: const HabitFrequency.weekly(freq: 5),
        records: [
          _rec(HabitDate(2026, 3, 5)),
          _rec(HabitDate(2026, 3, 6)),
          // Week 2 (Mar 7..13): skip 3 days -> 4 eligible days, do 4 days -> met!
          _rec(HabitDate(2026, 3, 7), status: HabitRecordStatus.skip, value: 0),
          _rec(HabitDate(2026, 3, 8), status: HabitRecordStatus.skip, value: 0),
          _rec(HabitDate(2026, 3, 9), status: HabitRecordStatus.skip, value: 0),
          _rec(HabitDate(2026, 3, 10)),
          _rec(HabitDate(2026, 3, 11)),
          _rec(HabitDate(2026, 3, 12)),
          _rec(HabitDate(2026, 3, 13)),
        ],
      );

      final stats = calculateHabitStreak(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(stats.unit, HabitStreakUnit.week);
      expect(stats.current, 2);
      expect(stats.best, 2);
    });

    test('Jalali monthly adherence aligns to Farvardin / Ordibehesht boundaries', () {
      // Farvardin 1, 1405 = 2026-03-21
      final far1 = HabitDate.dateTime(fromJalali(1405, 1, 1, utc: true));
      final far2 = HabitDate.dateTime(fromJalali(1405, 1, 2, utc: true));
      final ord1 = HabitDate.dateTime(fromJalali(1405, 2, 1, utc: true));

      final habit = _buildHabit(
        startDate: far1,
        records: [
          _rec(far1),
          _rec(far2),
          _rec(ord1),
        ],
      );

      final months = calculateHabitAdherence(
        habit: habit,
        today: ord1,
        months: 2,
        useJalali: true,
      );
      expect(months.length, 2);
      expect(toJalali(months[0].month), const JalaliDate(1405, 1, 1));
      expect(months[0].actual, 2);
      expect(months[0].expected, 31);
      expect(toJalali(months[1].month), const JalaliDate(1405, 2, 1));
      expect(months[1].actual, 1);
      expect(months[1].expected, 1);
    });

    test('fractional weekday quantities accumulate accurately', () {
      final start = HabitDate(2026, 3, 2); // Monday
      final today = HabitDate(2026, 3, 9); // Next Monday
      final habit = _buildHabit(
        startDate: start,
        dailyGoal: 0.5,
        records: [
          _rec(HabitDate(2026, 3, 2), value: 0.5),
          _rec(HabitDate(2026, 3, 9), value: 0.5),
        ],
      );
      final weekdays = calculateHabitWeekdayCounts(
        habit: habit,
        today: today,
      );
      final monday = weekdays.firstWhere((w) => w.weekday == DateTime.monday);
      expect(monday.totalValue, closeTo(1.0, 0.001));
      expect(monday.count, 1);
    });

    test('daily skip acts as neutral and subtracts from expected days (5/6 = 83.33%)', () {
      final start = HabitDate(2026, 3, 1);
      final today = HabitDate(2026, 3, 7); // 7 days: 5 done, 1 skip, 1 missed
      final habit = _buildHabit(
        startDate: start,
        records: [
          _rec(HabitDate(2026, 3, 1)),
          _rec(HabitDate(2026, 3, 2)),
          _rec(HabitDate(2026, 3, 3)),
          _rec(HabitDate(2026, 3, 4)),
          _rec(HabitDate(2026, 3, 5)),
          _rec(HabitDate(2026, 3, 6), status: HabitRecordStatus.skip, value: 0),
        ],
      );
      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(summary.doneDays, 5);
      expect(summary.skipDays, 1);
      expect(summary.adherencePercent, closeTo(500 / 6, 0.01));

      final targets = calculateHabitTargets(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
        useJalali: false,
      );
      final allTime = targets.firstWhere((t) => t.period == HabitTargetPeriodType.allTime);
      expect(allTime.actual, closeTo(5, 0.01));
      expect(allTime.expected, closeTo(6, 0.01));
    });

    test('non-daily habit (4/week and 20/month) subtracts skips from expected target', () {
      final start = HabitDate(2026, 3, 7); // Saturday
      final today = HabitDate(2026, 3, 13); // Friday
      final weeklyHabit = _buildHabit(
        startDate: start,
        frequency: const HabitFrequency.weekly(freq: 4),
        records: [
          _rec(HabitDate(2026, 3, 7)),
          _rec(HabitDate(2026, 3, 8)),
          _rec(HabitDate(2026, 3, 9)),
          _rec(HabitDate(2026, 3, 10), status: HabitRecordStatus.skip, value: 0),
        ],
      );
      final targets = calculateHabitTargets(
        habit: weeklyHabit,
        today: today,
        firstDay: DateTime.saturday,
        useJalali: false,
      );
      final weekTarget = targets.firstWhere((t) => t.period == HabitTargetPeriodType.week);
      expect(weekTarget.actual, closeTo(3, 0.01));
      expect(weekTarget.expected, closeTo(3, 0.01));

      final far1 = HabitDate.dateTime(fromJalali(1405, 1, 1, utc: true));
      final far31 = HabitDate.dateTime(fromJalali(1405, 1, 31, utc: true));
      final monthlyHabit = _buildHabit(
        startDate: far1,
        frequency: const HabitFrequency.monthly(freq: 20),
        records: [
          _rec(far1, status: HabitRecordStatus.skip, value: 0),
        ],
      );
      final monthTargets = calculateHabitTargets(
        habit: monthlyHabit,
        today: far31,
        firstDay: DateTime.saturday,
        useJalali: true,
      );
      final monthTarget = monthTargets.firstWhere((t) => t.period == HabitTargetPeriodType.month);
      expect(monthTarget.expected, closeTo(19, 0.01));
    });

    test('Jalali seasons remain strictly independent per year (Zemestan 1404 vs Bahar 1405)', () {
      final esfand25 = HabitDate.dateTime(fromJalali(1404, 12, 25, utc: true));
      final far5 = HabitDate.dateTime(fromJalali(1405, 1, 5, utc: true));
      final habit = _buildHabit(
        startDate: esfand25,
        records: [_rec(esfand25), _rec(far5)],
      );
      final seasons = calculateHabitAdherencePeriods(
        habit: habit,
        today: far5,
        mode: HabitAdherencePeriodMode.seasonal,
        useJalali: true,
      );
      expect(seasons.length, 2);
      expect(seasons[0].year, 1404);
      expect(seasons[0].monthOrUnit, 4); // Zemestan
      expect(seasons[1].year, 1405);
      expect(seasons[1].monthOrUnit, 1); // Bahar
    });

    test('weekday average sums all done values (including partial and zero) divided by expectedDays', () {
      // 4 Saturdays: 9, 4, 13, 0 -> sum = 26, expectedDays = 4 -> average = 6.5.
      // Plus 1 skipped Saturday -> still 4 expected days!
      final start = HabitDate(2026, 3, 7); // Saturday
      final sat1 = HabitDate(2026, 3, 7);
      final sat2 = HabitDate(2026, 3, 14);
      final sat3 = HabitDate(2026, 3, 21);
      final sat4 = HabitDate(2026, 3, 28);
      final sat5 = HabitDate(2026, 4, 4);
      final habit = _buildHabit(
        startDate: start,
        dailyGoal: 10,
        records: [
          _rec(sat1, value: 9),
          _rec(sat2, value: 4),
          _rec(sat3, value: 13),
          _rec(sat4, value: 0),
          _rec(sat5, status: HabitRecordStatus.skip, value: 0),
        ],
      );
      final counts = calculateHabitWeekdayCounts(habit: habit, today: sat5);
      final sat = counts.firstWhere((c) => c.weekday == DateTime.saturday);
      expect(sat.expectedDays, 4);
      expect(sat.totalValue, closeTo(26.0, 0.001));
      expect(sat.average, closeTo(6.5, 0.001));
    });

    test('latestSpan tracks last ended streak when current == 0 and group stats aggregate skips', () {
      final start = HabitDate(2026, 3, 1);
      final today = HabitDate(2026, 3, 10);
      final habit = _buildHabit(
        startDate: start,
        records: [
          _rec(HabitDate(2026, 3, 1)),
          _rec(HabitDate(2026, 3, 2)),
          _rec(HabitDate(2026, 3, 3)),
        ],
      );
      final stats = calculateHabitStreak(
        habit: habit,
        today: today,
        firstDay: DateTime.saturday,
      );
      expect(stats.current, 0);
      expect(stats.latestSpan, isNotNull);
      expect(stats.latestSpan!.end, HabitDate(2026, 3, 3));
      expect(today.epochDay - stats.latestSpan!.end.epochDay, 7);

      final groupStats = calculateGroupGoalStats(
        habits: [habit],
        today: HabitDate(2026, 3, 5),
        period: HabitTargetPeriodType.allTime,
        useJalali: false,
      );
      expect(groupStats.habitCount, 1);
      expect(groupStats.totalDone, closeTo(3, 0.01));
      expect(groupStats.totalExpected, closeTo(5, 0.01));
      expect(groupStats.averagePercent, closeTo(60.0, 0.01));
    });
  });
}
