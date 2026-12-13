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

import '../utils/jalali_date.dart';
import 'habit_date.dart';

/// Locale the statistics screens are currently shown in.
///
/// It is set once by the habit detail page (before any statistics are
/// computed) so that every aggregation (frequency/history/score charts,
/// adherence, targets, weekday stats) agrees on the calendar without having
/// to thread a flag through every provider.
String? statsLocaleName;

/// Whether statistics are grouped by Jalali (Shamsi) months/seasons/years.
bool isStatsJalali() => isJalaliEnabled(statsLocaleName);

/// Calendar arithmetic used to group days into months, seasons and years.
///
/// Every period boundary is a Gregorian [HabitDate] (the storage calendar of
/// records), but for a Jalali calendar the boundaries are the real Jalali
/// ones: 1 Farvardin, 1 Ordibehesht, ... so "Azar" always means the 30 days of
/// Azar and never the Gregorian month it happens to overlap.
final class StatsCalendar {
  final bool jalali;

  const StatsCalendar(this.jalali);

  /// The calendar the statistics UI is currently showing.
  factory StatsCalendar.current() => StatsCalendar(isStatsJalali());

  int yearOf(HabitDate d) => jalali ? toJalali(d).year : d.year;

  /// Month `1..12` of [d] in this calendar.
  int monthOf(HabitDate d) => jalali ? toJalali(d).month : d.month;

  int dayOf(HabitDate d) => jalali ? toJalali(d).day : d.day;

  /// First day of month [month] of [year]; [month] may be outside `1..12`
  /// (it rolls over into neighbouring years).
  HabitDate monthStart(int year, int month) {
    final total = year * 12 + (month - 1);
    final m = total % 12;
    final y = (total - m) ~/ 12;
    return jalali
        ? HabitDate.dateTime(fromJalali(y, m + 1, 1, utc: true))
        : HabitDate(y, m + 1, 1);
  }

  int monthLength(int year, int month) {
    if (jalali) return jalaliMonthLength(year, month);
    return HabitDate(year, month + 1, 1).subtractDays(1).day;
  }

  HabitDate monthStartOf(HabitDate d) => monthStart(yearOf(d), monthOf(d));

  HabitDate monthEndOf(HabitDate d) =>
      monthStart(yearOf(d), monthOf(d) + 1).subtractDays(1);

  HabitDate yearStartOf(HabitDate d) => monthStart(yearOf(d), 1);

  HabitDate yearEndOf(HabitDate d) => monthStart(yearOf(d) + 1, 1).subtractDays(1);

  /// First day of the month [n] months after the month containing [d].
  HabitDate addMonths(HabitDate d, int n) =>
      monthStart(yearOf(d), monthOf(d) + n);

  /// First day of the year [n] years after the year containing [d].
  HabitDate addYears(HabitDate d, int n) => monthStart(yearOf(d) + n, 1);

  /// Season of a month `1..12`: `0=spring, 1=summer, 2=autumn, 3=winter`.
  ///
  /// Jalali seasons are three whole Jalali months (Farvardin..Khordad, ...);
  /// Gregorian ones are the meteorological seasons (Mar..May, ..., Dec..Feb).
  int seasonOfMonth(int month) =>
      jalali ? (month - 1) ~/ 3 : ((month + 9) % 12) ~/ 3;

  int seasonOf(HabitDate d) => seasonOfMonth(monthOf(d));

  /// Inclusive bounds of the month/season/year containing [d].
  ({HabitDate start, HabitDate end}) monthBounds(HabitDate d) =>
      (start: monthStartOf(d), end: monthEndOf(d));

  ({HabitDate start, HabitDate end}) yearBounds(HabitDate d) =>
      (start: yearStartOf(d), end: yearEndOf(d));
}
