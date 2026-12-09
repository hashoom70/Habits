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

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../common/types.dart';
import '../logging/helper.dart';
import '../models/_habit_repo_actions/change_record_status_action.dart';
import '../models/app_event.dart';
import '../models/habit_date.dart';
import '../models/habit_form.dart';
import '../models/habit_summary.dart';
import '../providers/workflow/app_event.dart';
import '../providers/workflow/habits_manager.dart';
import '../routes/app_router.dart';
import '../routes/helpers/habit_detail_helper.dart';
import 'notification_channel.dart';
import 'habit_value_entry_dialog.dart';
import 'notification_data.dart';
import 'notification_id_range.dart';

/// Routes taps on habit reminder notifications.
///
/// - Tapping the notification body opens that habit's detail page.
/// - Tapping the "done" action opens the app and logs today's record as done
///   (the app is brought to the foreground because the database layer is not
///   safely usable from a background isolate).
///
/// Requests that arrive before the router is ready (cold start) are queued and
/// replayed after [attach].
final class HabitNotificationLauncher {
  HabitNotificationLauncher._();

  static final HabitNotificationLauncher instance =
      HabitNotificationLauncher._();

  static const _dedupeWindow = Duration(seconds: 2);

  GoRouter? _router;
  HabitsDisplayAccess? _access;
  AppEventBus? _events;
  final List<HabitNotificationRequest> _pending = [];
  bool _launchDetailsChecked = false;
  String? _lastKey;
  DateTime? _lastAt;

  /// Entry point used by the plugin's response callback.
  void onNotificationResponse(NotificationResponse response) {
    final request = HabitNotificationRequest.tryParse(response);
    if (request == null || request.responseType == NotificationResponseType.notificationDismissed) return;
    if (_router == null) {
      _pending.add(request);
      return;
    }
    unawaited(_handle(request));
  }

