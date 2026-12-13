// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:material_ui/material_ui.dart';

import '../../extensions/custom_color_extensions.dart';
import '../../models/habit_color.dart';
import '../../theme/color.dart';
import '../../utils/app_clock.dart';
import '../../utils/jalali_date.dart';

Future<DateTime?> showJalaliDatePickerDialog({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  HabitColor? color,
  int firstDay = DateTime.saturday,
}) {
  return showDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    builder: (context) => JalaliDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      color: color,
      firstDay: firstDay,
    ),
  );
}

class JalaliDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final HabitColor? color;
  final int firstDay;

  const JalaliDatePickerDialog({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.color,
    this.firstDay = DateTime.saturday,
  });

  @override
  State<JalaliDatePickerDialog> createState() => _JalaliDatePickerDialogState();
}

class _JalaliDatePickerDialogState extends State<JalaliDatePickerDialog> {
  late JalaliDate _selected;
  late JalaliDate _displayedMonth;
  late JalaliDate _firstJalali;
  late JalaliDate _lastJalali;
  bool _pickingYear = false;

  @override
  void initState() {
    super.initState();
    _firstJalali = toJalali(widget.firstDate);
    _lastJalali = toJalali(widget.lastDate);
    var init = toJalali(widget.initialDate);
    if (init.compareTo(_firstJalali) < 0) init = _firstJalali;
    if (init.compareTo(_lastJalali) > 0) init = _lastJalali;
    _selected = init;
    _displayedMonth = JalaliDate(init.year, init.month, 1);
  }

  DateTime _toPlainDate(JalaliDate j) => fromJalali(j.year, j.month, j.day);

  bool _isInRange(JalaliDate j) =>
      j.compareTo(_firstJalali) >= 0 && j.compareTo(_lastJalali) <= 0;

  bool _canPrevMonth() {
    final prev = _displayedMonth.addMonths(-1);
    final prevEnd = JalaliDate(
      prev.year,
      prev.month,
      jalaliMonthLength(prev.year, prev.month),
    );
    return prevEnd.compareTo(_firstJalali) >= 0;
  }

  bool _canNextMonth() {
    final next = _displayedMonth.addMonths(1);
    return next.compareTo(_lastJalali) <= 0;
  }

  List<int> _orderedWeekdays() {
    // Default week order starts Saturday for Jalali calendar.
    final start = widget.firstDay;
    return List<int>.generate(7, (i) {
      final w = ((start - 1 + i) % 7) + 1;
      return w;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final customColors = theme.extension<CustomColors>();
    final accent = (widget.color != null
            ? customColors?.getColor(widget.color!, brightness: theme.brightness)
            : null) ??
        scheme.primary;
    final onAccent = (widget.color != null
            ? customColors?.getOnColor(
                widget.color!,
                brightness: theme.brightness,
              )
            : null) ??
        scheme.onPrimary;

    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final fa = isPersianLocale(localeTag) ||
        Directionality.of(context) == TextDirection.rtl;
    final digitsFa = isPersianLocale(localeTag);

    String fmtDigits(Object v) => digitsFa ? toPersianDigits(v) : v.toString();

    final todayG = AppClock().now();
    final todayJ = toJalali(todayG);
    final canSelectToday = _isInRange(todayJ);

    final selectedDateG = _toPlainDate(_selected);
    final headerText = formatJalaliFullDate(
      selectedDateG,
      persianDigits: digitsFa,
      latinFallback: !fa,
    );
    final monthTitle =
        '${persianMonthName(_displayedMonth.month, latinFallback: !fa)} ${fmtDigits(_displayedMonth.year)}';

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            fa ? 'انتخاب تاریخ (شمسی)' : 'Select date (Jalali)',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            headerText,
            style: theme.textTheme.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _pickingYear = !_pickingYear),
                  icon: Icon(
                    _pickingYear
                        ? Icons.arrow_drop_up
                        : Icons.arrow_drop_down,
                    size: 20,
                  ),
                  label: Text(
                    monthTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                if (!_pickingYear) ...[
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _canPrevMonth()
                        ? () => setState(
                              () => _displayedMonth =
                                  _displayedMonth.addMonths(-1),
                            )
                        : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _canNextMonth()
                        ? () => setState(
                              () =>
                                  _displayedMonth = _displayedMonth.addMonths(1),
                            )
                        : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            if (_pickingYear)
              _buildYearGrid(theme, accent, onAccent, fmtDigits)
            else
              _buildMonthGrid(
                theme,
                scheme,
                accent,
                onAccent,
                todayJ,
                fa,
                fmtDigits,
              ),
          ],
        ),
      ),
      actions: [
        if (canSelectToday)
          TextButton(
            onPressed: () {
              setState(() {
                _selected = todayJ;
                _displayedMonth = JalaliDate(todayJ.year, todayJ.month, 1);
                _pickingYear = false;
              });
            },
            child: Text(fa ? 'امروز' : 'Today'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(
            MaterialLocalizations.of(context).cancelButtonLabel,
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: onAccent,
          ),
          onPressed: () => Navigator.of(context).pop(selectedDateG),
          child: Text(
            MaterialLocalizations.of(context).okButtonLabel,
          ),
        ),
      ],
    );
  }

