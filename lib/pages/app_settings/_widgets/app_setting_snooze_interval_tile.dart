// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:material_ui/material_ui.dart';
import 'package:mhabit_adaptive_ui/mhabit_adaptive_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../reminders/notification_data.dart';
import '../../../utils/jalali_date.dart';

/// Loop-style "snooze interval" setting: how long the reminder's snooze
/// button postpones the notification.
///
/// Built from the app's own [AdaptiveChoiceListTile] (the same row the theme
/// and date-format settings use) instead of hand-made chips, so it lays out
/// exactly like its neighbours.
class AppSettingSnoozeIntervalTile extends StatefulWidget {
  const AppSettingSnoozeIntervalTile({super.key});

  @override
  State<AppSettingSnoozeIntervalTile> createState() =>
      _AppSettingSnoozeIntervalTileState();
}

class _AppSettingSnoozeIntervalTileState
    extends State<AppSettingSnoozeIntervalTile> {
  int _minutes = kDefaultSnoozeIntervalMinutes;

  @override
  void initState() {
    super.initState();
    readSnoozeIntervalMinutes(reload: true).then((v) {
      if (mounted) setState(() => _minutes = v);
    });
  }

  Future<void> _select(int minutes) async {
    setState(() => _minutes = minutes);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(kSnoozeIntervalMinutesPrefKey, minutes);
    } on Object {
      // Still applies until the app is restarted.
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
    final fa =
        Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
        false;
    final current = kSnoozeIntervalChoicesMinutes.contains(_minutes)
        ? _minutes
        : kDefaultSnoozeIntervalMinutes;
    return AdaptiveChoiceListTile<int>(
      title: Text(fa ? 'مدت تعویق اعلان' : 'Snooze interval'),
      subtitle: Text(
        fa
            ? 'با زدن «تعویق» در اعلان، یادآوری بعد از این مدت دوباره نمایش داده می‌شود.'
            : 'How long the snooze button on a reminder postpones it.',
      ),
      labels: {
        for (final m in kSnoozeIntervalChoicesMinutes) m: _label(m, fa),
      },
      value: current,
      onChanged: _select,
      config: const AdaptiveChoiceListTileConfig.choice(),
    );
  }
}
