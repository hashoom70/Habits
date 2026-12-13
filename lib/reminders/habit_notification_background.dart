// Copyright 2026 mhabit fork contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../common/app_info.dart';
import '../logging/logger_manager.dart';
import '../models/_habit_repo_actions/change_record_status_action.dart';
import '../models/habit_date.dart';
import '../models/habit_form.dart';
import '../providers/workflow/app_notify_config.dart';
import '../providers/workflow/habits_manager.dart';
import '../storage/db_helper_provider.dart';
import '../storage/profile/handlers/app_notify_config.dart';
import '../storage/profile/handlers/sticky_notifications.dart';
import '../storage/profile_provider.dart';
import '../utils/local_timezone.dart';
import 'bg_trace.dart';
import 'habit_notification_launcher.dart';
import 'nag_reminders.dart' show isNagFollowUpId;
import 'notification_channel.dart';
import 'notification_data.dart';
import 'notification_id_range.dart';
import 'notification_service.dart';
import 'sticky_reminder_restorer.dart';
import 'sticky_self_test.dart';
import 'sticky_window.dart';

/// Runs the buttons and sticky dismissal handling of a habit reminder in a
/// background isolate, so the app does not have to open.
///
/// A swipe on a sticky reminder arrives here as a "dismissed" response (the
/// plugin attaches a delete intent to it), exactly like Loop's `onDismiss`,
/// and the reminder is posted again.
///
/// Every step is written to a small trace ([traceBackground]) that the sticky
/// status dialog shows, so a button that seems to do nothing can be followed
/// up to the step where it stopped.
@pragma('vm:entry-point')
Future<void> habitNotificationBackgroundTap(
  NotificationResponse response,
) async {
  _tapClock
    ..reset()
    ..start();
  await traceBackground(
    'recv action=${response.actionId ?? '-'} '
    'type=${response.notificationResponseType.name} id=${response.id}',
  );
  try {
    await _handleBackgroundResponse(response);
  } on Object catch (e) {
    await traceBackground('crashed +${_tapClock.elapsedMilliseconds}ms: $e');
  }
}

/// Time since the button was received (shown in the trace).
final Stopwatch _tapClock = Stopwatch();

/// Runs [body] for at most [timeout]; the outcome is traced with its time,
/// and a failure or a hang does not stop the next step.
Future<bool> _step(
  String name,
  Future<void> Function() body, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  try {
    await body().timeout(timeout);
    await traceBackground('$name ok +${_tapClock.elapsedMilliseconds}ms');
    return true;
  } on Object catch (e) {
    await traceBackground(
      '$name failed +${_tapClock.elapsedMilliseconds}ms: $e',
    );
    return false;
  }
}

Future<void> _handleBackgroundResponse(NotificationResponse response) async {
  // The package name is all the notification channel ids need, so only that
  // is read first (the full AppInfo.init also talks to the system UI, which
  // can wait forever in this isolate).
  await _step('package', () => AppInfo().initPackageOnly());

  if (response.id == kStickyTestNotificationId) {
    await handleStickyTestResponse(response);
    await traceBackground(
      'sticky test handled +${_tapClock.elapsedMilliseconds}ms',
    );
    return;
  }
  final request = HabitNotificationRequest.tryParse(response);
  if (request == null) {
    await traceBackground('not a habit reminder');
    return;
  }
  final isDismissed =
      response.notificationResponseType ==
      NotificationResponseType.notificationDismissed;
  final actionId = request.actionId;
  if (!isDismissed && actionId == null) return;

  // A swiped sticky reminder comes back first, at once, from what the
  // notification itself carries (Loop does the same in its native
  // `onDismiss`), before anything slower is set up. The database step below
  // then only corrects the buttons for a quantity habit, or takes the
  // reminder away again when the habit has been logged in the meantime (for
  // example by sync).
  if (isDismissed) await _repostWithoutDatabase(request);

  await _step('notify', () async {
    await NotificationService().init();
  });
  await _step('timezone', () async {
    await LocalTimeZoneManager().init();
  });

  // "Not done" and "Snooze" need nothing but the payload and the preferences,
  // so they take effect right away; the database step below only completes
  // them (for example re-registering the repeating reminder).
  if (!isDismissed &&
      (actionId == habitReminderNotDoneActionId ||
          actionId == habitReminderSnoozeActionId ||
          isHabitNotDoneInput(request.input))) {
    await _step('quick', () => _fallbackWithoutDatabase(request, actionId!));
  }

  await _step('logger', () async {
    await AppLoggerMananger().init();
  });

  var finished = false;
  String? failure;
  try {
    finished = await _runWithDatabase(
      request,
      actionId: actionId,
      isDismissed: isDismissed,
    );
    if (!finished) await traceBackground('database could not be opened');
  } on Object catch (e) {
    failure = '$e';
    await traceBackground('database step failed: $e');
    try {
      AppLoggerMananger().notify.warn(
        'habitNotificationBackgroundTap',
        ex: ['background handling failed', request.key],
        error: e,
      );
    } on Object {
      // The logger may not be ready in this isolate.
    }
  }
  if (!finished && !isDismissed && actionId == habitReminderDoneActionId) {
    // Logging a value needs the database; there is no honest shortcut.
    await _postBackgroundError(failure ?? 'database unavailable');
  }
  await traceBackground(
    '${finished ? 'done' : 'ended'} +${_tapClock.elapsedMilliseconds}ms',
  );
}

