// Copyright 2023 Fries_I23
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:simple_heatmap_calendar/simple_heatmap_calendar.dart';

import '../../../common/types.dart';
import '../../../extensions/color_extensions.dart';
import '../../../extensions/custom_color_extensions.dart';
import '../../../models/habit_date.dart';
import '../../../models/habit_detail_chart.dart';
import '../../../theme/color.dart';
import '../../../utils/jalali_date.dart';
import '../_providers/habit_detail.dart';

/// Shared two-line Jalali month + year header positioned directly over Week 2
/// (`firstOfMonthWeekColumn + 1`) of each Jalali month so adjacent month names
/// and years stay crisp and never collide at month ends.
class JalaliHeatmapMonthHeader extends StatelessWidget {
  final DateTime startDate;
  final DateTime endedDate;
  final int firstDay;
  final Size cellSize;
  final double cellSpaceBetween;
  final Size weekLabelCellSize;
  final double weekLabelSpaceBetweenHeatmap;
  final CalendarWeekLabelPosition? weekLabelLocation;
  final ScrollController? scrollController;
  final bool persianDigits;
  final bool latinFallback;
  final TextStyle? monthStyle;
  final TextStyle? yearStyle;
  final double height;

  const JalaliHeatmapMonthHeader({
    super.key,
    required this.startDate,
    required this.endedDate,
    required this.firstDay,
    required this.cellSize,
    required this.cellSpaceBetween,
    required this.weekLabelCellSize,
    required this.weekLabelSpaceBetweenHeatmap,
    required this.weekLabelLocation,
    this.scrollController,
    this.persianDigits = true,
    this.latinFallback = false,
    this.monthStyle,
    this.yearStyle,
    this.height = 30.0,
  });

  static DateTime _utcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static int _offsetRow(DateTime d, int firstDay) =>
      (d.weekday + 7 - firstDay) % 7;

