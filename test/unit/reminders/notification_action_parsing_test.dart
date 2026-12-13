// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhabit/reminders/habit_notification_launcher.dart';
import 'package:mhabit/reminders/notification_channel.dart';
import 'package:mhabit/reminders/notification_data.dart';

void main() {
  group('Notification input parsing & action layout', () {
    test('parseHabitNumberInput supports ASCII, Persian, Arabic digits & separators', () {
      expect(parseHabitNumberInput('42'), 42);
      expect(parseHabitNumberInput('۱۲'), 12);
      expect(parseHabitNumberInput('۱۲٫۵'), 12.5);
      expect(parseHabitNumberInput('۳،۲۵'), 3.25);
      expect(parseHabitNumberInput('٠١٢'), 12);
      expect(parseHabitNumberInput('-5'), isNull);
      expect(parseHabitNumberInput('abc'), isNull);
      expect(parseHabitNumberInput('  '), isNull);
    });

    test('normalizeHabitSkipReason trims and drops empty/placeholder choices', () {
      expect(normalizeHabitSkipReason(null), isNull);
      expect(normalizeHabitSkipReason('   '), isNull);
      expect(normalizeHabitSkipReason('بدون دلیل'), isNull);
      expect(normalizeHabitSkipReason('No reason'), isNull);
      expect(normalizeHabitSkipReason('  کمبود وقت  '), 'کمبود وقت');
    });

    test('isHabitValueSkipInput and isHabitNotDoneInput recognize Persian & English chips', () {
      expect(isHabitValueSkipInput('رد کردن (Skip)'), isTrue);
      expect(isHabitValueSkipInput('Skip'), isTrue);
      expect(isHabitValueSkipInput('12'), isFalse);
      expect(isHabitNotDoneInput('انجام نشد'), isTrue);
      expect(isHabitNotDoneInput('Not done'), isTrue);
      expect(isHabitNotDoneInput('Skip'), isFalse);
    });

    test('habitReminderActions builds three plain buttons (no reply box)', () {
      final plainActions = habitReminderActions(numeric: false, languageCode: 'fa');
      expect(plainActions.map((a) => a.id).toList(), [
        habitReminderDoneActionId,
        habitReminderNotDoneActionId,
        habitReminderSnoozeActionId,
      ]);
      expect(plainActions.every((a) => a.inputs.isEmpty), isTrue);

      final numericActions = habitReminderActions(
        numeric: true,
        defaultGoal: 8,
        languageCode: 'fa',
      );
      expect(numericActions.map((a) => a.id).toList(), [
        habitReminderValueActionId,
        habitReminderNotDoneActionId,
        habitReminderSnoozeActionId,
      ]);
      // "Enter" opens the app (the record dialog with the note box).
      expect(numericActions[0].showsUserInterface, isTrue);
      expect(numericActions.every((a) => a.inputs.isEmpty), isTrue);

      final noSnooze = habitReminderActions(
        numeric: false,
        languageCode: 'fa',
        snooze: false,
      );
      expect(noSnooze.map((a) => a.id).toList(), [
        habitReminderDoneActionId,
        habitReminderNotDoneActionId,
      ]);
    });

    test('payloadWithNumeric marks the habit kind and keeps the payload', () {
      final payload = jsonEncode({'id': 7, 'title': 'Sleep', 'child': 'u'});
      expect(payloadIsNumeric(payload), isFalse);
      final marked = payloadWithNumeric(payload, true);
      expect(payloadIsNumeric(marked), isTrue);
      expect((jsonDecode(marked) as Map)['child'], 'u');
      expect(payloadIsNumeric(payloadWithNumeric(payload, false)), isFalse);
      expect(payloadIsNumeric(null), isFalse);
      expect(payloadIsNumeric('not json'), isFalse);
    });

    test('HabitNotificationRequest.tryParse extracts payload UUID, action input, and dismissal type', () {
      final payload = jsonEncode({
        'id': 1001,
        'type': NotificationDataType.habitReminder.id,
        'title': 'Water',
        'child': 'habit-uuid-123',
      });
      final req = HabitNotificationRequest.tryParse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: 1001,
          actionId: habitReminderSkipActionId,
          input: 'خستگی',
          payload: payload,
        ),
      );
      expect(req, isNotNull);
      expect(req!.uuid, 'habit-uuid-123');
      expect(req.actionId, habitReminderSkipActionId);
      expect(req.input, 'خستگی');

      final dismissed = HabitNotificationRequest.tryParse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.notificationDismissed,
          id: 1001,
          payload: payload,
        ),
      );
      expect(dismissed, isNotNull);
      expect(
        dismissed!.responseType,
        NotificationResponseType.notificationDismissed,
      );
      expect(dismissed.uuid, 'habit-uuid-123');
    });
  });
}
