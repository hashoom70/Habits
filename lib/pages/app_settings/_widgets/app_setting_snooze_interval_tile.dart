// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../reminders/notification_data.dart';
import '../../../utils/jalali_date.dart';

/// Loop-style "snooze interval" setting: how long the reminder's snooze
/// button postpones the notification.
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
    final String text;
    if (m % 60 == 0) {
      final h = m ~/ 60;
      text = fa ? '${toPersianDigits(h)} ساعت' : '$h h';
    } else {
      text = fa ? '${toPersianDigits(m)} دقیقه' : '$m min';
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final fa =
        Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
        false;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fa ? 'مدت تعویق اعلان' : 'Snooze interval',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            fa
                ? 'با زدن «تعویق» در اعلان، یادآوری بعد از این مدت دوباره نمایش داده می‌شود.'
                : 'How long the snooze button on a reminder postpones it.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in kSnoozeIntervalChoicesMinutes)
                ChoiceChip(
                  label: Text(_label(m, fa)),
                  selected: _minutes == m,
                  onSelected: (_) => _select(m),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
