// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:typed_data' show Int32List;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'bg_trace.dart';
import 'notification_channel.dart';

/// Notification id of the "sticky test" notification. It lives in the
/// reserved debug range, so it can never collide with a habit reminder.
const int kStickyTestNotificationId = -0x00000042;

/// Action that removes the test notification (nothing else can: it is sticky).
const String kStickyTestCloseActionId = 'sticky_test_close';

/// Action that only proves a notification button reaches Dart in the
/// background (it writes a line to the trace shown in the status dialog).
const String kStickyTestPingActionId = 'sticky_test_ping';

const String _kFa = 'fa';
const String _kEn = 'en';

/// Notification details of the test: the very same ongoing / no-clear flags
/// and the same swipe callback a sticky habit reminder uses.
NotificationDetails? _stickyTestDetails({required bool fa}) {
  final base = NotificationChannelData().habitReminder.android;
  if (base == null) return null;
  return NotificationDetails(
    android: AndroidNotificationDetails(
      base.channelId,
      base.channelName,
      channelDescription: base.channelDescription,
      importance: base.importance,
      priority: base.priority,
      ongoing: true,
      autoCancel: false,
      additionalFlags: Int32List.fromList(const <int>[32]),
      dismissIsolate: NotificationDismissedIsolate.background,
      actions: [
        AndroidNotificationAction(
          kStickyTestPingActionId,
          fa ? 'آزمایش دکمه' : 'Test button',
          cancelNotification: false,
        ),
        AndroidNotificationAction(
          kStickyTestCloseActionId,
          fa ? 'بستن آزمایش' : 'Close test',
          cancelNotification: true,
        ),
      ],
    ),
  );
}

String _title(bool fa) => fa ? 'آزمایش اعلان چسبناک' : 'Sticky notification test';

String _body(bool fa) => fa
    ? 'این اعلان را بکش. اگر چسبندگی کار کند چند ثانیه بعد دوباره برمی‌گردد. برای حذف، دکمه‌ی «بستن آزمایش» را بزن.'
    : 'Swipe this away. If stickiness works it comes back in a few seconds. Use "Close test" to remove it.';

/// Shows the sticky test notification now. Returns `false` when it could not
/// be posted (for example notifications are not allowed).
Future<bool> showStickyTestNotification({required bool fa}) async {
  final details = _stickyTestDetails(fa: fa);
  if (details == null) return false;
  try {
    await FlutterLocalNotificationsPlugin().show(
      id: kStickyTestNotificationId,
      title: _title(fa),
      body: _body(fa),
      notificationDetails: details,
      payload: fa ? _kFa : _kEn,
    );
    return true;
  } on Object {
    return false;
  }
}

/// Schedules the sticky test notification one minute from now (also checks
/// that the phone delivers scheduled reminders on time).
Future<bool> scheduleStickyTestNotification({required bool fa}) async {
  final details = _stickyTestDetails(fa: fa);
  if (details == null) return false;
  final plugin = FlutterLocalNotificationsPlugin();
  final scheduledAt = tz.TZDateTime.now(tz.local).add(
    const Duration(minutes: 1),
  );
  Future<void> schedule(AndroidScheduleMode mode) => plugin.zonedSchedule(
    id: kStickyTestNotificationId,
    title: _title(fa),
    body: _body(fa),
    scheduledDate: scheduledAt,
    notificationDetails: details,
    androidScheduleMode: mode,
    payload: fa ? _kFa : _kEn,
  );
  try {
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on Object {
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
    return true;
  } on Object {
    return false;
  }
}

/// Handles the plugin's background callback for the test notification: a swipe
/// posts it again (exactly what happens to a sticky habit reminder).
///
/// The caller must have read the package info (`AppInfo().initPackageOnly()`)
/// in this isolate first: the channel id is built from the package name.
Future<void> handleStickyTestResponse(NotificationResponse response) async {
  if (response.notificationResponseType !=
      NotificationResponseType.notificationDismissed) {
    if (response.actionId == kStickyTestPingActionId) {
      await traceBackground('ping: the button reached Dart');
    }
    return;
  }
  final fa = response.payload != _kEn;
  final details = _stickyTestDetails(fa: fa);
  if (details == null) return;
  try {
    await FlutterLocalNotificationsPlugin().show(
      id: kStickyTestNotificationId,
      title: _title(fa),
      body: _body(fa),
      notificationDetails: details,
      payload: response.payload ?? _kFa,
    );
  } on Object {
    // Nothing else to do: the test is only a diagnostic.
  }
}
