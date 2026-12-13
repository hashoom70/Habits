// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:convert';

/// A sticky reminder stays on the notification bar from its reminder time
/// until the "day" ends at this time, then it disappears by itself (also when
/// the habit was not logged). Change these two numbers to move the cut-off.
const int kStickyDayEndHour = 3;
const int kStickyDayEndMinute = 30;

/// A window that has less than this left is treated as already over.
const Duration kStickyMinLifetime = Duration(seconds: 30);

/// The first moment after [t] at which the day ends (03:30 by default).
DateTime stickyDeadlineAfter(DateTime t) {
  final sameDay = DateTime(
    t.year,
    t.month,
    t.day,
    kStickyDayEndHour,
    kStickyDayEndMinute,
  );
  if (sameDay.isAfter(t)) return sameDay;
  return DateTime(
    t.year,
    t.month,
    t.day + 1,
    kStickyDayEndHour,
    kStickyDayEndMinute,
  );
}

/// How long a sticky reminder that is shown at [shownAt] stays on screen:
/// until the next 03:30. Used as the notification's own timeout, so the
/// system removes it at 03:30 even when the app is closed.
Duration stickyLifetimeFrom(DateTime shownAt) {
  final left = stickyDeadlineAfter(shownAt).difference(shownAt);
  return left < kStickyMinLifetime ? kStickyMinLifetime : left;
}

/// [stickyLifetimeFrom] for the reminder that fires every day (or week) at
/// [hour]:[minute]; the lifetime is the same on every such day.
Duration stickyLifetimeForReminderTime(int hour, int minute, {DateTime? now}) {
  final base = now ?? DateTime.now();
  return stickyLifetimeFrom(
    DateTime(base.year, base.month, base.day, hour, minute),
  );
}

/// Whether [now] is still inside the window of the reminder whose time of day
/// is [hour]:[minute]: from the latest occurrence of that time until the next
/// 03:30 after it. Pure function so it can be unit tested.
bool isInStickyWindow(DateTime now, int hour, int minute) {
  var start = DateTime(now.year, now.month, now.day, hour, minute);
  if (start.isAfter(now)) {
    start = DateTime(now.year, now.month, now.day - 1, hour, minute);
  }
  return stickyDeadlineAfter(start).difference(now) >= kStickyMinLifetime;
}

/// Reads the reminder's time of day from a notification payload (its
/// `scheduledDate`). Returns `null` when the payload has none.
({int hour, int minute})? reminderTimeOfPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final json = jsonDecode(payload);
    if (json is! Map<String, dynamic>) return null;
    final raw = json['scheduledDate'];
    if (raw is! String) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return (hour: local.hour, minute: local.minute);
  } on FormatException {
    return null;
  }
}

/// Whether a sticky reminder that carries [payload] may still be put back on
/// screen at [now]. Without a readable time the answer is yes.
bool isPayloadInStickyWindow(String? payload, DateTime now) {
  final time = reminderTimeOfPayload(payload);
  if (time == null) return true;
  return isInStickyWindow(now, time.hour, time.minute);
}
