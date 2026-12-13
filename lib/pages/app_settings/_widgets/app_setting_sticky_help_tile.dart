// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:mhabit_adaptive_ui/mhabit_adaptive_ui.dart';

import '../../../reminders/bg_trace.dart';
import '../../../reminders/notification_channel.dart'
    show NotificationChannelData;
import '../../../reminders/sticky_notification_access.dart';
import '../../../reminders/sticky_self_test.dart';

bool _isFa(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
    false;

/// Loop's "Customize notifications": opens the system page of the reminder
/// channel (sound, vibration, light, ...). Android only.
class AppSettingCustomizeNotificationsTile extends StatelessWidget {
  const AppSettingCustomizeNotificationsTile({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    final fa = _isFa(context);
    return AdaptiveListTile.external(
      key: const ValueKey('settings-customize-notifications'),
      title: Text(
        fa ? 'اعلان‌ها را شخصی‌سازی کنید' : 'Customize notifications',
      ),
      subtitle: Text(
        fa
            ? 'صدا، لرزش، نور و سایر تنظیمات را تغییر دهید'
            : 'Change sound, vibration, light and other settings',
      ),
      onTap: () {
        final channelId =
            NotificationChannelData().habitReminder.android?.channelId;
        if (channelId != null) {
          openHabitChannelSettings(channelId);
        } else {
          openAppNotificationSettings();
        }
      },
    );
  }
}

/// Opens a small status page: which system permission is missing when a
/// reminder does not show up, plus a sticky test notification. Android only.
class AppSettingStickyHelpTile extends StatelessWidget {
  const AppSettingStickyHelpTile({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    final fa = _isFa(context);
    return AdaptiveListTile(
      key: const ValueKey('settings-sticky-status'),
      title: Text(
        fa ? 'وضعیت اعلان‌ها و آزمایش چسبندگی' : 'Reminder status and test',
      ),
      subtitle: Text(
        fa
            ? 'ببین کدام دسترسی کم است و چسبندگی را روی همین گوشی آزمایش کن'
            : 'See which permission is missing and test stickiness on this phone',
      ),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => const _StickyStatusDialog(),
      ),
    );
  }
}

class _StickyStatusDialog extends StatefulWidget {
  const _StickyStatusDialog();

  @override
  State<_StickyStatusDialog> createState() => _StickyStatusDialogState();
}

class _StickyStatusDialogState extends State<_StickyStatusDialog>
    with WidgetsBindingObserver {
  late Future<StickyEnvironmentStatus?> _future = readStickyEnvironmentStatus();
  late Future<List<String>> _trace = readBackgroundTrace();
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from a system settings page: read the status again.
    if (state == AppLifecycleState.resumed && mounted) _reload();
  }

  void _reload() => setState(() {
    _future = readStickyEnvironmentStatus();
    _trace = readBackgroundTrace();
  });

  Widget _row({
    required bool ok,
    required String label,
    String? hint,
    required String fixLabel,
    required VoidCallback onFix,
    bool optional = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok
                ? Icons.check_circle
                : (optional ? Icons.info_outline : Icons.cancel),
            size: 20,
            color: ok
                ? Colors.green
                : (optional ? scheme.onSurfaceVariant : scheme.error),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                if (hint != null)
                  Text(
                    hint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (!ok)
            TextButton(
              onPressed: onFix,
              child: Text(fixLabel),
            ),
        ],
      ),
    );
  }

  Future<void> _runTest(Future<bool> Function({required bool fa}) action, bool fa) async {
    final ok = await action(fa: fa);
    if (!mounted) return;
    setState(() {
      _message = ok
          ? (fa
                ? 'ارسال شد. اعلان را بکش: اگر چسبندگی درست کار کند چند ثانیه بعد دوباره برمی‌گردد. برای حذفش دکمه‌ی «بستن آزمایش» را بزن. اگر اصلاً اعلانی نیامد، یکی از موارد قرمز بالا را درست کن.'
                : 'Sent. Swipe it: if stickiness works it comes back a few seconds later. Use "Close test" to remove it. If nothing appears, fix one of the red items above.')
          : (fa
                ? 'ارسال نشد؛ مجوز اعلان را بررسی کن.'
                : 'Could not send; check the notification permission.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final fa = _isFa(context);
    final fixLabel = fa ? 'تنظیم' : 'Fix';
    return AlertDialog(
      title: Text(fa ? 'وضعیت اعلان‌ها' : 'Reminder status'),
      content: SingleChildScrollView(
        child: FutureBuilder<StickyEnvironmentStatus?>(
          future: _future,
          builder: (context, snapshot) {
            final status = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (snapshot.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator(),
                  )
                else if (status == null)
                  Text(
                    fa
                        ? 'وضعیت سیستم خوانده نشد.'
                        : 'Could not read the system status.',
                  )
                else ...[
                  _row(
                    ok: status.notificationsEnabled,
                    label: fa ? 'نمایش اعلان‌ها مجاز است' : 'Notifications allowed',
                    fixLabel: fixLabel,
                    onFix: openAppNotificationSettings,
                  ),
                  _row(
                    ok: status.exactAlarmsAllowed,
                    label: fa ? 'زنگ‌های دقیق مجاز است' : 'Exact alarms allowed',
                    hint: fa
                        ? 'برای رسیدن یادآور سر ساعت دقیق'
                        : 'So reminders arrive on time',
                    fixLabel: fixLabel,
                    onFix: openExactAlarmSettings,
                  ),
                  _row(
                    ok: status.ignoringBatteryOptimizations,
                    label: fa
                        ? 'بدون محدودیت باتری'
                        : 'Exempt from battery optimisation',
                    hint: fa
                        ? 'در گوشی‌های شیائومی/سامسونگ/هوآوی بدون این، یادآورها اغلب نمی‌رسند'
                        : 'Many phones kill reminders without this',
                    fixLabel: fixLabel,
                    onFix: openBatteryOptimizationSettings,
                  ),
                ],
                const Divider(height: 24),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => _runTest(showStickyTestNotification, fa),
                      child: Text(fa ? 'آزمایش چسبندگی همین حالا' : 'Test stickiness now'),
                    ),
                    FilledButton.tonal(
                      onPressed: () => _runTest(scheduleStickyTestNotification, fa),
                      child: Text(
                        fa ? 'اعلان آزمایشی ۱ دقیقه دیگر' : 'Test in 1 minute',
                      ),
                    ),
                  ],
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _message!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const Divider(height: 24),
                Text(
                  fa
                      ? 'آخرین کارهای دکمه‌های اعلان (برای پیدا کردن خطا؛ بعد از زدن یک دکمه «بروزرسانی» را بزن)'
                      : 'Last notification-button activity (press Refresh after tapping a button)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                FutureBuilder<List<String>>(
                  future: _trace,
                  builder: (context, traceSnapshot) {
                    final lines = traceSnapshot.data ?? const <String>[];
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          lines.isEmpty
                              ? (fa ? 'هنوز چیزی ثبت نشده' : 'Nothing yet')
                              : lines.join('\n'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontFamily: 'monospace'),
                        ),
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _reload, child: Text(fa ? 'بروزرسانی' : 'Refresh')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(fa ? 'بستن' : 'Close'),
        ),
      ],
    );
  }
}
