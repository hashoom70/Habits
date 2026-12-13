// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:material_ui/material_ui.dart';

import 'notification_data.dart';

/// Outcome of [showHabitValueEntryDialog]: a typed [value], or [skip].
final class HabitValueEntryResult {
  final double? value;
  final bool skip;

  const HabitValueEntryResult.value(double this.value) : skip = false;
  const HabitValueEntryResult.skip() : value = null, skip = true;
}

/// Loop-style small dialog opened from the reminder's "enter" button: a
/// number field with the numeric keypad, a save button and a skip button.
/// Dismissing it (tap outside / back) changes nothing.
Future<HabitValueEntryResult?> showHabitValueEntryDialog(
  BuildContext context, {
  required String title,
  String? unit,
  String? initialText,
}) {
  return showDialog<HabitValueEntryResult>(
    context: context,
    builder: (context) => _HabitValueEntryDialog(
      title: title,
      unit: unit,
      initialText: initialText,
    ),
  );
}

class _HabitValueEntryDialog extends StatefulWidget {
  final String title;
  final String? unit;
  final String? initialText;

  const _HabitValueEntryDialog({
    required this.title,
    this.unit,
    this.initialText,
  });

  @override
  State<_HabitValueEntryDialog> createState() => _HabitValueEntryDialogState();
}

class _HabitValueEntryDialogState extends State<_HabitValueEntryDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText ?? '',
  );
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = parseHabitNumberInput(_controller.text);
    if (value == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(HabitValueEntryResult.value(value));
  }

  @override
  Widget build(BuildContext context) {
    final fa =
        Localizations.maybeLocaleOf(context)?.languageCode.startsWith('fa') ??
        false;
    final unit = widget.unit?.trim();
    return AlertDialog(
      title: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        decoration: InputDecoration(
          suffixText: (unit == null || unit.isEmpty) ? null : unit,
          errorText: _invalid
              ? (fa ? 'یک عدد معتبر وارد کنید' : 'Enter a valid number')
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(const HabitValueEntryResult.skip()),
          child: Text(fa ? 'رد کردن' : 'Skip'),
        ),
        TextButton(onPressed: _save, child: Text(fa ? 'ذخیره' : 'Save')),
      ],
    );
  }
}
