// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../logging/helper.dart';
import '../models/habit_reminder.dart';
import 'notification_channel.dart';
import 'notification_data.dart';
import 'sticky_reminder_restorer.dart' show isHabitReminderDueNow;

// ---------------------------------------------------------------------------
// "Ask again until the number is filled" (follow-up reminders)
//
// A numeric habit can be switched to "nag" mode in the settings. Its normal
// reminder stays exactly as it was; in addition, a few follow-up reminders are
// scheduled after it (every 30 min / 1 h / ... until the end of that day).
// They repeat every day on the OS side (like the normal reminder), so they
// keep coming even when the app is closed, and they are cancelled and moved
// to tomorrow as soon as the day's value is logged (the reminder refresh that
// already cancels the normal reminder does it).
// ---------------------------------------------------------------------------

const String kNagHabitUuidsPrefKey = 'pref_nag_habit_uuids';
const String kNagIntervalMinutesPrefKey = 'pref_nag_interval_minutes';
const int kDefaultNagIntervalMinutes = 60;
const List<int> kNagIntervalChoicesMinutes = [30, 60, 120, 180, 240];

/// Most follow-ups a habit gets in one day.
const int kMaxNagFollowUps = 12;

// Follow-up ids live in -0x3FF02000 .. -0x00002001: below the sync ids
// (-0x12FF .. -0x1000) and above the reserved habit range (-0x40000000).
const int _nagIdBase = -0x00002000;
const int _nagIdSlots = 16;
const int _nagIdHabitMod = 0x03FF0000;

/// Notification id of follow-up number [index] (1..[kMaxNagFollowUps]) of the
/// habit whose normal reminder id is [reminderId].
int nagFollowUpId(int reminderId, int index) {
  final habitPart = reminderId.abs() % _nagIdHabitMod;
  return _nagIdBase - habitPart * _nagIdSlots - index;
}

bool isNagFollowUpId(int id) =>
    id < _nagIdBase && id > -0x40000000;

class NagConfig {
  final Set<String> habitUuids;
  final int intervalMinutes;

  const NagConfig({required this.habitUuids, required this.intervalMinutes});

  bool contains(String uuid) => habitUuids.contains(uuid);
}

Future<NagConfig> readNagConfig({bool reload = false}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    final list = prefs.getStringList(kNagHabitUuidsPrefKey) ?? <String>[];
    final minutes = prefs.getInt(kNagIntervalMinutesPrefKey);
    return NagConfig(
      habitUuids: list.toSet(),
      intervalMinutes:
          (minutes != null && kNagIntervalChoicesMinutes.contains(minutes))
          ? minutes
          : kDefaultNagIntervalMinutes,
    );
  } on Object {
    return const NagConfig(
      habitUuids: <String>{},
      intervalMinutes: kDefaultNagIntervalMinutes,
    );
  }
}

Future<void> writeNagHabitUuids(Set<String> uuids) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(kNagHabitUuidsPrefKey, uuids.toList());
  } on Object {
    // Best effort.
  }
}