  @override
  Widget build(BuildContext context) {
    final s = _utcDay(startDate);
    final e = _utcDay(endedDate);
    if (s.isAfter(e)) return const SizedBox.shrink();

    final col0Start = s.subtract(Duration(days: _offsetRow(s, firstDay)));
    final endColStart = e.subtract(Duration(days: _offsetRow(e, firstDay)));
    final maxCol = math.max(0, endColStart.difference(col0Start).inDays ~/ 7);

    final week2Labels = <int, ({int jy, int jm})>{};
    var cursor = toJalali(col0Start);
    final endJalali = toJalali(e);
    while (cursor.year * 12 + cursor.month <=
        endJalali.year * 12 + endJalali.month) {
      final firstOfMonth = fromJalali(cursor.year, cursor.month, 1, utc: true);
      final firstColStart = firstOfMonth.subtract(
        Duration(days: _offsetRow(firstOfMonth, firstDay)),
      );
      final firstCol = firstColStart.difference(col0Start).inDays ~/ 7;
      final week2Col = firstCol + 1;
      if (week2Col >= 0 && week2Col <= maxCol) {
        week2Labels[week2Col] = (jy: cursor.year, jm: cursor.month);
      }
      cursor = cursor.addMonths(1);
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final resolvedMonthStyle = (monthStyle ?? theme.textTheme.labelSmall)
        ?.copyWith(
          color: scheme.primary,
          fontSize: 12.0,
          fontWeight: FontWeight.w700,
          height: 1.1,
        );
    final resolvedYearStyle = (yearStyle ?? theme.textTheme.labelSmall)?.copyWith(
      color: scheme.onSurfaceVariant,
      fontSize: 10.5,
      fontWeight: FontWeight.w500,
      height: 1.1,
    );

    final weekLabelWidth =
        weekLabelCellSize.width + weekLabelSpaceBetweenHeatmap;
    final gridWidth =
        (maxCol + 1) * cellSize.width + maxCol * cellSpaceBetween;
    final totalWidth = weekLabelLocation != null
        ? gridWidth + weekLabelWidth
        : gridWidth;

    final children = <Widget>[];
    if (weekLabelLocation == CalendarWeekLabelPosition.left) {
      children.add(SizedBox(width: weekLabelWidth));
    }

    for (var col = 0; col <= maxCol; col++) {
      final labelInfo = week2Labels[col];
      if (labelInfo == null) {
        children.add(SizedBox(width: cellSize.width, height: height));
      } else {
        final monthText = persianMonthName(
          labelInfo.jm,
          latinFallback: latinFallback,
        );
        final yearText = persianDigits
            ? toPersianDigits(labelInfo.jy)
            : '${labelInfo.jy}';
        children.add(
          SizedBox(
            width: cellSize.width,
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  width: 64,
                  height: height,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        monthText,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: resolvedMonthStyle,
                      ),
                      Text(
                        yearText,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: resolvedYearStyle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }
      if (col < maxCol) {
        children.add(SizedBox(width: cellSpaceBetween));
      }
    }

    if (weekLabelLocation == CalendarWeekLabelPosition.right) {
      children.add(SizedBox(width: weekLabelWidth));
    }

    final row = SizedBox(
      width: totalWidth,
      height: height,
      child: Row(children: children),
    );

    if (scrollController == null) {
      return row;
    }

    return SingleChildScrollView(
      controller: scrollController,
      scrollDirection: Axis.horizontal,
      reverse: true,
      physics: const NeverScrollableScrollPhysics(),
      child: row,
    );
  }
}

class HabitHeatmap extends StatelessWidget {
  final int firstday;
  final Widget? descDailyGoalWidget;
  final Widget? descTargetDaysWidget;
  final Widget? descRecordsNumWidget;
  final Widget? extraSummaryWidget;
  final EdgeInsetsGeometry padding;
  final bool useSideBySideLayout;
  final HabitDate startDate;
  final HabitDate endedDate;
  final Map<num, Color>? colorMap;
  final Map<num, Color>? valueColorMap;
  final Map<DateTime, num>? selectedMap;
  final VoidCallback? onHeatmapTap;
  final String colorTipLeftHelperText;
  final String colorTipRightHelperText;
  final Widget? Function(
    BuildContext context,
    DateTime protoDate,
    String defaultText,
  )?
  heatmapWeekLabelValueBuilder;
  final Widget? Function(
    BuildContext context,
    DateTime date,
    String defaultText,
  )?
  heatmapMonthLabelItemBuilder;
  final Widget? Function(
    BuildContext context,
    Widget Function(
      BuildContext, {
      Widget? Function(BuildContext context, int? dateDay)? valueBuilder,
    })
    childBuilder,
    int columnIndex,
    int rowIndex,
    DateTime date,
  )?
  heatmapCellBuilder;

  const HabitHeatmap({
    super.key,
    required this.firstday,
    this.descDailyGoalWidget,
    this.descTargetDaysWidget,
    this.descRecordsNumWidget,
    this.extraSummaryWidget,
    this.padding = EdgeInsets.zero,
    this.useSideBySideLayout = false,
    required this.startDate,
    required this.endedDate,
    this.colorMap,
    this.valueColorMap,
    this.selectedMap,
    this.onHeatmapTap,
    this.colorTipLeftHelperText = '',
    this.colorTipRightHelperText = '',
    this.heatmapWeekLabelValueBuilder,
    this.heatmapMonthLabelItemBuilder,
    this.heatmapCellBuilder,
  });

  static const _cellSize = Size.square(14.0);
  static const _cellSpace = 4.0;
  static const _weekLabelSpace = 4.0;

  @override
  Widget build(BuildContext context) {
    final ThemeData themeData = Theme.of(context);
    final TextTheme textTheme = themeData.textTheme;
    final localeTag = Localizations.localeOf(context).toLanguageTag();
    final useJalali = isJalaliEnabled(localeTag);
    final fa = isPersianLocale(localeTag);
    final weekLabelCellSize = fa
        ? const Size(56.0, 14.0)
        : const Size.square(14.0);
    final firstDayBorderColor = themeData.colorScheme.tertiary;

    Widget buildCalendar(BuildContext context) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final weekLabelWidth = weekLabelCellSize.width + _weekLabelSpace;
          final clippedHeatmapWidth = math.max(
            constraints.maxWidth - weekLabelWidth,
            0.0,
          );
          final clippedCols = math.max(
            (_cellSpace + clippedHeatmapWidth) ~/
                (_cellSize.width + _cellSpace),
            1,
          );
          final endOffsetRow = (endedDate.weekday + 7 - firstday) % 7;
          final clippedStartCandidate = endedDate.subtract(
            Duration(days: endOffsetRow + (clippedCols - 1) * 7),
          );
          final effectiveStart = clippedStartCandidate.isAfter(startDate)
              ? clippedStartCandidate
              : startDate;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (useJalali)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4.0),
                  child: JalaliHeatmapMonthHeader(
                    startDate: effectiveStart,
                    endedDate: endedDate,
                    firstDay: firstday,
                    cellSize: _cellSize,
                    cellSpaceBetween: _cellSpace,
                    weekLabelCellSize: weekLabelCellSize,
                    weekLabelSpaceBetweenHeatmap: _weekLabelSpace,
                    weekLabelLocation: CalendarWeekLabelPosition.right,
                    persianDigits: fa,
                    latinFallback: !fa,
                  ),
                ),
              HeatmapCalendar<num>(
                firstDay: firstday,
                startDate: startDate,
                endedDate: endedDate,
                withUTC: true,
                weekLabelFormatter: (date, locale) {
                  final tag = locale.toString();
                  if (isJalaliEnabled(tag) && isPersianLocale(tag)) {
                    return persianWeekdayFull(date);
                  }
                  return DateFormat('ccccc', tag).format(date);
                },
                monthLabelFormatter: (date, locale, {required showYear}) {
                  final tag = locale.toString();
                  if (isJalaliEnabled(tag)) {
                    final isFa = isPersianLocale(tag);
                    return formatJalaliMonthYear(
                      date,
                      includeYear: showYear,
                      persianDigits: isFa,
                      latinFallback: !isFa,
                    );
                  }
                  return DateFormat(
                    showYear ? 'yMMM' : 'MMM',
                    tag,
                  ).format(date);
                },
                colorMap: colorMap,
                valueColorMap: valueColorMap,
                selectedMap: selectedMap,
                cellSize: _cellSize,
                cellSpaceBetween: _cellSpace,
                weekLabalCellSize: weekLabelCellSize,
                weekLabelSpaceBetweenHeatmap: _weekLabelSpace,
                colorTipSpaceBetweenHeatmap: 4.0,
                style: const HeatmapCalendarStyle.defaults(
                  colorTipPosOffset: 16,
                  monthLabelTextSizeMultiple: 4,
                ),
                layoutParameters: HeatmapLayoutParameters.defaults(
                  weekLabelPosition: CalendarWeekLabelPosition.right,
                  monthLabelPosition: useJalali
                      ? null
                      : CalendarMonthLabelPosition.bottom,
                  colorTipPosition: useJalali
                      ? CalendarColorTipPosition.bottom
                      : CalendarColorTipPosition.top,
                ),
                switchParameters: const HeatmapSwitchParameters.defaults(
                  autoClipped: CalendarAutoChippedBasis.right,
                ),
                colorTipLeftHelper: Text(
                  colorTipLeftHelperText,
                  style: textTheme.labelSmall?.copyWith(
                    color: themeData.colorScheme.outline,
                  ),
                ),
                colorTipRightHelper: Text(
                  colorTipRightHelperText,
                  style: textTheme.labelSmall?.copyWith(
                    color: themeData.colorScheme.outline,
                  ),
                ),
                weekLabelValueBuilder: heatmapWeekLabelValueBuilder,
                monthLabelItemBuilder: heatmapMonthLabelItemBuilder,
                cellBuilder: (context, childBuilder, columnIndex, rowIndex, date) {
                  final Widget built = heatmapCellBuilder != null
                      ? (heatmapCellBuilder!(
                            context,
                            childBuilder,
                            columnIndex,
                            rowIndex,
                            date,
                          ) ??
                          childBuilder(context))
                      : childBuilder(context);
                  if (!useJalali) return built;
                  final isFirstOfMonth = toJalali(date).day == 1;
                  if (!isFirstOfMonth) return built;
                  return DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.all(Radius.circular(3.0)),
                      border: Border.all(
                        color: firstDayBorderColor,
                        width: 2.5,
                      ),
                    ),
                    child: built,
                  );
                },
              ),
            ],
          );
        },
      );
    }

    final heatmap = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onHeatmapTap,
      child: buildCalendar(context),
    );

    Widget buildWithVertical(BuildContext context) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          heatmap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (descDailyGoalWidget != null)
                Expanded(child: descDailyGoalWidget!),
              if (descTargetDaysWidget != null)
                Expanded(child: descTargetDaysWidget!),
              if (descRecordsNumWidget != null)
                Expanded(child: descRecordsNumWidget!),
            ],
          ),
          if (extraSummaryWidget != null) extraSummaryWidget!,
        ],
      );
    }

    Widget buildWithHorizontal(BuildContext context) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(flex: 5, child: heatmap),
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    ?descDailyGoalWidget,
                    ?descTargetDaysWidget,
                    ?descRecordsNumWidget,
                  ],
                ),
              ),
            ],
          ),
          if (extraSummaryWidget != null) extraSummaryWidget!,
        ],
      );
    }

    return Padding(
      padding: padding,
      child: useSideBySideLayout
          ? buildWithHorizontal(context)
          : buildWithVertical(context),
    );
  }
}

