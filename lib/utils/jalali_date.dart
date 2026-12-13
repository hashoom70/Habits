// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/custom_date_format.dart';

/// Preference key shared with [HabitTablePage] for persisting Jalali calendar
/// display choice.
const String kJalaliCalendarPrefKey = 'habit_table_jalali';

/// In-memory cache of the persisted Jalali preference (`null` = follow locale,
/// defaulting to Jalali when locale starts with `fa`).
final ValueNotifier<bool?> jalaliPreferenceNotifier = ValueNotifier<bool?>(null);

Future<bool?> loadJalaliPreference() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getBool(kJalaliCalendarPrefKey);
    jalaliPreferenceNotifier.value = stored;
    return stored;
  } on Object {
    return jalaliPreferenceNotifier.value;
  }
}

Future<void> setJalaliPreference(bool value) async {
  jalaliPreferenceNotifier.value = value;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kJalaliCalendarPrefKey, value);
  } on Object {
    // Applied for current session if prefs are unavailable.
  }
}

/// Returns whether Jalali calendar should be used for [localeName].
///
/// Uses the explicit persisted preference if the user has chosen one, and
/// otherwise defaults to `true` for Persian (`fa`) locales.
bool isJalaliEnabled([String? localeName]) {
  final override = jalaliPreferenceNotifier.value;
  if (override != null) return override;
  return isPersianLocale(localeName);
}

bool isPersianLocale([String? localeName]) =>
    localeName != null && localeName.toLowerCase().startsWith('fa');

/// Jalali (Hijri Shamsi / Iranian) calendar date value.
final class JalaliDate implements Comparable<JalaliDate> {
  final int year;
  final int month; // 1..12
  final int day; // 1..31

  const JalaliDate(this.year, this.month, this.day);

  factory JalaliDate.fromDateTime(DateTime d) => toJalali(d);

  DateTime toDateTime({bool utc = false}) => fromJalali(year, month, day, utc: utc);

  int get monthLength => jalaliMonthLength(year, month);

  bool get isLeapYear => isJalaliLeapYear(year);

  JalaliDate addMonths(int delta) {
    final totalMonths = (year * 12 + (month - 1)) + delta;
    final ny = totalMonths ~/ 12;
    final nm = (totalMonths % 12) + 1;
    final maxDay = jalaliMonthLength(ny, nm);
    return JalaliDate(ny, nm, day > maxDay ? maxDay : day);
  }

