// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter/services.dart';

const _channel = MethodChannel('mhabit/sticky_notification');

/// What the phone currently allows for habit reminders, as reported by the
/// Android side. Used by the settings page to show which layer is missing
/// when a reminder never shows up.
class StickyEnvironmentStatus {
  /// Notifications are allowed for the app at all.
  final bool notificationsEnabled;

  /// Exact alarms are allowed (reminders fire on time, even in Doze).
  final bool exactAlarmsAllowed;

  /// The app is exempt from battery optimisation (not killed in background).
  final bool ignoringBatteryOptimizations;

  final int sdkInt;

  const StickyEnvironmentStatus({
    required this.notificationsEnabled,
    required this.exactAlarmsAllowed,
    required this.ignoringBatteryOptimizations,
    required this.sdkInt,
  });

  /// Android 14+ lets users swipe away even "ongoing" notifications.
  bool get systemAllowsSwipe => sdkInt >= 34;
}

Future<T?> _invoke<T>(String method, [Object? arguments]) async {
  try {
    return await _channel.invokeMethod<T>(method, arguments);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

/// Reads the reminder-related system status, or `null` when it cannot be read
/// (for example on a platform other than Android).
Future<StickyEnvironmentStatus?> readStickyEnvironmentStatus() async {
  final raw = await _invoke<Map<Object?, Object?>>('status');
  if (raw == null) return null;
  bool flag(String key) => raw[key] == true;
  final sdk = raw['sdkInt'];
  return StickyEnvironmentStatus(
    notificationsEnabled: flag('notificationsEnabled'),
    exactAlarmsAllowed: flag('exactAlarmsAllowed'),
    ignoringBatteryOptimizations: flag('ignoringBatteryOptimizations'),
    sdkInt: sdk is int ? sdk : 0,
  );
}

/// Opens the system page of one notification channel (sound, vibration, ...).
Future<void> openHabitChannelSettings(String channelId) =>
    _invoke<void>('openChannelSettings', <String, Object?>{
      'channelId': channelId,
    });

Future<void> openAppNotificationSettings() =>
    _invoke<void>('openAppNotificationSettings');

/// Opens the system "App info" page of this app.
Future<void> openAppDetailsSettings() => _invoke<void>('openAppDetails');

Future<void> openExactAlarmSettings() => _invoke<void>('openExactAlarmSettings');

Future<void> openBatteryOptimizationSettings() =>
    _invoke<void>('openBatterySettings');

/// Shows the system's own one-tap dialog that lets the app run in the
/// background without battery restriction (no settings page to visit).
///
/// Returns `true` when the dialog was opened, `false` when the app is
/// already exempt, the phone has no such dialog, or this is not Android.
Future<bool> requestIgnoreBatteryOptimizations() async =>
    (await _invoke<bool>('requestIgnoreBatteryOptimizations')) ?? false;
