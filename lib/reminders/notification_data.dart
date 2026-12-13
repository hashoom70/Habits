// Copyright 2023 Fries_I23
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:convert';

import 'package:json_annotation/json_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_channel.dart';

part 'notification_data.g.dart';

/// Action id of the "done" button shown on habit reminder notifications.
const habitReminderDoneActionId = 'habit_reminder_done';
const habitReminderNotDoneActionId = 'habit_reminder_not_done';
const habitReminderSkipActionId = 'habit_reminder_skip';
const habitReminderValueActionId = 'habit_reminder_value';
const habitReminderSnoozeActionId = 'habit_reminder_snooze';

@JsonEnum(valueField: "id")
enum NotificationDataType {
  debug(id: 1),
  habitReminder(id: 2),
  appReminder(id: 3),
  appDebugger(id: 4),
  appSync(id: 5);

  final int id;

  const NotificationDataType({required this.id});
}

@JsonSerializable(genericArgumentFactories: true)
class NotificationData<T> {
  final int id;
  final NotificationDataType type;
  final String title;
  final String? body;
  final NotificationChannelId channelId;
  final DateTime? scheduledDate;
  final T? child;

  NotificationData({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.channelId,
    this.scheduledDate,
    this.child,
  });

  factory NotificationData.fromPayload(String json) {
    final j = jsonDecode(json);
    return _$NotificationDataFromJson(j, (_) => _decodeChildFromPayload(j));
  }

  static dynamic _decodeChildFromPayload(Map<String, Object?>? json) {}

  String toPayload() {
    return jsonEncode(_$NotificationDataToJson(this, _encodeChildFromPayload));
  }

  String? _encodeChildFromPayload(T value) => value?.toString();

  @override
  String toString() {
    return toPayload();
  }
}

/// Parses a typed number; accepts Persian/Arabic digits and `,` `٫` `،`.
double? parseHabitNumberInput(String? raw) {
  if (raw == null) return null;
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  var text = raw.trim();
  for (var i = 0; i < 10; i++) {
    text = text.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
  }
  text = text.replaceAll(RegExp('[,٫،]'), '.');
  final value = double.tryParse(text);
  return (value == null || value.isNaN || value.isInfinite || value < 0)
      ? null
      : value;
}

const String _kBackgroundRecordDirtyKey = 'habit_bg_record_dirty';

/// Marks that a background notification isolate updated the SQLite database
/// so the foreground UI reloads on resume.
Future<void> markBackgroundRecordDirty() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBackgroundRecordDirtyKey, true);
  } on Object {
    // Ignore preference storage errors in background isolate.
  }
}

/// Returns `true` and clears the flag if a background notification isolate
/// modified a habit record since the last foreground refresh.
Future<bool> consumeBackgroundRecordDirty() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final dirty = prefs.getBool(_kBackgroundRecordDirtyKey) ?? false;
    if (dirty) {
      await prefs.remove(_kBackgroundRecordDirtyKey);
    }
    return dirty;
  } on Object {
    return false;
  }
}

/// Normalizes optional inline skip reason text from a notification action.
String? normalizeHabitSkipReason(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed == 'بدون دلیل' ||
      trimmed.toLowerCase() == 'no reason') {
    return null;
  }
  return trimmed;
}


const String kStickyNotificationsPrefKey = 'pref_sticky_notifications';
const String kSnoozeIntervalMinutesPrefKey = 'pref_snooze_interval_minutes';
const int kDefaultSnoozeIntervalMinutes = 60;
const List<int> kSnoozeIntervalChoicesMinutes = [5, 10, 15, 30, 60, 120];

/// Snooze delay of the reminder "تعویق" button (Loop: pref_snooze_interval).
Future<int> readSnoozeIntervalMinutes({bool reload = false}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    final v = prefs.getInt(kSnoozeIntervalMinutesPrefKey);
    return (v != null && kSnoozeIntervalChoicesMinutes.contains(v))
        ? v
        : kDefaultSnoozeIntervalMinutes;
  } on Object {
    return kDefaultSnoozeIntervalMinutes;
  }
}

const String _kReminderDismissedDayPrefix = 'habit_reminder_dismissed_day_';
const String _kReminderSnoozedUntilPrefix = 'habit_reminder_snoozed_until_';

Future<bool> readStickyNotificationsEnabled({bool reload = false}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    return prefs.getBool(kStickyNotificationsPrefKey) ?? false;
  } on Object {
    return false;
  }
}

Future<void> markHabitReminderDismissedToday(
  int notificationId,
  int epochDay,
) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_kReminderDismissedDayPrefix$notificationId', epochDay);
    await prefs.remove('$_kReminderSnoozedUntilPrefix$notificationId');
  } on Object {
    // Ignore preference storage errors.
  }
}

Future<bool> isHabitReminderDismissedToday(
  int notificationId,
  int epochDay, {
  bool reload = false,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    return prefs.getInt('$_kReminderDismissedDayPrefix$notificationId') == epochDay;
  } on Object {
    return false;
  }
}

Future<void> markHabitReminderSnoozedUntil(
  int notificationId,
  DateTime until,
) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      '$_kReminderSnoozedUntilPrefix$notificationId',
      until.millisecondsSinceEpoch,
    );
  } on Object {
    // Ignore preference storage errors.
  }
}

Future<bool> isHabitReminderSnoozed(
  int notificationId,
  DateTime now, {
  bool reload = false,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    final untilMs = prefs.getInt('$_kReminderSnoozedUntilPrefix$notificationId');
    if (untilMs == null) return false;
    if (now.millisecondsSinceEpoch < untilMs) return true;
    await prefs.remove('$_kReminderSnoozedUntilPrefix$notificationId');
    return false;
  } on Object {
    return false;
  }
}

Future<void> clearHabitReminderSuppression(int notificationId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_kReminderDismissedDayPrefix$notificationId');
    await prefs.remove('$_kReminderSnoozedUntilPrefix$notificationId');
  } on Object {
    // Ignore preference storage errors.
  }
}

bool isHabitValueSkipInput(String? raw) {
  if (raw == null) return false;
  final normalized = raw.trim().toLowerCase();
  return normalized == 'skip' ||
      normalized == 'رد کردن' ||
      normalized == 'رد کردن (skip)';
}

bool isHabitNotDoneInput(String? raw) {
  if (raw == null) return false;
  final normalized = raw.trim().toLowerCase();
  return normalized == 'not done' || normalized == 'انجام نشد';
}

/// Payload key that tells the background handler whether the habit takes a
/// number (its buttons differ), so a re-posted reminder keeps the right ones
/// without opening the database.
const String kPayloadNumericKey = 'numeric';

/// Returns [payload] with the "quantity habit" flag added.
String payloadWithNumeric(String payload, bool numeric) {
  try {
    final json = jsonDecode(payload);
    if (json is Map<String, dynamic>) {
      json[kPayloadNumericKey] = numeric;
      return jsonEncode(json);
    }
  } on FormatException {
    // Keep the payload as it is.
  }
  return payload;
}

/// Whether [payload] was written for a quantity habit.
bool payloadIsNumeric(String? payload) {
  if (payload == null || payload.isEmpty) return false;
  try {
    final json = jsonDecode(payload);
    return json is Map<String, dynamic> && json[kPayloadNumericKey] == true;
  } on FormatException {
    return false;
  }
}
