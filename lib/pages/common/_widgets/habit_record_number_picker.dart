// Copyright 2023 Fries_I23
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
import 'dart:math' as math;

import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/consts.dart';
import '../../../common/re.dart';
import '../../../common/types.dart';
import '../../../extensions/colorscheme_extensions.dart';
import '../../../extensions/num_extensions.dart';
import '../../../l10n/localizations.dart';
import '../../../models/habit_color.dart';
import '../../../models/habit_daily_goal.dart';
import '../../../models/habit_daily_record_form.dart';
import '../../../models/habit_date.dart';
import '../../../models/habit_form.dart';
import '../../../utils/jalali_date.dart';
import '../../../widgets/widgets.dart';
import 'habit_input_helper.dart';

const _kDefaultHabitRecordChipListHeight = 46.0;

Future<HabitDailyGoal?> showHabitRecordCustomNumberPickerDialog({
  required BuildContext context,
  required HabitDailyRecordForm recordForm,
  required HabitRecordStatus recordStatus,
  HabitDailyGoal? targetExtraValue,
  HabitDate? recordDate,
  HabitColor? color,
  String? initialNote,
  FutureOr<void> Function(String note)? onSkip,
  FutureOr<void> Function(String note)? onNoteSaved,
  VoidCallback? onDelete,
}) async {
  return showDialog<HabitDailyGoal>(
    context: context,
    builder: (context) => ThemeWithCustomColors(
      color: color,
      child: HabitRecordCustomNumberPickerDialog(
        recordForm: recordForm,
        recordStatus: recordStatus,
        recordTargetExtraValue: targetExtraValue,
        recordDate: recordDate,
        initialNote: initialNote,
        onSkip: onSkip,
        onNoteSaved: onNoteSaved,
        onDelete: onDelete,
      ),
    ),
  );
}

class HabitRecordCustomNumberPickerDialog extends StatefulWidget {
  final HabitDailyRecordForm recordForm;
  final HabitRecordStatus recordStatus;
  final HabitDailyGoal? recordTargetExtraValue;
  final HabitDate? recordDate;
  final String? initialNote;
  final FutureOr<void> Function(String note)? onSkip;
  final FutureOr<void> Function(String note)? onNoteSaved;
  final VoidCallback? onDelete;

  const HabitRecordCustomNumberPickerDialog({
    super.key,
    required this.recordForm,
    required this.recordStatus,
    this.recordTargetExtraValue,
    this.recordDate,
    this.initialNote,
    this.onSkip,
    this.onNoteSaved,
    this.onDelete,
  });

  @override
  State<StatefulWidget> createState() => _HabitRecordCustomNumberPickerDialog();
}