  Widget _buildYearGrid(
    ThemeData theme,
    Color accent,
    Color onAccent,
    String Function(Object) fmtDigits,
  ) {
    final minY = _firstJalali.year;
    final maxY = _lastJalali.year;
    final years = List<int>.generate(maxY - minY + 1, (i) => minY + i);
    final initialIdx = (_displayedMonth.year - minY).clamp(0, years.length - 1);
    final initialRow = initialIdx ~/ 3;
    final scrollController = ScrollController(
      initialScrollOffset: (initialRow > 1 ? (initialRow - 1) * 44.0 : 0.0),
    );
    return SizedBox(
      height: 248,
      child: GridView.builder(
        controller: scrollController,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 2.2,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
        itemCount: years.length,
        itemBuilder: (context, index) {
          final y = years[index];
          final selected = y == _displayedMonth.year;
          return InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              setState(() {
                var newMonth = JalaliDate(y, _displayedMonth.month, 1);
                if (newMonth.compareTo(
                      JalaliDate(_firstJalali.year, _firstJalali.month, 1),
                    ) <
                    0) {
                  newMonth = JalaliDate(_firstJalali.year, _firstJalali.month, 1);
                } else if (newMonth.compareTo(
                      JalaliDate(_lastJalali.year, _lastJalali.month, 1),
                    ) >
                    0) {
                  newMonth = JalaliDate(_lastJalali.year, _lastJalali.month, 1);
                }
                _displayedMonth = newMonth;
                _pickingYear = false;
              });
            },
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? accent : null,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                fmtDigits(y),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: selected ? onAccent : theme.colorScheme.onSurface,
                  fontWeight: selected ? FontWeight.bold : null,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMonthGrid(
    ThemeData theme,
    ColorScheme scheme,
    Color accent,
    Color onAccent,
    JalaliDate todayJ,
    bool fa,
    String Function(Object) fmtDigits,
  ) {
    final weekdays = _orderedWeekdays();
    final firstOfMonthG = _toPlainDate(_displayedMonth);
    final leadingEmpty = weekdays.indexOf(firstOfMonthG.weekday);
    final daysInMonth =
        jalaliMonthLength(_displayedMonth.year, _displayedMonth.month);
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: weekdays.map((w) {
            final label = fa
                ? persianWeekdayShortByIndex(w)
                : const ['', 'M', 'T', 'W', 'T', 'F', 'S', 'S'][w];
            return Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 2),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 1.05,
          ),
          itemCount: totalCells,
          itemBuilder: (context, index) {
            final dayNum = index - leadingEmpty + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const SizedBox.shrink();
            }
            final cellDate =
                JalaliDate(_displayedMonth.year, _displayedMonth.month, dayNum);
            final enabled = _isInRange(cellDate);
            final isSelected = cellDate == _selected;
            final isToday = cellDate == todayJ;

            return Center(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: enabled
                    ? () => setState(() => _selected = cellDate)
                    : null,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? accent : null,
                    shape: BoxShape.circle,
                    border: isToday && !isSelected
                        ? Border.all(color: accent, width: 1.4)
                        : null,
                  ),
                  child: Text(
                    fmtDigits(dayNum),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isSelected
                          ? onAccent
                          : (enabled
                                ? scheme.onSurface
                                : scheme.onSurface.withValues(alpha: 0.32)),
                      fontWeight:
                          (isSelected || isToday) ? FontWeight.bold : null,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
