// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter_test/flutter_test.dart';
import 'package:mhabit/models/habit_color.dart';
import 'package:mhabit/models/habit_color_type.dart';
import 'package:mhabit/models/habit_date.dart';
import 'package:mhabit/models/habit_detail_chart.dart';
import 'package:mhabit/models/habit_form.dart';
import 'package:mhabit/models/habit_freq.dart';
import 'package:mhabit/models/habit_insights.dart';
import 'package:mhabit/models/habit_stats_calendar.dart';
import 'package:mhabit/models/habit_stats_engine.dart';
import 'package:mhabit/models/habit_summary.dart';
import 'package:mhabit/providers/support/_utils/habit_chart_utils.dart';

HabitSummaryData _habit({
  required HabitDate startDate,
  int targetDays = 0,
  HabitFrequency frequency = HabitFrequency.daily,
  List<HabitSummaryRecord> records = const [],
}) {
  final habit = HabitSummaryData(
    id: 1,
    uuid: 'engine-test',
    type: HabitType.normal,
    name: 'Test',
    desc: '',
    color: const HabitColor.builtIn(HabitColorType.cc1),
    dailyGoal: 1,
    targetDays: targetDays,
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
}) => HabitSummaryRecord('r-${date.epochDay}', date, status, value);

void main() {
  tearDown(() => statsLocaleName = null);

  group('StatsCalendar (Jalali)', () {
    const jalali = StatsCalendar(true);

    test('month, season and year boundaries are the real Jalali ones', () {
      // 18 Azar 1405 == 2026-12-09.
      final d = HabitDate(2026, 12, 9);
      expect(jalali.monthStartOf(d), HabitDate(2026, 11, 22));
      expect(jalali.monthEndOf(d), HabitDate(2026, 12, 21));
      expect(jalali.addMonths(d, 1), HabitDate(2026, 12, 22));
      expect(jalali.addMonths(d, -2), HabitDate(2026, 10, 23));
      expect(jalali.yearStartOf(d), HabitDate(2026, 3, 21));
      expect(jalali.yearOf(d), 1405);
      expect(jalali.monthOf(d), 9);
      expect(jalali.seasonOf(d), 2); // autumn
    });

    test('monthStart rolls over years', () {
      expect(jalali.monthStart(1405, 13), HabitDate(2027, 3, 21));
      expect(jalali.monthStart(1405, 0), jalali.monthStart(1404, 12));
    });
  });

  group('chart helper buckets by the active calendar', () {
    test('monthly proto date is the first day of the Jalali month', () {
      statsLocaleName = 'fa';
      final proto = freqChartHelper.getProtoDate(
        HabitDate(2026, 12, 9),
        DateTime.saturday,
        HabitDetailFreqChartCombine.monthly,
      );
      expect(proto, HabitDate(2026, 11, 22));

      // A day in early December and one in late November share the bucket.
      final other = freqChartHelper.getProtoDate(
        HabitDate(2026, 11, 25),
        DateTime.saturday,
        HabitDetailFreqChartCombine.monthly,
      );
      expect(other, proto);
    });

    test('Gregorian calendar keeps Gregorian months', () {
      statsLocaleName = 'en';
      final proto = freqChartHelper.getProtoDate(
        HabitDate(2026, 12, 9),
        DateTime.saturday,
        HabitDetailFreqChartCombine.monthly,
      );
      expect(proto, HabitDate(2026, 12, 1));
    });

    test('offsets step over Jalali months', () {
      statsLocaleName = 'fa';
      final last = freqChartHelper.getLastDate(
        HabitDate(2026, 12, 9),
        1,
        3,
        DateTime.saturday,
        chartCombine: HabitDetailFreqChartCombine.monthly,
      );
      final first = freqChartHelper.getFirstDate(
        HabitDate(2026, 12, 9),
        1,
        3,
        DateTime.saturday,
        chartCombine: HabitDetailFreqChartCombine.monthly,
      );
      // offset 1, limit 3 from Azar (9): last = Azar - 3 = Shahrivar (6),
      // first = Azar - 5 = Tir (4).
      expect(last, HabitDate(2026, 8, 23));
      expect(first, HabitDate(2026, 6, 22));
    });
  });

  group('HabitStatsEngine', () {
    test('one classification feeds span, summary and weekday stats', () {
      final start = HabitDate(2026, 3, 1);
      final today = HabitDate(2026, 3, 10);
      final habit = _habit(
        startDate: start,
        records: [
          _rec(HabitDate(2026, 3, 1)),
          _rec(HabitDate(2026, 3, 2)),
          _rec(HabitDate(2026, 3, 3), status: HabitRecordStatus.skip, value: 0),
          _rec(HabitDate(2026, 3, 4)),
        ],
      );
      final engine = HabitStatsEngine(habit: habit, today: today);
      final span = engine.span(start, today);
      expect(span.doneDays, 3);
      expect(span.skippedDays, 1);
      // 10 elapsed days, 3 done, 1 skipped, today never counted as unlogged.
      expect(span.unloggedDays, 5);
      expect(span.totalDays, 10);

      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: today,
      );
      expect(summary.doneDays, span.doneDays);
      expect(summary.skipDays, span.skippedDays);
      expect(summary.unloggedPastDays, span.unloggedDays);

      final weekdays = calculateHabitWeekdayCounts(habit: habit, today: today);
      final total = calculateHabitWeekTotal(weekdays);
      expect(total.weekday, 0);
      expect(total.count, span.doneDays);
      expect(total.expectedDays, span.eligibleDays);
    });

    test('expected days over the whole plan follow the frequency', () {
      final start = HabitDate(2026, 3, 1);
      final habit = _habit(
        startDate: start,
        targetDays: 21,
        frequency: const HabitFrequency.weekly(freq: 3),
      );
      final engine = HabitStatsEngine(habit: habit, today: start);
      // 21 days at 3 per week -> 9 expected days.
      expect(engine.expectedForWholePlan(start.addDays(20)).round(), 9);

      final summary = calculateHabitSummaryStats(
        habit: habit,
        today: start.addDays(5),
      );
      expect(summary.planExpectedDays, 9);
      expect(summary.planTotalDays, 21);
      expect(summary.hasEndDate, isTrue);
    });
  });

  group('weekday ranges', () {
    test('a Jalali month is pooled across years', () {
      // Azar 1404 (2025-11-22..2025-12-21) and Azar 1405 (2026-11-22..).
      final habit = _habit(
        startDate: HabitDate(2025, 11, 1),
        records: [
          _rec(HabitDate(2025, 11, 25)),
          _rec(HabitDate(2026, 11, 25)),
          _rec(HabitDate(2026, 10, 25)), // Aban: not in the range
        ],
      );
      final today = HabitDate(2026, 12, 9);
      final rows = calculateHabitWeekdayCounts(
        habit: habit,
        today: today,
        range: const HabitWeekdayRange.month(9),
        useJalali: true,
      );
      final total = calculateHabitWeekTotal(rows);
      expect(total.count, 2);
    });
  });
}
