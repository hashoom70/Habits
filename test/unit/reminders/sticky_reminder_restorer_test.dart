// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mhabit/models/habit_reminder.dart';
import 'package:mhabit/reminders/sticky_reminder_restorer.dart';

void main() {
  group('isHabitReminderDueNow', () {
    const eight = TimeOfDay(hour: 8, minute: 30);

    test('daily reminder is due only after its time of day', () {
      const reminder = HabitReminder.daily(time: eight);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 8, 29)), false);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 8, 30)), true);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 23, 0)), true);
    });

    test('weekly reminder is due only on its weekdays', () {
      final reminder = HabitReminder.weekly(
        time: eight,
        extra: const [DateTime.wednesday],
      );
      // 2026-12-09 is a Wednesday, 2026-12-10 a Thursday.
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 12)), true);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 10, 12)), false);
    });

    test('monthly reminder is due only on its days of month', () {
      final reminder = HabitReminder.monthly(time: eight, extra: const [9, 20]);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 12)), true);
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 10, 12)), false);
    });

    test('unknown reminder type is never due', () {
      const reminder = HabitReminder(
        type: HabitReminderType.unknown,
        extra: [],
        time: eight,
      );
      expect(isHabitReminderDueNow(reminder, DateTime(2026, 12, 9, 12)), false);
    });
  });
}
