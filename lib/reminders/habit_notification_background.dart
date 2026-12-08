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
import 'habit_notification_launcher.dart';
import 'notification_channel.dart';
import 'notification_data.dart';
import 'notification_id_range.dart';
import 'notification_service.dart';

/// Runs the buttons and sticky dismissal handling of a habit reminder in a
/// background isolate, so the app does not have to open.
@pragma('vm:entry-point')
Future<void> habitNotificationBackgroundTap(
  NotificationResponse response,
) async {
  final request = HabitNotificationRequest.tryParse(response);
  if (request == null) return;
  final isDismissed =
      response.notificationResponseType ==
      NotificationResponseType.notificationDismissed;
  final actionId = request.actionId;
  if (!isDismissed && actionId == null) return;

  await AppLoggerMananger().init();
  await AppInfo().init();
  await NotificationService().init();
  await LocalTimeZoneManager().init();

  final profile = ProfileViewModel([
    AppNotifyConfigProfileHandler.new,
    StickyNotificationsProfileHandler.new,
  ]);
  if (!await profile.init()) return;
  final notifyConfig = AppNotifyConfigAccess()..updateProfile(profile);
  final stickyEnabled =
      await readStickyNotificationsEnabled(reload: true) ||
      (profile.getHandler<StickyNotificationsProfileHandler>()?.get() ?? false);

  final database = DBHelperViewModel();
  var opened = false;
  try {
    opened = await database.init();
    if (!opened) return;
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
  } finally {
    if (opened) await database.local.db.close();
    database.dispose();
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
    if (!stickyEnabled || habit.reminder == null || logged) return;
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
    await FlutterLocalNotificationsPlugin().show(
      id: effectiveNotificationId,
      title: title,
      body: body,
      notificationDetails: habitReminderDetailsFor(
        NotificationChannelData().habitReminder,
        numeric: isNumeric,
        sticky: true,
        defaultGoal: habit.habitOkValue,
        onlyAlertOnce: true,
        silent: true,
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
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.cancel(id: effectiveNotificationId);
      await plugin.zonedSchedule(
        id: effectiveNotificationId,
        title: title,
        body: body,
        scheduledDate: snoozeUntil,
        notificationDetails: habitReminderDetailsFor(
          NotificationChannelData().habitReminder,
          numeric: isNumeric,
          sticky: stickyEnabled,
          defaultGoal: habit.habitOkValue,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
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
