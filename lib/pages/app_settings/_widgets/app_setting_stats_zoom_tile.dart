// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../utils/jalali_date.dart';
import '../../habit_detail/_widgets/stats_zoom.dart';

double _inRange(double v, double lo, double hi) =>
    v < lo ? lo : (v > hi ? hi : v);

/// Settings for the two-finger zoom of the habit statistics page: default
/// size, minimum and maximum zoom, and a reset to the factory values.
class AppSettingStatsZoomTile extends StatefulWidget {
  const AppSettingStatsZoomTile({super.key});

  @override
  State<AppSettingStatsZoomTile> createState() =>
      _AppSettingStatsZoomTileState();
}

class _AppSettingStatsZoomTileState extends State<AppSettingStatsZoomTile> {
  final StatsZoomController _zoom = StatsZoomController.instance;
  double? _dragDefault;
  double? _dragMin;
  double? _dragMax;

  @override
  void initState() {
    super.initState();
    unawaited(_zoom.ensureLoaded());
  }

  @override
  Widget build(BuildContext context) {
    final fa =
        Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
        false;
    String pct(double v) {
      final text = '${(v * 100).round()}%';
      return fa ? toPersianDigits(text).replaceAll('%', '٪') : text;
    }

    return ListenableBuilder(
      listenable: _zoom,
      builder: (context, _) {
        final minV = _dragMin ?? _zoom.minScale;
        final maxV = _dragMax ?? _zoom.maxScale;
        final defV = _inRange(_dragDefault ?? _zoom.defaultScale, minV, maxV);

        Widget row({
          required String title,
          required double value,
          required double min,
          required double max,
          required int divisions,
          required ValueChanged<double> onChanged,
          required ValueChanged<double> onEnd,
        }) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title)),
                    Text(pct(value)),
                  ],
                ),
                Slider(
                  value: _inRange(value, min, max),
                  min: min,
                  max: max,
                  divisions: divisions,
                  label: pct(value),
                  onChanged: onChanged,
                  onChangeEnd: onEnd,
                ),
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                fa
                    ? 'زوم دو انگشتی صفحه آمار'
                    : 'Statistics page pinch zoom',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                fa
                    ? 'در صفحه آمار عادت با دو انگشت بزرگ و کوچک کنید. '
                          'اندازه نوشته‌ها تغییر می‌کند و اطلاعات ذخیره‌شده دست‌نخورده می‌ماند.'
                    : 'Pinch on a habit statistics page to scale its text. '
                          'Stored data is never changed.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            row(
              title: fa ? 'اندازه پیش‌فرض' : 'Default size',
              value: defV,
              min: minV,
              max: maxV,
              divisions: math.max(1, math.min(100, ((maxV - minV) / 0.05).round())),
              onChanged: (v) => setState(() => _dragDefault = v),
              onEnd: (v) async {
                await _zoom.setDefault(v);
                if (mounted) setState(() => _dragDefault = null);
              },
            ),
            row(
              title: fa ? 'حداقل زوم' : 'Minimum zoom',
              value: minV,
              min: 0.5,
              max: 1.0,
              divisions: 10,
              onChanged: (v) => setState(() => _dragMin = v),
              onEnd: (v) async {
                await _zoom.setMin(v);
                if (mounted) setState(() => _dragMin = null);
              },
            ),
            row(
              title: fa ? 'حداکثر زوم' : 'Maximum zoom',
              value: maxV,
              min: 1.0,
              max: 3.0,
              divisions: 20,
              onChanged: (v) => setState(() => _dragMax = v),
              onEnd: (v) async {
                await _zoom.setMax(v);
                if (mounted) setState(() => _dragMax = null);
              },
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextButton(
                  onPressed: _zoom.resetAll,
                  child: Text(
                    fa ? 'بازنشانی به اندازه پیش‌فرض' : 'Reset to default',
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