/// Shows why a button could not do its job, so it never fails silently. The
/// reminder itself stays, and tapping it opens the record dialog.
Future<void> _postBackgroundError(String text) async {
  try {
    final base = NotificationChannelData().habitReminder.android;
    if (base == null) return;
    await FlutterLocalNotificationsPlugin().show(
      id: -0x00000043,
      title: 'دکمه انجام نشد',
      body: 'ثبت از روی اعلان ناموفق بود؛ روی اعلان بزنید و از داخل برنامه ثبت کنید. ($text)',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          base.channelId,
          base.channelName,
          channelDescription: base.channelDescription,
          importance: base.importance,
          priority: base.priority,
        ),
      ),
    );
  } on Object catch (e) {
    await traceBackground('error notification failed: $e');
  }
}

/// "Not done" and "Snooze" from the notification itself when the database
/// cannot be opened: everything they need is in the payload and the
/// preferences.
Future<void> _fallbackWithoutDatabase(
  HabitNotificationRequest request,
  String actionId,
) async {
  final id = request.notificationId;
  if (id == null) return;
  final plugin = FlutterLocalNotificationsPlugin();
  final sticky = await readStickyNotificationsEnabled(reload: true);
  final numeric = payloadIsNumeric(request.payload);
  final isNotDone =
      actionId == habitReminderNotDoneActionId ||
      isHabitNotDoneInput(request.input);
  if (isNotDone) {
    await markHabitReminderDismissedToday(id, HabitDate.now().epochDay);
    await plugin.cancel(id: id);
    final shownId = request.shownNotificationId;
    if (shownId != null && shownId != id) await plugin.cancel(id: shownId);
    // Cancelling also removed the repeating schedule; until the app refreshes
    // its reminders the next day is covered by a single one-shot.
    final time = reminderTimeOfPayload(request.payload);
    if (time != null) {
      final now = tz.TZDateTime.now(tz.local);
      final tomorrow = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + 1,
        time.hour,
        time.minute,
      );
      final (title, body) = _extractTitleBody(request, '', null);
      if (title.isNotEmpty) {
        await scheduleHabitReminderAt(
          id: id,
          title: title,
          body: body,
          scheduledAt: tomorrow,
          details: habitReminderDetailsFor(
            NotificationChannelData().habitReminder,
            numeric: numeric,
            sticky: sticky,
            timeoutAfter: sticky
                ? stickyLifetimeForReminderTime(time.hour, time.minute)
                : null,
          ),
          payload: request.payload,
        );
      }
    }
    await traceBackground('fallback: not done saved');
    return;
  }
  if (actionId == habitReminderSnoozeActionId) {
    final (title, body) = _extractTitleBody(request, '', null);
    if (title.isEmpty) {
      await traceBackground('fallback: snooze has no title');
      return;
    }
    final minutes = await readSnoozeIntervalMinutes(reload: true);
    final until = tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes));
    await markHabitReminderSnoozedUntil(id, until);
    await plugin.cancel(id: id);
    await scheduleHabitReminderAt(
      id: id,
      title: title,
      body: body,
      scheduledAt: until,
      details: habitReminderDetailsFor(
        NotificationChannelData().habitReminder,
        numeric: numeric,
        sticky: sticky,
        timeoutAfter: sticky
            ? stickyLifetimeFrom(
                DateTime.fromMillisecondsSinceEpoch(until.millisecondsSinceEpoch),
              )
            : null,
      ),
      payload: request.payload,
    );
    await traceBackground('fallback: snoozed $minutes min');
    return;
  }
  await traceBackground('fallback: nothing for $actionId');
}

