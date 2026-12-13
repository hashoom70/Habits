// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:io' show Platform;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../logging/helper.dart';
import '../models/habit_reminder.dart';
import '../models/habit_summary.dart';
import 'notification_channel.dart';
import 'notification_data.dart';
import 'notification_id_range.dart';
import 'sticky_window.dart';

/// Whether a reminder configured as [reminder] has already come due on [now]
/// (today is one of its days and its time of day has passed).
///
/// Pure function, so it can be unit tested without any plugin.
bool isHabitReminderDueNow(HabitReminder reminder, DateTime now) {
  switch (reminder.type) {
    case HabitReminderType.unknown:
      return false;
    case HabitReminderType.week:
      if (!reminder.extra.contains(now.weekday)) return false;
    case HabitReminderType.month:
      if (!reminder.extra.contains(now.day)) return false;
    case HabitReminderType.day:
    case HabitReminderType.whenNeeded:
      break;
  }
  final dueAt = DateTime(
    now.year,
    now.month,
    now.day,
    reminder.time.hour,
    reminder.time.minute,
  );
  if (now.isBefore(dueAt)) return false;
  // A reminder that was set between midnight and 03:30 is over at 03:30.
  return stickyDeadlineAfter(dueAt).difference(now) >= kStickyMinLifetime;
}

/// Shows a habit's sticky reminder again when it is already due today, the
/// habit is still not logged and the notification is no longer on screen
/// (it was swiped away, the phone killed the alarm, ...).
///
/// The caller decides whether the habit still needs a reminder today (not
/// logged, not dismissed, not snoozed, sticky enabled). Returns `true` when a
/// notification was posted. Android only; never throws.
Future<bool> restoreStickyHabitReminder({
  required int notificationId,
  required String habitUuid,
  required String name,
  String? quest,
  required HabitReminder reminder,
  required NotificationDetails baseDetails,
  required bool numeric,
  num? defaultGoal,
  DateTime? now,
}) async {
  if (!Platform.isAndroid) return false;
  final current = now ?? DateTime.now();
  if (!isHabitReminderDueNow(reminder, current)) return false;
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    final active = await plugin.getActiveNotifications();
    if (active.any((item) => item.id == notificationId)) return false;

    final data = NotificationData<String>(
      id: notificationId,
      type: NotificationDataType.habitReminder,
      title: name,
      body: quest,
      channelId: NotificationChannelId.habitReminder,
      // The reminder's own time of day: later swipes are judged against it.
      scheduledDate: DateTime(
        current.year,
        current.month,
        current.day,
        reminder.time.hour,
        reminder.time.minute,
      ),
      child: habitUuid,
    );
    await plugin.show(
      id: notificationId,
      title: name,
      body: quest,
      notificationDetails: habitReminderDetailsFor(
        baseDetails,
        numeric: numeric,
        sticky: true,
        defaultGoal: defaultGoal,
        onlyAlertOnce: true,
        silent: true,
        // Stays until 03:30, then the system removes it by itself.
        timeoutAfter: stickyLifetimeFrom(current),
      ),
      payload: payloadWithNumeric(data.toPayload(), numeric),
    );
    return true;
  } on Object catch (e) {
    appLog.notify.warn(
      'restoreStickyHabitReminder',
      ex: ['restore failed', notificationId],
      error: e,
    );
    return false;
  }
}

/// Loop's `NotificationTray.reshowAll()`: after the "sticky" option changed,
/// every habit reminder that is on screen right now is posted again with the
/// new behaviour. Turning the option off makes the visible reminders
/// swipeable at once; turning it on makes them stick at once.
///
/// Posts silently and keeps the title, body and payload of the notification
/// that is shown. Returns how many were posted. Android only; never throws.
Future<int> reshowActiveHabitReminders({
  required Iterable<HabitSummaryData> habits,
  required NotificationDetails baseDetails,
  required bool sticky,
}) async {
  if (!Platform.isAndroid) return 0;
  var count = 0;
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    final active = await plugin.getActiveNotifications();
    final shownById = <int, ActiveNotification>{};
    for (final item in active) {
      final id = item.id;
      if (id != null) shownById[id] = item;
    }
    if (shownById.isEmpty) return 0;
    for (final habit in habits) {
      if (habit.reminder == null) continue;
      final reminderId = getHabitReminderId(habit.id);
      final shown = shownById[reminderId];
      if (shown == null) continue;
      final now = DateTime.now();
      final time = habit.reminder!.time;
      // A leftover from an earlier day (its window is over) stays as it is.
      if (sticky && !isInStickyWindow(now, time.hour, time.minute)) continue;
      await plugin.show(
        id: reminderId,
        title: shown.title ?? habit.name,
        body: shown.body ?? habit.reminderQuest,
        notificationDetails: habitReminderDetailsFor(
          baseDetails,
          numeric: habit.dailyGoal != 1 || habit.dailyGoalExtra != null,
          sticky: sticky,
          defaultGoal: habit.habitOkValue,
          onlyAlertOnce: true,
          silent: true,
          timeoutAfter: sticky ? stickyLifetimeFrom(now) : null,
        ),
        payload: shown.payload,
      );
      count++;
    }
  } on Object catch (e) {
    appLog.notify.warn(
      'reshowActiveHabitReminders',
      ex: ['reshow failed', sticky],
      error: e,
    );
  }
  return count;
}

/// Schedules a one-off habit notification at [scheduledAt] (a snoozed reminder).
///
/// Exact when the phone allows it, so the reminder comes back at the chosen
/// time even in Doze; otherwise inexact.
Future<void> scheduleHabitReminderAt({
  required int id,
  required String title,
  String? body,
  required tz.TZDateTime scheduledAt,
  required NotificationDetails details,
  String? payload,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  Future<void> schedule(AndroidScheduleMode mode) => plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: scheduledAt,
    notificationDetails: details,
    androidScheduleMode: mode,
    payload: payload,
  );
  try {
    await schedule(AndroidScheduleMode.exactAllowWhileIdle);
  } on PlatformException {
    await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}