  @override
  int compareTo(JalaliDate other) {
    final yc = year.compareTo(other.year);
    if (yc != 0) return yc;
    final mc = month.compareTo(other.month);
    if (mc != 0) return mc;
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is JalaliDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

const List<String> persianMonths = <String>[
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

const List<String> persianMonthsLatin = <String>[
  'Farvardin',
  'Ordibehesht',
  'Khordad',
  'Tir',
  'Mordad',
  'Shahrivar',
  'Mehr',
  'Aban',
  'Azar',
  'Dey',
  'Bahman',
  'Esfand',
];

const List<int> _jalaliBreaks = <int>[
  -61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181,
  1210, 1635, 2060, 2097, 2192, 2262, 2324, 2394, 2456, 3178,
];

({bool isLeap, int gy, int march}) _jalCal(int jy) {
  final gy = jy + 621;
  var leapJ = -14;
  var jp = _jalaliBreaks[0];
  var jump = 0;
  for (var i = 1; i < _jalaliBreaks.length; i++) {
    final jm = _jalaliBreaks[i];
    jump = jm - jp;
    if (jy < jm) break;
    leapJ = leapJ + (jump ~/ 33) * 8 + ((jump % 33) ~/ 4);
    jp = jm;
  }
  var n = jy - jp;
  leapJ = leapJ + (n ~/ 33) * 8 + (((n % 33) + 3) ~/ 4);
  if ((jump % 33) == 4 && (jump - n) == 4) {
    leapJ += 1;
  }
  final leapG = (gy ~/ 4) - (((gy ~/ 100) + 1) * 3 ~/ 4) - 150;
  final march = 20 + leapJ - leapG;
  if ((jump - n) < 6) {
    n = n - jump + ((jump + 4) ~/ 33) * 33;
  }
  var leap = (((n + 1) % 33) - 1) % 4;
  if (leap == -1) leap = 4;
  return (isLeap: leap == 0, gy: gy, march: march);
}

int _gregorianToJdn(int gy, int gm, int gd) {
  final m8 = (gm - 8) ~/ 6;
  var d = ((gy + m8 + 100100) * 1461) ~/ 4 +
      (153 * ((gm + 9) % 12) + 2) ~/ 5 +
      gd -
      34840408;
  d = d - (((gy + 100100 + m8) ~/ 100) * 3) ~/ 4 + 752;
  return d;
}

({int gy, int gm, int gd}) _jdnToGregorian(int jdn) {
  var j = 4 * jdn + 139361631;
  j = j + ((((4 * jdn + 183187720) ~/ 146097) * 3) ~/ 4) * 4 - 3908;
  final i = ((j % 1461) ~/ 4) * 5 + 308;
  final gd = ((i % 153) ~/ 5) + 1;
  final gm = ((i ~/ 153) % 12) + 1;
  final gy = (j ~/ 1461) - 100100 + ((8 - gm) ~/ 6);
  return (gy: gy, gm: gm, gd: gd);
}

int _jalaliToJdn(int jy, int jm, int jd) {
  final r = _jalCal(jy);
  return _gregorianToJdn(r.gy, 3, r.march) +
      (jm - 1) * 31 -
      (jm ~/ 7) * (jm - 7) +
      jd -
      1;
}

JalaliDate _jdnToJalali(int jdn) {
  final g = _jdnToGregorian(jdn);
  var jy = g.gy - 621;
  final r = _jalCal(jy);
  final jdn1f = _gregorianToJdn(g.gy, 3, r.march);
  var k = jdn - jdn1f;
  if (k >= 0) {
    if (k <= 185) {
      final jm = 1 + (k ~/ 31);
      final jd = (k % 31) + 1;
      return JalaliDate(jy, jm, jd);
    } else {
      k -= 186;
    }
  } else {
    jy -= 1;
    k += 179;
    if (_jalCal(jy).isLeap) k += 1;
  }
  final jm = 7 + (k ~/ 30);
  final jd = (k % 30) + 1;
  return JalaliDate(jy, jm, jd);
}

/// Returns `true` if Jalali year [jy] is a leap year (30 Esfand).
bool isJalaliLeapYear(int jy) => _jalCal(jy).isLeap;

/// Returns the number of days in Jalali month [jm] (1..12) of year [jy].
int jalaliMonthLength(int jy, int jm) {
  if (jm <= 6) return 31;
  if (jm <= 11) return 30;
  return isJalaliLeapYear(jy) ? 30 : 29;
}

/// Converts a Gregorian [DateTime] (using its calendar year/month/day) to Jalali.
JalaliDate toJalali(DateTime d) =>
    _jdnToJalali(_gregorianToJdn(d.year, d.month, d.day));

/// Converts a Jalali date `(jy, jm, jd)` to a Gregorian [DateTime].
DateTime fromJalali(int jy, int jm, int jd, {bool utc = false}) {
  final maxDay = jalaliMonthLength(jy, jm);
  final clampedDay = jd < 1 ? 1 : (jd > maxDay ? maxDay : jd);
  final g = _jdnToGregorian(_jalaliToJdn(jy, jm, clampedDay));
  return utc
      ? DateTime.utc(g.gy, g.gm, g.gd)
      : DateTime(g.gy, g.gm, g.gd);
}

/// Persian name of Jalali month `1..12`.
String persianMonthName(int month, {bool latinFallback = false}) {
  final idx = (month - 1).clamp(0, 11);
  return latinFallback ? persianMonthsLatin[idx] : persianMonths[idx];
}

/// One-letter Persian weekday abbreviation matching [DateTime.weekday].
String persianWeekdayShort(DateTime d) => persianWeekdayShortByIndex(d.weekday);

String persianWeekdayShortByIndex(int weekday) => switch (weekday) {
  DateTime.saturday => 'ش',
  DateTime.sunday => 'ی',
  DateTime.monday => 'د',
  DateTime.tuesday => 'س',
  DateTime.wednesday => 'چ',
  DateTime.thursday => 'پ',
  DateTime.friday => 'ج',
  _ => '',
};

/// Full Persian weekday name matching [DateTime.weekday].
String persianWeekdayFull(DateTime d) => persianWeekdayFullByIndex(d.weekday);

String persianWeekdayFullByIndex(int weekday) => switch (weekday) {
  DateTime.saturday => 'شنبه',
  DateTime.sunday => 'یکشنبه',
  DateTime.monday => 'دوشنبه',
  DateTime.tuesday => 'سه‌شنبه',
  DateTime.wednesday => 'چهارشنبه',
  DateTime.thursday => 'پنج‌شنبه',
  DateTime.friday => 'جمعه',
  _ => '',
};

/// Converts ASCII digits in [input] to Eastern Arabic-Indic (Persian) digits.
String toPersianDigits(Object input) {
  const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  final s = input.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final code = s.codeUnitAt(i);
    if (code >= 48 && code <= 57) {
      buf.write(digits[code - 48]);
    } else {
      buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

String _formatDigits(Object input, bool persianDigits) =>
    persianDigits ? toPersianDigits(input) : input.toString();

/// Formats [date] in Jalali numeric `YYYY/MM/DD` (or custom separator).
String formatJalaliNumericYmd(
  DateTime date, {
  String separator = '/',
  bool leadingZero = true,
  bool persianDigits = true,
}) {
  final j = toJalali(date);
  final y = j.year.toString();
  final m = leadingZero ? j.month.toString().padLeft(2, '0') : '${j.month}';
  final d = leadingZero ? j.day.toString().padLeft(2, '0') : '${j.day}';
  return _formatDigits('$y$separator$m$separator$d', persianDigits);
}

/// Formats [date] as e.g. `۱۵ فروردین ۱۴۰۵` or `۱۵ فروردین`.
String formatJalaliDate(
  DateTime date, {
  bool includeYear = true,
  bool persianDigits = true,
  bool latinFallback = false,
}) {
  final j = toJalali(date);
  final dayStr = _formatDigits(j.day, persianDigits);
  final monthStr = persianMonthName(j.month, latinFallback: latinFallback);
  if (!includeYear) return '$dayStr $monthStr';
  final yearStr = _formatDigits(j.year, persianDigits);
  return '$dayStr $monthStr $yearStr';
}

/// Formats [date] with Persian weekday, e.g. `شنبه، ۱۵ فروردین ۱۴۰۵`.
String formatJalaliFullDate(
  DateTime date, {
  bool persianDigits = true,
  bool latinFallback = false,
}) {
  final weekday = latinFallback
      ? DateFormat('E').format(date)
      : persianWeekdayFull(date);
  return '$weekday، ${formatJalaliDate(date, includeYear: true, persianDigits: persianDigits, latinFallback: latinFallback)}';
}

/// Formats [date] as `MM/DD` in Jalali (e.g. for compact calendar header cells).
String formatJalaliCompactMd(
  DateTime date, {
  String separator = '/',
  bool leadingZero = true,
  bool persianDigits = true,
}) {
  final j = toJalali(date);
  final m = leadingZero ? j.month.toString().padLeft(2, '0') : '${j.month}';
  final d = leadingZero ? j.day.toString().padLeft(2, '0') : '${j.day}';
  return _formatDigits('$m$separator$d', persianDigits);
}

/// Formats [date] as Jalali `Month Year` or `Month`.
String formatJalaliMonthYear(
  DateTime date, {
  bool includeYear = true,
  bool persianDigits = true,
  bool latinFallback = false,
}) {
  final j = toJalali(date);
  final monthStr = persianMonthName(j.month, latinFallback: latinFallback);
  if (!includeYear) return monthStr;
  return '$monthStr ${_formatDigits(j.year, persianDigits)}';
}

/// Formats [date] honoring [CustomDateYmdHmsConfig] in Jalali when Jalali is
/// active, otherwise delegates to [CustomDateYmdHmsConfig].
String formatCustomYmd(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getYMDFormatter(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  if (config.useSystemFormat) {
    return formatJalaliNumericYmd(date, persianDigits: fa);
  }
  return _formatJalaliWithConfig(config, date, fa);
}

String formatCustomBatchCheckinYmd(
  CustomDateYmdHmsConfig? config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return (config?.getYMDBatchCheckinFormatter(localeName) ??
            DateFormat.yMMMMd(localeName))
        .format(date);
  }
  final fa = isPersianLocale(localeName);
  if (config == null || config.useSystemFormat) {
    return formatJalaliDate(date, persianDigits: fa, latinFallback: !fa);
  }
  return _formatJalaliWithConfig(config, date, fa);
}

String formatCustomYmdHms(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getFormatter(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  final ymd = config.useSystemFormat
      ? formatJalaliNumericYmd(date, persianDigits: fa)
      : _formatJalaliWithConfig(config, date, fa);
  final hms = DateFormat(
    config.twelveHoursOn && !config.useSystemFormat
        ? DateFormat.HOUR_MINUTE_SECOND
        : DateFormat.HOUR24_MINUTE_SECOND,
    localeName,
  ).format(date);
  return '$ymd $hms';
}

String formatCustomFreqYmd(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getYMDFormatterForFreqChart(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  if (config.useSystemFormat || !config.isApplyFreqChart) {
    return formatJalaliNumericYmd(date, persianDigits: fa);
  }
  return _formatJalaliWithConfig(config, date, fa);
}

String formatCustomFreqYm(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getYMFormatterForFreqChart(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  final j = toJalali(date);
  if (config.useSystemFormat || !config.isApplyFreqChart) {
    return _formatDigits(
      '${j.year}/${j.month.toString().padLeft(2, '0')}',
      fa,
    );
  }
  final y = _formatDigits(j.year, fa);
  final m = config.useMonthWithName
      ? persianMonthName(j.month, latinFallback: !fa)
      : _formatDigits(
          config.useLeadingZero
              ? j.month.toString().padLeft(2, '0')
              : '${j.month}',
          fa,
        );
  final sep = config.splitChar.char;
  return config.ymdFormat == YearMonthDayFormtEnum.yearMonthDay
      ? '$y$sep$m'
      : '$m$sep$y';
}

String formatCustomFreqY(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getYFormatterForFreqChart(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  return _formatDigits(toJalali(date).year, fa);
}

String formatCustomHeatmapYm(
  CustomDateYmdHmsConfig config,
  DateTime date, [
  String? localeName,
  bool showYear = true,
]) {
  if (!isJalaliEnabled(localeName)) {
    return config.getYMFormatterForHeatmapCal(localeName).format(date);
  }
  final fa = isPersianLocale(localeName);
  final j = toJalali(date);
  if (config.useSystemFormat || !config.isApplyHeatmapCal) {
    return formatJalaliMonthYear(
      date,
      includeYear: showYear,
      persianDigits: fa,
      latinFallback: !fa,
    );
  }
  final y = _formatDigits(j.year, fa);
  final m = config.useMonthWithName
      ? persianMonthName(j.month, latinFallback: !fa)
      : _formatDigits(
          config.useLeadingZero
              ? j.month.toString().padLeft(2, '0')
              : '${j.month}',
          fa,
        );
  if (!showYear) return m;
  final sep = config.splitChar.char;
  return config.ymdFormat == YearMonthDayFormtEnum.yearMonthDay
      ? '$y$sep$m'
      : '$m$sep$y';
}

String _formatJalaliWithConfig(
  CustomDateYmdHmsConfig config,
  DateTime date,
  bool persianDigits,
) {
  final j = toJalali(date);
  final y = _formatDigits(j.year, persianDigits);
  final m = config.useMonthWithName
      ? persianMonthName(j.month, latinFallback: !persianDigits)
      : _formatDigits(
          config.useLeadingZero
              ? j.month.toString().padLeft(2, '0')
              : '${j.month}',
          persianDigits,
        );
  final d = _formatDigits(
    config.useLeadingZero ? j.day.toString().padLeft(2, '0') : '${j.day}',
    persianDigits,
  );
  final sep = config.splitChar.char;
  return switch (config.ymdFormat) {
    YearMonthDayFormtEnum.yearMonthDay => [y, m, d].join(sep),
    YearMonthDayFormtEnum.monthDayYear => [m, d, y].join(sep),
    YearMonthDayFormtEnum.dayMonthYear => [d, m, y].join(sep),
  };
}