/// Returns `false` when the profile or the database could not be opened.
Future<bool> _runWithDatabase(
  HabitNotificationRequest request, {
  required String? actionId,
  required bool isDismissed,
}) async {
  final profile = ProfileViewModel([
    AppNotifyConfigProfileHandler.new,
    StickyNotificationsProfileHandler.new,
  ]);
  if (!await profile.init()) return false;
  final notifyConfig = AppNotifyConfigAccess()..updateProfile(profile);
  final stickyEnabled =
      await readStickyNotificationsEnabled(reload: true) ||
      (profile.getHandler<StickyNotificationsProfileHandler>()?.get() ?? false);

  final database = DBHelperViewModel();
  var opened = false;
  try {
    opened = await database.init();
    if (!opened) return false;
    final habits = HabitsManager()
      ..attachNotifyConfig(notifyConfig)
      ..updateDBHelper(database)
      ..setNotificationChannelData(NotificationChannelData());
    await _apply(
      habits,
      request,
      actionId: actionId,
      isDismissed: isDismissed,
      stickyEnabled: stickyEnabled,
    );
    return true;
  } finally {
    if (opened) await database.local.db.close();
    database.dispose();
  }
}

/// Posts a swiped sticky reminder again without looking at the database.
///
/// A reminder that was logged, skipped or snoozed from the app is cancelled by
/// the app itself, which never counts as a swipe, so a swipe always means the
/// habit is still open. Only what is kept in the preferences is checked.
Future<void> _repostWithoutDatabase(HabitNotificationRequest request) async {
  final notificationId = request.notificationId;
  if (notificationId == null) return;
  try {
    if (!await readStickyNotificationsEnabled(reload: true)) return;
    // After 03:30 the reminder's day is over: it stays gone.
    if (!isPayloadInStickyWindow(request.payload, DateTime.now())) return;
    if (await isHabitReminderDismissedToday(
      notificationId,
      HabitDate.now().epochDay,
      reload: true,
    )) {
      return;
    }
    if (await isHabitReminderSnoozed(
      notificationId,
      DateTime.now(),
      reload: true,
    )) {
      return;
    }
    final (title, body) = _extractTitleBody(request, '', null);
    if (title.isEmpty) return;
    final shownId = request.shownNotificationId ?? notificationId;
    await FlutterLocalNotificationsPlugin().show(
      id: shownId,
      title: title,
      body: body,
      notificationDetails: habitReminderDetailsFor(
        NotificationChannelData().habitReminder,
        numeric: payloadIsNumeric(request.payload),
        sticky: true,
        onlyAlertOnce: true,
        silent: true,
        snooze: !isNagFollowUpId(shownId),
        timeoutAfter: stickyLifetimeFrom(DateTime.now()),
      ),
      payload: request.payload,
    );
    await traceBackground('swipe: reposted $shownId');
  } on Object catch (e) {
    await traceBackground('repost failed: $e');
  }
}

(String title, String? body) _extractTitleBody(
  HabitNotificationRequest request,
  String fallbackTitle,
  String? fallbackBody,
) {
  var title = fallbackTitle;
  var body = fallbackBody;
  try {
    final json = jsonDecode(request.payload ?? '{}');
    if (json is Map<String, dynamic>) {
      title = (json['title'] as String?) ?? title;
      body = (json['body'] as String?) ?? body;
    }
  } on FormatException {
    // keep defaults
  }
  return (title, body);
}