  /// Connects the launcher to the live router and data access.
  void attach({
    required GoRouter router,
    HabitsDisplayAccess? access,
    AppEventBus? events,
  }) {
    _router = router;
    _access = access;
    _events = events;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!identical(_router, router)) return;
      await _consumeLaunchDetails();
      final queued = List<HabitNotificationRequest>.of(_pending);
      _pending.clear();
      for (final request in queued) {
        await _handle(request);
      }
    });
  }

  void detach(GoRouter router) {
    if (!identical(_router, router)) return;
    _router = null;
    _access = null;
    _events = null;
  }

  Future<void> _consumeLaunchDetails() async {
    if (_launchDetailsChecked) return;
    _launchDetailsChecked = true;
    try {
      final details = await FlutterLocalNotificationsPlugin()
          .getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return;
      final response = details.notificationResponse;
      if (response == null) return;
      final request = HabitNotificationRequest.tryParse(response);
      if (request != null && request.responseType != NotificationResponseType.notificationDismissed) {
        await _handle(request);
      }
    } on Object catch (e) {
      appLog.notify.warn(
        'HabitNotificationLauncher.launchDetails',
        ex: ['read launch details failed'],
        error: e,
      );
    }
  }

  bool _isDuplicate(HabitNotificationRequest request) {
    final now = DateTime.now();
    final key = request.key;
    final lastAt = _lastAt;
    if (_lastKey == key &&
        lastAt != null &&
        now.difference(lastAt) < _dedupeWindow) {
      return true;
    }
    _lastKey = key;
    _lastAt = now;
    return false;
  }

  Future<void> _handle(HabitNotificationRequest request) async {
    if (_isDuplicate(request)) return;
    try {
      final uuid = request.uuid ?? await _resolveUuidByNotificationId(request);
      if (uuid == null) return;
      final actionId = request.actionId;
      if (actionId == null) {
        _openHabitDetail(uuid);
      } else {
        await _applyAction(uuid, actionId, request);
      }
    } on Object catch (e) {
      appLog.notify.warn(
        'HabitNotificationLauncher.handle',
        ex: ['handle notification request failed', request.key],
        error: e,
      );
    }
  }

  /// Fallback for reminders scheduled by an older build, whose payload carries
  /// no habit uuid: match the notification id with the habit's database id.
  Future<HabitUUID?> _resolveUuidByNotificationId(
    HabitNotificationRequest request,
  ) async {
    final access = _access;
    final id = request.notificationId;
    if (access == null || id == null || !isValidHabitReminderId(id)) {
      return null;
    }
    final collection = await access.loadHabitSummaryCollectionData();
    for (final habit in collection.values) {
      if (getHabitReminderId(habit.id) == id) return habit.uuid;
    }
    return null;
  }

  void _openHabitDetail(HabitUUID uuid) {
    final router = _router;
    if (router == null) return;
    unawaited(
      router.pushNamed<Object?>(
        AppRoute.habitDetail.name,
        pathParameters: {'habitId': uuid},
        extra: const HabitDetailExtra(),
      ),
    );
  }

  Future<void> _promptForValue(
    HabitSummaryData habit,
    HabitSummaryRecord? current,
    HabitNotificationRequest request,
  ) async {
    final context = _router?.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final logged = current != null && current.status != HabitRecordStatus.unknown;
    final value = logged ? current!.value : null;
    final result = await showHabitValueEntryDialog(
      context,
      title: habit.name,
      initialText: (value == null || value <= 0)
          ? null
          : (value % 1 == 0 ? value.toInt().toString() : value.toString()),
    );
    if (result == null) return;
    await _applyAction(
      habit.uuid,
      habitReminderValueActionId,
      HabitNotificationRequest(
        notificationId: request.notificationId,
        uuid: habit.uuid,
        actionId: habitReminderValueActionId,
        input: result.skip ? 'skip' : '${result.value}',
        payload: request.payload,
        responseType: request.responseType,
      ),
    );
  }

  Future<void> _applyAction(
    HabitUUID uuid,
    String actionId,
    HabitNotificationRequest request,
  ) async {
    final access = _access;
    if (access == null) return;
    final collection = await access.loadHabitSummaryCollectionData(
      habitUUIDs: [uuid],
    );
    final habit = collection.getHabitByUUID(uuid);
    if (habit == null || !habit.isActived) return;
    final today = HabitDate.now();
    final current = habit.getRecordByDate(today);
    final logged = current != null && current.status != HabitRecordStatus.unknown;

    HabitRecordStatus? changedStatus;
    String? changedReason;
    final notificationId = request.notificationId ?? getHabitReminderId(habit.id);
    Future<void> applyNotDone() async {
      await markHabitReminderDismissedToday(notificationId, today.epochDay);
      await FlutterLocalNotificationsPlugin().cancel(id: notificationId);
    }

    switch (actionId) {
      case habitReminderValueActionId:
        if (request.input == null) {
          // Loop-style: the "enter" button opens a small number dialog.
          await _promptForValue(habit, current, request);
          return;
        }
        if (isHabitNotDoneInput(request.input)) {
          await applyNotDone();
          break;
        }
        if (isHabitValueSkipInput(request.input)) {
          if (!logged) {
            await access.changeHabitRecordStatus(
              preAction: ChangeMultiRecordStatusAction(
                data: habit,
                status: HabitRecordStatus.skip,
                dateList: [today],
              ),
            );
            changedStatus = HabitRecordStatus.skip;
          }
          await clearHabitReminderSuppression(notificationId);
          break;
        }
        if (logged) {
          await clearHabitReminderSuppression(notificationId);
          break;
        }
        final value = parseHabitNumberInput(request.input);
        if (value == null) return;
        await access.changeHabitRecordStatus(
          preAction: ChangeMultiRecordStatusAction(
            data: habit,
            goal: value,
            dateList: [today],
          ),
        );
        await clearHabitReminderSuppression(notificationId);
        changedStatus = HabitRecordStatus.done;
      case habitReminderSkipActionId:
        if (isHabitNotDoneInput(request.input)) {
          await applyNotDone();
          break;
        }
        if (!logged) {
          final skipReason = normalizeHabitSkipReason(request.input);
          await access.changeHabitRecordStatus(
            preAction: ChangeMultiRecordStatusAction(
              data: habit,
              status: HabitRecordStatus.skip,
              reason: skipReason,
              dateList: [today],
            ),
          );
          changedStatus = HabitRecordStatus.skip;
          changedReason = skipReason;
        }
        await clearHabitReminderSuppression(notificationId);
      case habitReminderSnoozeActionId:
        var title = habit.name;
        String? body;
        try {
          final json = jsonDecode(request.payload ?? '{}');
          if (json is Map<String, dynamic>) {
            title = (json['title'] as String?) ?? title;
            body = json['body'] as String?;
          }
        } on FormatException {
          // keep defaults
        }
        final sticky = await readStickyNotificationsEnabled();
        final snoozeMinutes = await readSnoozeIntervalMinutes(reload: true);
        final snoozeUntil = tz.TZDateTime.now(
          tz.local,
        ).add(Duration(minutes: snoozeMinutes));
        await markHabitReminderSnoozedUntil(notificationId, snoozeUntil);
        final plugin = FlutterLocalNotificationsPlugin();
        await plugin.cancel(id: notificationId);
        await plugin.zonedSchedule(
          id: notificationId,
          title: title,
          body: body,
          scheduledDate: snoozeUntil,
          notificationDetails: habitReminderDetailsFor(
            NotificationChannelData().habitReminder,
            numeric: habit.dailyGoal != 1 || habit.dailyGoalExtra != null,
            sticky: sticky,
            defaultGoal: habit.habitOkValue,
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: request.payload,
        );
        return;
      case habitReminderNotDoneActionId:
        await applyNotDone();
      case habitReminderDoneActionId:
        await clearHabitReminderSuppression(notificationId);
        await _markDone(uuid);
        return;
      default:
        return;
    }
    if (changedStatus != null) {
      _events?.push(
        HabitRecordsChangedEvent(
          uuidList: [uuid],
          dateList: [today],
          status: changedStatus,
          reason: changedReason,
        ),
      );
    }
    await access.refreshHabitReminders(
      params: HabitReminderRefreshParams.habitUUID(uuid),
    );
  }

  Future<void> _markDone(HabitUUID uuid) async {
    final access = _access;
    if (access == null) return;
    final collection = await access.loadHabitSummaryCollectionData(
      habitUUIDs: [uuid],
    );
    final habit = collection.getHabitByUUID(uuid);
    if (habit == null || !habit.isActived) return;

    final today = HabitDate.now();
    final current = habit.getRecordByDate(today);
    final alreadyLogged =
        current != null && current.status != HabitRecordStatus.unknown;
    if (alreadyLogged) {
      // Nothing to write; just let the reminder flow dismiss the notification.
      await access.refreshHabitReminders(
        params: HabitReminderRefreshParams.habitUUID(uuid),
      );
      return;
    }

    await access.changeHabitRecordStatus(
      preAction: ChangeMultiRecordStatusAction(
        data: habit,
        goal: habit.habitOkValue,
        dateList: [today],
      ),
    );
    _events?.push(
      HabitRecordsChangedEvent(
        uuidList: [uuid],
        dateList: [today],
        status: HabitRecordStatus.done,
      ),
    );
    await access.refreshHabitReminders(
      params: HabitReminderRefreshParams.habitUUID(uuid),
    );
  }
}

