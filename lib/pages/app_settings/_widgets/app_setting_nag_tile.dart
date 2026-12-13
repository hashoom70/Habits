// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:mhabit_adaptive_ui/mhabit_adaptive_ui.dart';

import '../../../extensions/context_extensions.dart';
import '../../../models/habit_summary.dart';
import '../../../providers/workflow/habits_manager.dart';
import '../../../reminders/nag_reminders.dart';
import '../../../reminders/notification_id_range.dart';
import '../../../utils/jalali_date.dart';

bool _isFa(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
    false;

/// "Ask again until the number is filled": chooses which numeric habits keep
/// reminding after their normal reminder until today's value is logged.
class AppSettingNagHabitsTile extends StatefulWidget {
  const AppSettingNagHabitsTile({super.key});

  @override
  State<AppSettingNagHabitsTile> createState() =>
      _AppSettingNagHabitsTileState();
}

class _AppSettingNagHabitsTileState extends State<AppSettingNagHabitsTile> {
  Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    readNagConfig(reload: true).then((config) {
      if (mounted) setState(() => _selected = config.habitUuids);
    });
  }

  Future<void> _pick() async {
    final fa = _isFa(context);
    final access = context.maybeRead<HabitsDisplayAccess>();
    if (access == null) return;
    final collection = await access.loadHabitSummaryCollectionData();
    final habits =
        collection.values
            .where(
              (h) =>
                  h.isActived &&
                  h.reminder != null &&
                  (h.dailyGoal != 1 || h.dailyGoalExtra != null),
            )
            .toList()
          ..sort((a, b) => a.sortPostion.compareTo(b.sortPostion));
    if (!mounted) return;
    if (habits.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(fa ? 'عادت عددی پیدا نشد' : 'No numeric habit'),
          content: Text(
            fa
                ? 'این قابلیت فقط برای عادت‌های عددی (مثل ساعت خواب یا تعداد لیوان آب) است که یادآور هم داشته باشند. اول چنین عادتی بساز.'
                : 'This works for numeric habits (hours of sleep, glasses of water...) that have a reminder. Create one first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(fa ? 'باشه' : 'OK'),
            ),
          ],
        ),
      );
      return;
    }
    final chosen = await showDialog<Set<String>>(
      context: context,
      builder: (context) =>
          _NagHabitsDialog(habits: habits, selected: _selected, fa: fa),
    );
    if (chosen == null) return;

    final eligible = habits.map((h) => h.uuid).toSet();
    // Keep ids of habits that are not in the list right now (archived, ...).
    final result = <String>{
      ..._selected.where((uuid) => !eligible.contains(uuid)),
      ...chosen,
    };
    final removed = _selected.difference(result);
    await writeNagHabitUuids(result);
    for (final habit in habits) {
      if (removed.contains(habit.uuid)) {
        await cancelNagFollowUps(getHabitReminderId(habit.id));
      }
    }
    if (mounted) setState(() => _selected = result);
    unawaited(
      access.refreshHabitReminders(
        params: const HabitReminderRefreshParams.startup(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fa = _isFa(context);
    final count = _selected.length;
    return AdaptiveListTile(
      key: const ValueKey('settings-nag-habits'),
      title: Text(fa ? 'یادآوری مکرر تا ثبت عدد' : 'Keep asking until filled'),
      subtitle: Text(
        count == 0
            ? (fa
                  ? 'خاموش. عادت‌های عددی را انتخاب کن تا بعد از یادآور، چند بار دیگر هم (تا پایان همان روز) یادآوری شوند، مگر اینکه عدد امروز ثبت شود.'
                  : 'Off. Pick numeric habits that should keep reminding after the reminder (until the end of the day) unless today\'s value is logged.')
            : (fa
                  ? '${toPersianDigits(count)} عادت انتخاب شده است'
                  : '$count habit(s) selected'),
      ),
      onTap: _pick,
    );
  }
}

class _NagHabitsDialog extends StatefulWidget {
  final List<HabitSummaryData> habits;
  final Set<String> selected;
  final bool fa;

  const _NagHabitsDialog({
    required this.habits,
    required this.selected,
    required this.fa,
  });

  @override
  State<_NagHabitsDialog> createState() => _NagHabitsDialogState();
}

class _NagHabitsDialogState extends State<_NagHabitsDialog> {
  late final Set<String> _chosen = Set<String>.of(widget.selected);

  @override
  Widget build(BuildContext context) {
    final fa = widget.fa;
    return AlertDialog(
      title: Text(fa ? 'عادت‌های پیگیری‌شونده' : 'Habits to keep asking about'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final habit in widget.habits)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _chosen.contains(habit.uuid),
                title: Text(habit.name),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _chosen.add(habit.uuid);
                  } else {
                    _chosen.remove(habit.uuid);
                  }
                }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(fa ? 'انصراف' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_chosen),
          child: Text(fa ? 'ذخیره' : 'Save'),
        ),
      ],
    );
  }
}

/// How often the follow-up reminders come. Uses the same row as the other
/// choice settings.
class AppSettingNagIntervalTile extends StatefulWidget {
  const AppSettingNagIntervalTile({super.key});

  @override
  State<AppSettingNagIntervalTile> createState() =>
      _AppSettingNagIntervalTileState();
}

class _AppSettingNagIntervalTileState extends State<AppSettingNagIntervalTile> {
  int _minutes = kDefaultNagIntervalMinutes;

  @override
  void initState() {
    super.initState();
    readNagConfig(reload: true).then((config) {
      if (mounted) setState(() => _minutes = config.intervalMinutes);
    });
  }

  Future<void> _select(int minutes) async {
    setState(() => _minutes = minutes);
    await writeNagIntervalMinutes(minutes);
    if (!mounted) return;
    final access = context.maybeRead<HabitsDisplayAccess>();
    if (access != null) {
      unawaited(
        access.refreshHabitReminders(
          params: const HabitReminderRefreshParams.startup(),
        ),
      );
    }
  }

  String _label(int m, bool fa) {
    if (m % 60 == 0) {
      final h = m ~/ 60;
      return fa ? '${toPersianDigits(h)} ساعت' : '$h h';
    }
    return fa ? '${toPersianDigits(m)} دقیقه' : '$m min';
  }

  @override
  Widget build(BuildContext context) {
    final fa = _isFa(context);
    final current = kNagIntervalChoicesMinutes.contains(_minutes)
        ? _minutes
        : kDefaultNagIntervalMinutes;
    return AdaptiveChoiceListTile<int>(
      title: Text(fa ? 'فاصلهٔ یادآوری مکرر' : 'Follow-up interval'),
      subtitle: Text(
        fa
            ? 'هر چند وقت یک‌بار دوباره یادآوری شود (حداکثر ۱۲ بار، تا پایان همان روز).'
            : 'How often to ask again (up to 12 times, until the end of the day).',
      ),
      labels: {for (final m in kNagIntervalChoicesMinutes) m: _label(m, fa)},
      value: current,
      onChanged: _select,
      config: const AdaptiveChoiceListTileConfig.choice(),
    );
  }
}