Future<void> writeNagIntervalMinutes(int minutes) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kNagIntervalMinutesPrefKey, minutes);
  } on Object {
    // Best effort.
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Follow-up times after [base]: every [intervalMinutes], at most [maxCount],
/// and only while they are still on the same calendar day as [base] (so the
/// phone is not asked during the night). Pure function.
List<DateTime> nagFollowUpTimes(
  DateTime base,
  int intervalMinutes, {
  int maxCount = kMaxNagFollowUps,
}) {
  if (intervalMinutes <= 0) return const <DateTime>[];
  final result = <DateTime>[];
  for (var k = 1; k <= maxCount; k++) {
    final at = base.add(Duration(minutes: intervalMinutes * k));
    if (!_sameDay(at, base)) break;
    result.add(at);
  }
  return result;
}

/// The moment each follow-up fires next. [nextBase] is the next time the
/// normal reminder comes (it may be tomorrow). When [todayBase] is given
/// (today's reminder time, already passed, value still missing) the follow-ups
/// that are still ahead today fire today instead of waiting for tomorrow.
/// Pure function: `index` is 1-based.
List<({int index, DateTime at})> computeNagFollowUps({
  required DateTime nextBase,
  DateTime? todayBase,
  required int intervalMinutes,
  required DateTime now,
  int maxCount = kMaxNagFollowUps,
}) {
  final slots = nagFollowUpTimes(
    nextBase,
    intervalMinutes,
    maxCount: maxCount,
  );
  final result = <({int index, DateTime at})>[];
  for (var i = 0; i < slots.length; i++) {
    var at = slots[i];
    if (todayBase != null) {
      final today = todayBase.add(Duration(minutes: intervalMinutes * (i + 1)));
      if (_sameDay(today, todayBase) && today.isAfter(now)) at = today;
    }
    result.add((index: i + 1, at: at));
  }
  return result;
}

/// Removes every follow-up of the habit (pending ones and the ones on screen).
/// Android only; never throws.
Future<void> cancelNagFollowUps(int reminderId) async {
  if (!Platform.isAndroid) return;
  final plugin = FlutterLocalNotificationsPlugin();
  for (var k = 1; k <= kMaxNagFollowUps; k++) {
    try {
      await plugin.cancel(id: nagFollowUpId(reminderId, k));
    } on Object {
      // Keep going: one failed id must not leave the others behind.
    }
  }
}

String _nagBody(String? quest) {
  final fa = PlatformDispatcher.instance.locale.languageCode.startsWith('fa');
  final head = fa
      ? 'مقدار امروز هنوز ثبت نشده'
      : "Today's value is still missing";
  final extra = quest?.trim() ?? '';
  return extra.isEmpty ? head : '$head — $extra';
}

/// Schedules the follow-ups of a habit again from scratch: the old ones are
/// removed first, so calling it repeatedly never piles notifications up.
///
/// [details] are the habit's normal reminder details; follow-ups get no
/// snooze button (they already come back by themselves) and remove
/// themselves before the next one arrives, so at most one is on screen.
/// [todayPending] says today's value is still missing. Returns how many were
/// scheduled. Android only; never throws.
Future<int> scheduleNagFollowUps({
  required int reminderId,
  required String uuid,
  required String title,
  String? quest,
  required HabitReminder reminder,
  required DateTime nextBase,
  required bool todayPending,
  required int intervalMinutes,
  required NotificationDetails details,
  DateTime? now,
}) async {
  if (!Platform.isAndroid) return 0;
  await cancelNagFollowUps(reminderId);
  try {
    final current = now ?? DateTime.now();
    final todayBase =
        (todayPending && isHabitReminderDueNow(reminder, current))
        ? DateTime(
            current.year,
            current.month,
            current.day,
            reminder.time.hour,
            reminder.time.minute,
          )
        : null;
    final slots = computeNagFollowUps(
      nextBase: nextBase,
      todayBase: todayBase,
      intervalMinutes: intervalMinutes,
      now: current,
    );
    if (slots.isEmpty) return 0;

    final DateTimeComponents? repeat = switch (reminder.type) {
      HabitReminderType.day => DateTimeComponents.time,
      HabitReminderType.week => DateTimeComponents.dayOfWeekAndTime,
      _ => null,
    };
    final body = _nagBody(quest);
    final plugin = FlutterLocalNotificationsPlugin();
    var count = 0;
    for (final slot in slots) {
      final data = NotificationData<String>(
        id: reminderId,
        type: NotificationDataType.habitReminder,
        title: title,
        body: body,
        channelId: NotificationChannelId.habitReminder,
        scheduledDate: slot.at,
        child: uuid,
      );
      Future<void> schedule(AndroidScheduleMode mode) => plugin.zonedSchedule(
        id: nagFollowUpId(reminderId, slot.index),
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(slot.at, tz.local),
        notificationDetails: details,
        androidScheduleMode: mode,
        matchDateTimeComponents: repeat,
        payload: payloadWithNumeric(data.toPayload(), true),
      );
      try {
        try {
          await schedule(AndroidScheduleMode.exactAllowWhileIdle);
        } on PlatformException {
          await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
        }
        count++;
      } on Object catch (e) {
        appLog.notify.warn(
          'scheduleNagFollowUps',
          ex: ['one follow-up failed', reminderId, slot.index],
          error: e,
        );
      }
    }
    return count;
  } on Object catch (e) {
    appLog.notify.warn(
      'scheduleNagFollowUps',
      ex: ['scheduling failed', reminderId],
      error: e,
    );
    return 0;
  }
}