final class HabitNotificationRequest {
  final int? notificationId;
  final HabitUUID? uuid;
  final String? actionId;
  final String? input;
  final String? payload;
  final NotificationResponseType responseType;

  const HabitNotificationRequest({
    required this.notificationId,
    required this.uuid,
    required this.actionId,
    this.input,
    this.payload,
    this.responseType = NotificationResponseType.selectedNotification,
  });

  bool get isDoneAction => actionId == habitReminderDoneActionId;

  String get key => '$notificationId|$uuid|$actionId|$responseType';

  /// Returns null for notifications that are not habit reminders.
  static HabitNotificationRequest? tryParse(NotificationResponse response) {
    final id = response.id;
    final payload = response.payload;
    HabitUUID? uuid;
    var isHabitReminder = id != null && isValidHabitReminderId(id);
    if (payload != null && payload.isNotEmpty) {
      try {
        final json = jsonDecode(payload);
        if (json is Map<String, dynamic>) {
          if (json['type'] == NotificationDataType.habitReminder.id) {
            isHabitReminder = true;
          }
          final child = json['child'];
          if (child is String && child.isNotEmpty) uuid = child;
        }
      } on FormatException {
        // Not a JSON payload; ignore.
      }
    }
    if (!isHabitReminder) return null;
    final actionId = response.actionId;
    return HabitNotificationRequest(
      notificationId: id,
      uuid: uuid,
      actionId: (actionId == null || actionId.isEmpty) ? null : actionId,
      input: response.input,
      payload: response.payload,
      responseType: response.notificationResponseType,
    );
  }
}