mixin HabitHeatmapColorChooseMixin<T extends StatefulWidget> on State<T> {
  Map<HabitDailyGoal, Color> buildHeatmapColorMap(BuildContext context) {
    final ThemeData themeData = Theme.of(context);
    final CustomColors? colorData = themeData.extension<CustomColors>();
    final viewmodel = context.read<HabitDetailViewModel>();
    return {
      HabitHeatMapColorMapDefine.skip:
          (colorData?.getColor(
                    viewmodel.habitColor!,
                    brightness: themeData.brightness,
                  ) ??
                  themeData.colorScheme.primary)
              .withValues(alpha: 0.12),
      HabitHeatMapColorMapDefine.uncomplate:
          (colorData?.getColor(
                    viewmodel.habitColor!,
                    brightness: themeData.brightness,
                  ) ??
                  themeData.colorScheme.primary)
              .withValues(alpha: 0.2),
      HabitHeatMapColorMapDefine.partiallyCompleted:
          (colorData?.getColor(
                    viewmodel.habitColor!,
                    brightness: themeData.brightness,
                  ) ??
                  themeData.colorScheme.primary)
              .withValues(alpha: 0.3),
      HabitHeatMapColorMapDefine.autoComplate:
          (colorData?.getColor(
                    viewmodel.habitColor!,
                    brightness: themeData.brightness,
                  ) ??
                  themeData.colorScheme.primary)
              .withValues(alpha: 0.5),
      HabitHeatMapColorMapDefine.complate:
          (colorData?.getColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.primary),
      HabitHeatMapColorMapDefine.overfulfil:
          (colorData?.getColor(
                    viewmodel.habitColor!,
                    brightness: themeData.brightness,
                  ) ??
                  themeData.colorScheme.primary)
              .darken(0.2),
    };
  }

  Map<HabitDailyGoal, Color> buildHeatmapValueColorMap(BuildContext context) {
    final ThemeData themeData = Theme.of(context);
    final CustomColors? colorData = themeData.extension<CustomColors>();
    final viewmodel = context.read<HabitDetailViewModel>();
    return {
      HabitHeatMapColorMapDefine.skip:
          colorData?.getColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.primary,
      HabitHeatMapColorMapDefine.uncomplate:
          colorData?.getColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.primary,
      HabitHeatMapColorMapDefine.partiallyCompleted:
          colorData?.getColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.primary,
      HabitHeatMapColorMapDefine.autoComplate:
          colorData?.getOnColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.onPrimary,
      HabitHeatMapColorMapDefine.complate:
          colorData?.getOnColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.onPrimary,
      HabitHeatMapColorMapDefine.overfulfil:
          colorData?.getOnColor(
            viewmodel.habitColor!,
            brightness: themeData.brightness,
          ) ??
          themeData.colorScheme.onPrimary,
    };
  }
}
