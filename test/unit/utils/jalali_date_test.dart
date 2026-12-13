// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter_test/flutter_test.dart';
import 'package:mhabit/utils/jalali_date.dart';

void main() {
  group('Jalali calendar conversion and leap years', () {
    test('handles Nowruz and leap-year Esfand 30 transitions accurately', () {
      // 1399 (leap): 1399-12-30 == 2021-03-20, 1400-01-01 == 2021-03-21
      expect(toJalali(DateTime(2021, 3, 20)), const JalaliDate(1399, 12, 30));
      expect(toJalali(DateTime(2021, 3, 21)), const JalaliDate(1400, 1, 1));
      expect(fromJalali(1399, 12, 30), DateTime(2021, 3, 20));
      expect(fromJalali(1400, 1, 1), DateTime(2021, 3, 21));

      // 1403 (leap): 1403-01-01 == 2024-03-20, 1403-12-30 == 2025-03-20
      expect(toJalali(DateTime(2024, 3, 20)), const JalaliDate(1403, 1, 1));
      expect(toJalali(DateTime(2025, 3, 20)), const JalaliDate(1403, 12, 30));
      expect(toJalali(DateTime(2025, 3, 21)), const JalaliDate(1404, 1, 1));
      expect(fromJalali(1403, 12, 30), DateTime(2025, 3, 20));
      expect(fromJalali(1404, 1, 1), DateTime(2025, 3, 21));

      // 1404 (non-leap): 1404-12-29 == 2026-03-20, 1405-01-01 == 2026-03-21
      expect(toJalali(DateTime(2026, 3, 20)), const JalaliDate(1404, 12, 29));
      expect(toJalali(DateTime(2026, 3, 21)), const JalaliDate(1405, 1, 1));
      expect(fromJalali(1404, 12, 29), DateTime(2026, 3, 20));
      expect(fromJalali(1405, 1, 1), DateTime(2026, 3, 21));

      // 1408 (leap): 1408-12-30 == 2030-03-20
      expect(toJalali(DateTime(2030, 3, 20)), const JalaliDate(1408, 12, 30));
      expect(toJalali(DateTime(2030, 3, 21)), const JalaliDate(1409, 1, 1));
    });

    test('identifies leap years and month lengths correctly', () {
      expect(isJalaliLeapYear(1399), isTrue);
      expect(isJalaliLeapYear(1400), isFalse);
      expect(isJalaliLeapYear(1403), isTrue);
      expect(isJalaliLeapYear(1404), isFalse);
      expect(isJalaliLeapYear(1408), isTrue);

      expect(jalaliMonthLength(1404, 1), 31);
      expect(jalaliMonthLength(1404, 6), 31);
      expect(jalaliMonthLength(1404, 7), 30);
      expect(jalaliMonthLength(1404, 11), 30);
      expect(jalaliMonthLength(1404, 12), 29);
      expect(jalaliMonthLength(1403, 12), 30);
    });

    test('roundtrips every day across multiple decades without drift', () {
      var d = DateTime.utc(2000, 1, 1);
      final end = DateTime.utc(2040, 12, 31);
      while (!d.isAfter(end)) {
        final j = toJalali(d);
        final back = fromJalali(j.year, j.month, j.day, utc: true);
        expect(back, d, reason: 'Failed roundtrip for $d -> $j');
        d = d.add(const Duration(days: 1));
      }
    });

    test('formats Persian months, weekdays, and digits', () {
      expect(persianMonthName(1), 'فروردین');
      expect(persianMonthName(12), 'اسفند');
      expect(persianWeekdayFullByIndex(DateTime.saturday), 'شنبه');
      expect(persianWeekdayFullByIndex(DateTime.friday), 'جمعه');
      expect(toPersianDigits('1405/01/09'), '۱۴۰۵/۰۱/۰۹');
    });
  });
}