class _HabitRecordCustomNumberPickerDialog
    extends State<HabitRecordCustomNumberPickerDialog> {
  static const double dialogMaxWidth = 380.0;

  late final TextEditingController _inputController;
  late final TextEditingController _noteController;
  late final FocusNode _noteFocusNode;

  HabitDailyGoal? _result;

  @override
  void initState() {
    var initText = '';
    switch (widget.recordStatus) {
      case HabitRecordStatus.unknown:
      case HabitRecordStatus.done:
        initText = widget.recordForm.value.toSimpleString();
        _result = widget.recordForm.value;
        break;
      case HabitRecordStatus.skip:
        initText = widget.recordForm.targetValue.toSimpleString();
        _result = widget.recordForm.targetValue;
        break;
    }
    _inputController = TextEditingController(text: initText);
    _noteController = TextEditingController(text: widget.initialNote ?? '');
    _noteFocusNode = FocusNode();
    super.initState();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _noteController.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  num? _parseNumericText(String raw) {
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    var normalized = raw.trim();
    for (var i = 0; i < 10; i++) {
      normalized = normalized
          .replaceAll(persian[i], '$i')
          .replaceAll(arabic[i], '$i');
    }
    normalized = normalized.replaceAll(RegExp('[,٫،]'), '.');
    return num.tryParse(normalized);
  }

  bool _isTextFieldIncreaseButtonEnabled() {
    final current = _result;
    return current == null || current < maxHabitdailyGoal;
  }

  bool _isTextFieldDecreaseButtonEnabled() {
    final current = _result;
    return current == null || current > minHabitDailyGoal;
  }

  void _stepValue(num delta) {
    final currentValue = _parseNumericText(_inputController.text) ?? 0;
    num newValue = currentValue + delta;
    if (newValue < minHabitDailyGoal) newValue = minHabitDailyGoal;
    if (newValue > maxHabitdailyGoal) newValue = maxHabitdailyGoal;
    _inputController.text = newValue.toSimpleString(fixedDigit: 2);
    _inputController.selection = TextSelection.collapsed(
      offset: _inputController.text.length,
    );
    _result = onDailyGoalTextInputChanged(
      newValue,
      controller: _inputController,
      allowInputZero: true,
    );
    setState(() {});
  }

  void _onTextFieldValueChanged(String value) {
    final newDailyGoal =
        _parseNumericText(value) ??
        HabitDailyGoalContainer(
          type: widget.recordForm.habitType,
        ).defaultDailyGoal;
    _result = onDailyGoalTextInputChanged(
      newDailyGoal,
      controller: _inputController,
      allowInputZero: true,
    );
    setState(() {});
  }

  void _onChipValueChanged(num? newValue) {
    if (newValue != null) {
      setState(() {
        _result = newValue;
        _inputController.text = _result!.toSimpleString();
        _inputController.selection = TextSelection.collapsed(
          offset: _inputController.text.length,
        );
      });
    }
  }

  Future<void> _onSavePressed() async {
    final value = _parseNumericText(_inputController.text) ?? _result ?? widget.recordForm.value;
    if (widget.onNoteSaved != null) {
      await widget.onNoteSaved!(_noteController.text.trim());
    }
    if (!mounted) return;
    Navigator.pop(context, value);
  }

  Future<void> _onSkipPressed() async {
    if (widget.onSkip != null) {
      await widget.onSkip!(_noteController.text.trim());
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _onDeletePressed() async {
    if (!mounted) return;
    final onDelete = widget.onDelete;
    if (onDelete == null) {
      Navigator.pop(context);
      return;
    }
    final route = ModalRoute.of(context);
    final l10n = L10n.of(context);
    final confirmed = await showAdaptiveConfirmDialog(
      context: context,
      title: Text(
        l10n?.habitRecord_deleteConfirmDialog_title(1) ?? 'Delete check-in?',
      ),
      confirmLabel: l10n?.habitRecord_delete_buttonText(1) ?? 'Delete check-in',
      isDestructiveAction: true,
    );
    if (confirmed != true || !mounted || route?.isCurrent != true) return;
    Navigator.of(context).pop();
    onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;
    final l10n = L10n.of(context);
    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final fa = (localeTag ?? 'fa').startsWith('fa');

    Widget buildChipList(BuildContext context, BoxConstraints constraints) {
      final complateStatus = widget.recordForm.complateStatus;
      final isNegative = widget.recordForm.habitType == HabitType.negative;
      return _NormalHabitRecordChipList(
        height: _kDefaultHabitRecordChipListHeight,
        value: widget.recordForm.value,
        targetValue: isNegative
            ? (widget.recordTargetExtraValue ?? widget.recordForm.targetValue)
            : widget.recordForm.targetValue,
        recordTargetExtraValue: isNegative
            ? widget.recordForm.targetValue
            : widget.recordTargetExtraValue,
        width: math.min(constraints.maxWidth, dialogMaxWidth),
        showCurrentValChip:
            complateStatus != HabitDailyComplateStatus.ok &&
            complateStatus != HabitDailyComplateStatus.zero,
        showZeroValChip: true,
        showExtraValChip: isNegative
            ? (widget.recordTargetExtraValue != null &&
                  widget.recordTargetExtraValue! != widget.recordForm.targetValue)
            : widget.recordTargetExtraValue != null,
        showNormalValChip: true,
        onNormalValChipTapped: _onChipValueChanged,
        onZeroValChipTapped: _onChipValueChanged,
        onExtraValChipTapped: _onChipValueChanged,
        onCurrentValChipTapped: _onChipValueChanged,
      );
    }

    final dateCaption = widget.recordDate != null
        ? (isJalaliEnabled(localeTag)
              ? formatJalaliFullDate(widget.recordDate!, persianDigits: fa)
              : DateFormat.yMMMd(l10n?.localeName).format(widget.recordDate!))
        : null;

    final saveLabel = l10n?.habitDetail_changeGoal_saveText ?? (fa ? 'ذخیره' : 'Save');

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveWidth = math.min(
          constraints.maxWidth - 32,
          dialogMaxWidth,
        );
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colorScheme.outlineVariant, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: math.max(260.0, effectiveWidth)),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (dateCaption != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Text(
                        dateCaption,
                        textAlign: TextAlign.center,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  // Top Notes Area (EditableText so find.byType(TextField) uniquely
                  // addresses the numeric goal input in tests).
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _noteFocusNode.requestFocus(),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 84),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      alignment: Alignment.center,
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _noteController,
                        builder: (context, value, child) => Stack(
                          alignment: Alignment.center,
                          children: [
                            if (value.text.isEmpty)
                              Text(
                                fa ? 'یادداشت‌ها' : 'Notes',
                                textAlign: TextAlign.center,
                                style: textTheme.titleMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                            EditableText(
                              controller: _noteController,
                              focusNode: _noteFocusNode,
                              style:
                                  textTheme.bodyLarge ??
                                  TextStyle(color: colorScheme.onSurface),
                              cursorColor: colorScheme.primary,
                              backgroundCursorColor: colorScheme.surfaceContainerHighest,
                              textAlign: TextAlign.center,
                              maxLines: 4,
                              minLines: 1,
                              keyboardType: TextInputType.multiline,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: buildChipList(context, constraints),
                  ),
                  Divider(height: 1, thickness: 1, color: colorScheme.outlineVariant),
                  // 4-cell Loop-style bottom action strip:
                  // [ value (with +/-) | ذخیره | SKIP | ? (or delete) ]
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (_isTextFieldDecreaseButtonEnabled())
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => _stepValue(-1),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.remove,
                                        size: 16,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: TextField(
                                    controller: _inputController,
                                    textAlign: TextAlign.center,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                      signed: false,
                                    ),
                                    inputFormatters: [
                                      TextFormatterCustom.decimalr2,
                                    ],
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 8,
                                      ),
                                      filled: true,
                                      fillColor: colorScheme.primaryContainer
                                          .withValues(alpha: 0.35),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                        borderSide: BorderSide.none,
                                      ),
                                    ),
                                    onChanged: _onTextFieldValueChanged,
                                  ),
                                ),
                                if (_isTextFieldIncreaseButtonEnabled())
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => _stepValue(1),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.add,
                                        size: 16,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colorScheme.outlineVariant,
                        ),
                        Expanded(
                          flex: 3,
                          child: TextButton(
                            onPressed: _onSavePressed,
                            style: TextButton.styleFrom(
                              shape: const RoundedRectangleBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 14,
                              ),
                            ),
                            child: Text(
                              saveLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colorScheme.outlineVariant,
                        ),
                        Expanded(
                          flex: 3,
                          child: TextButton(
                            onPressed: _onSkipPressed,
                            style: TextButton.styleFrom(
                              shape: const RoundedRectangleBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 14,
                              ),
                            ),
                            child: const Text(
                              'SKIP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colorScheme.outlineVariant,
                        ),
                        Expanded(
                          flex: 2,
                          child: TextButton(
                            onPressed: _onDeletePressed,
                            style: TextButton.styleFrom(
                              shape: const RoundedRectangleBorder(),
                              foregroundColor: widget.onDelete != null
                                  ? colorScheme.error
                                  : colorScheme.onSurface,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 14,
                              ),
                            ),
                            child: widget.onDelete != null
                                ? const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '?',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      SizedBox(width: 2),
                                      Icon(Icons.delete_outline, size: 15),
                                    ],
                                  )
                                : const Text(
                                    '?',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NormalHabitRecordChipList extends StatelessWidget {
  final double? height;
  final double? width;
  final HabitDailyGoal value;
  final HabitDailyGoal targetValue;
  final HabitDailyGoal? recordTargetExtraValue;
  final bool showNormalValChip;
  final bool showZeroValChip;
  final bool showExtraValChip;
  final bool showCurrentValChip;
  final ValueChanged<HabitDailyGoal>? onNormalValChipTapped;
  final ValueChanged<HabitDailyGoal>? onZeroValChipTapped;
  final ValueChanged<HabitDailyGoal?>? onExtraValChipTapped;
  final ValueChanged<HabitDailyGoal>? onCurrentValChipTapped;

  const _NormalHabitRecordChipList({
    this.height,
    this.width,
    required this.value,
    required this.targetValue,
    this.recordTargetExtraValue,
    this.showNormalValChip = true,
    this.showZeroValChip = true,
    this.showExtraValChip = false,
    this.showCurrentValChip = false,
    this.onNormalValChipTapped,
    this.onZeroValChipTapped,
    this.onExtraValChipTapped,
    this.onCurrentValChipTapped,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final Widget normalValChip = ActionChip(
      avatar: const FittedBox(child: Icon(MdiIcons.checkCircle)),
      label: Text(
        l10n?.habitDetail_changeGoal_doneChipText(
              targetValue.toSimpleString(),
            ) ??
            'Done: ${targetValue.toSimpleString()}',
      ),
      onPressed: onNormalValChipTapped != null
          ? () => onNormalValChipTapped!(targetValue)
          : null,
    );

    final Widget zeroValChip = ActionChip(
      avatar: const FittedBox(child: Icon(MdiIcons.closeCircle)),
      label: l10n != null
          ? Text(l10n.habitDetail_changeGoal_undoneChipText)
          : const Text('Undone'),
      onPressed: onZeroValChipTapped != null
          ? () => onZeroValChipTapped!(minHabitDailyGoal)
          : null,
    );

    Widget? buildExtraValChip() {
      if (recordTargetExtraValue == null) return null;
      return ActionChip(
        avatar: const FittedBox(child: Icon(MdiIcons.checkUnderlineCircle)),
        label: Text(
          l10n?.habitDetail_changeGoal_extraChipText(
                recordTargetExtraValue!.toSimpleString(),
              ) ??
              'Extra: ${recordTargetExtraValue!.toSimpleString()}',
        ),
        onPressed: onExtraValChipTapped != null
            ? () => onExtraValChipTapped!(recordTargetExtraValue)
            : null,
      );
    }

    Widget buildLastValChip() {
      return ActionChip(
        label: Text(
          l10n?.habitDetail_changeGoal_currentChipText(
                value.toSimpleString(),
              ) ??
              'Current: ${value.toSimpleString()}',
        ),
        onPressed: onCurrentValChipTapped != null
            ? () => onCurrentValChipTapped!(value)
            : null,
      );
    }

    return ChipList(
      height: height,
      width: width,
      padding: EdgeInsets.zero,
      children: [
        if (showCurrentValChip) buildLastValChip(),
        if (showNormalValChip) normalValChip,
        if (showZeroValChip) zeroValChip,
        if (showExtraValChip) buildExtraValChip(),
      ],
    );
  }
}