Future<void> _apply(
  HabitsManager habits,
  HabitNotificationRequest request, {
  required String? actionId,
  required bool isDismissed,
  required bool stickyEnabled,
}) async {
  final notificationId = request.notificationId;
  var uuid = request.uuid;
  if (uuid == null && notificationId != null) {
    final all = await habits.loadHabitSummaryCollectionData();
    for (final habit in all.values) {
      if (getHabitReminderId(habit.id) == notificationId) uuid = habit.uuid;
    }
  }
  if (uuid == null) return;

  final collection = await habits.loadHabitSummaryCollectionData(
    habitUUIDs: [uuid],
  );
  final habit = collection.getHabitByUUID(uuid);
  if (habit == null || !habit.isActived) {
    if (notificationId != null) {
      await FlutterLocalNotificationsPlugin().cancel(id: notificationId);
    }
    return;
  }

  final effectiveNotificationId = notificationId ?? getHabitReminderId(habit.id);
  final today = HabitDate.now();
  final current = habit.getRecordByDate(today);
  final logged =
      (current != null && current.status != HabitRecordStatus.unknown) ||
      habit.isRecordAutoComplated(today);
  final isNumeric = habit.dailyGoal != 1 || habit.dailyGoalExtra != null;

  if (isDismissed) {
    if (habit.reminder == null || logged) {
      // Nothing left to remind about: undo the quick re-post.
      await FlutterLocalNotificationsPlugin().cancel(
        id: request.shownNotificationId ?? effectiveNotificationId,
      );
      return;
    }
    if (!stickyEnabled) return;
    final reminderTime = habit.reminder!.time;
    if (!isInStickyWindow(
      DateTime.now(),
      reminderTime.hour,
      reminderTime.minute,
    )) {
      await FlutterLocalNotificationsPlugin().cancel(
        id: request.shownNotificationId ?? effectiveNotificationId,
      );
      return;
    }
    if (await isHabitReminderDismissedToday(
      effectiveNotificationId,
      today.epochDay,
      reload: true,
    )) {
      return;
    }
    if (await isHabitReminderSnoozed(
      effectiveNotificationId,
      DateTime.now(),
      reload: true,
    )) {
      return;
    }
    final (title, body) = _extractTitleBody(
      request,
      habit.name,
      habit.reminderQuest,
    );
    // A swiped "ask again" follow-up comes back under its own id.
    final shownId = request.shownNotificationId ?? effectiveNotificationId;
    await FlutterLocalNotificationsPlugin().show(
      id: shownId,
      title: title,
      body: body,
      notificationDetails: habitReminderDetailsFor(
        NotificationChannelData().habitReminder,
        numeric: isNumeric,
        sticky: true,
        defaultGoal: habit.habitOkValue,
        onlyAlertOnce: true,
        silent: true,
        snooze: !isNagFollowUpId(shownId),
        timeoutAfter: stickyLifetimeFrom(DateTime.now()),
      ),
      payload: request.payload,
    );
    return;
  }

  Future<void> applyNotDone() async {
    await markHabitReminderDismissedToday(
      effectiveNotificationId,
      today.epochDay,
    );
    await FlutterLocalNotificationsPlugin().cancel(id: effectiveNotificationId);
  }

  switch (actionId) {
    case habitReminderDoneActionId:
      if (!logged) {
        await habits.changeHabitRecordStatus(
          preAction: ChangeMultiRecordStatusAction(
            data: habit,
            goal: habit.habitOkValue,
            dateList: [today],
          ),
        );
        await markBackgroundRecordDirty();
      }
      await clearHabitReminderSuppression(effectiveNotificationId);
    case habitReminderValueActionId:
      if (isHabitNotDoneInput(request.input)) {
        await applyNotDone();
        break;
      }
      if (isHabitValueSkipInput(request.input)) {
        if (!logged) {
          await habits.changeHabitRecordStatus(
            preAction: ChangeMultiRecordStatusAction(
              data: habit,
              status: HabitRecordStatus.skip,
              dateList: [today],
            ),
          );
          await markBackgroundRecordDirty();
        }
        await clearHabitReminderSuppression(effectiveNotificationId);
        break;
      }
      if (logged) {
        await clearHabitReminderSuppression(effectiveNotificationId);
        break;
      }
      final value = parseHabitNumberInput(request.input);
      if (value == null) return; // keep the notification so it can be retried
      await habits.changeHabitRecordStatus(
        preAction: ChangeMultiRecordStatusAction(
          data: habit,
          goal: value,
          dateList: [today],
        ),
      );
      await clearHabitReminderSuppression(effectiveNotificationId);
      await markBackgroundRecordDirty();
    case habitReminderSkipActionId:
      if (isHabitNotDoneInput(request.input)) {
        await applyNotDone();
        break;
      }
      if (!logged) {
        final skipReason = normalizeHabitSkipReason(request.input);
        await habits.changeHabitRecordStatus(
          preAction: ChangeMultiRecordStatusAction(
            data: habit,
            status: HabitRecordStatus.skip,
            reason: skipReason,
            dateList: [today],
          ),
        );
        await markBackgroundRecordDirty();
      }
      await clearHabitReminderSuppression(effectiveNotificationId);
    case habitReminderSnoozeActionId:
      final (title, body) = _extractTitleBody(
        request,
        habit.name,
        habit.reminderQuest,
      );
      final snoozeMinutes = await readSnoozeIntervalMinutes(reload: true);
      final snoozeUntil = tz.TZDateTime.now(
        tz.local,
      ).add(Duration(minutes: snoozeMinutes));
      await markHabitReminderSnoozedUntil(effectiveNotificationId, snoozeUntil);
      await FlutterLocalNotificationsPlugin().cancel(
        id: effectiveNotificationId,
      );
      await scheduleHabitReminderAt(
        id: effectiveNotificationId,
        title: title,
        body: body,
        scheduledAt: snoozeUntil,
        details: habitReminderDetailsFor(
          NotificationChannelData().habitReminder,
          numeric: isNumeric,
          sticky: stickyEnabled,
          defaultGoal: habit.habitOkValue,
          timeoutAfter: stickyEnabled
              ? stickyLifetimeFrom(
                  DateTime.fromMillisecondsSinceEpoch(
                    snoozeUntil.millisecondsSinceEpoch,
                  ),
                )
              : null,
        ),
        payload: request.payload,
      );
      return;
    case habitReminderNotDoneActionId:
      await applyNotDone();
    default:
      return;
  }
  // Removes the shown notification once logged/dismissed and schedules tomorrow.
  await habits.refreshHabitReminders(
    params: HabitReminderRefreshParams.habitUUID(uuid),
  );
}
