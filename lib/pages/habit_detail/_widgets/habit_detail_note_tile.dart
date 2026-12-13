// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../extensions/context_extensions.dart';
import '../../habits_display/_providers/habit_summary.dart';
import '../_providers/habit_detail.dart';

/// Persistent habit note/description backed directly by SQLite `mh_habits.desc`.
///
/// Saves immediately on submit, focus loss, clear/delete, or page exit so edits
/// are never dropped, and updates both the detail page and habit lists.
class HabitDetailNoteTile extends StatefulWidget {
  final String habitUUID;
  final String? localeName;

  const HabitDetailNoteTile({
    super.key,
    required this.habitUUID,
    this.localeName,
  });

  @override
  State<HabitDetailNoteTile> createState() => _HabitDetailNoteTileState();
}

class _HabitDetailNoteTileState extends State<HabitDetailNoteTile> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  HabitDetailViewModel? _detailVm;
  HabitDetailAdapter? _summaryAdapter;
  String _lastPersisted = '';
  bool _saving = false;
  bool _migrated = false;

  String get _legacyKey => 'habit_note_${widget.habitUUID}';

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm = context.read<HabitDetailViewModel>();
    _summaryAdapter = context.maybeRead<HabitDetailAdapter>();
    if (!identical(_detailVm, vm)) {
      _detailVm?.removeListener(_syncFromVm);
      _detailVm = vm;
      _detailVm!.addListener(_syncFromVm);
    }
    _syncFromVm();
    if (!_migrated) {
      _migrated = true;
      unawaited(_migrateLegacyNoteIfNeeded());
    }
  }

  void _syncFromVm() {
    final vmDesc = _detailVm?.habitDesc ?? '';
    if (!_focusNode.hasFocus && _controller.text != vmDesc) {
      _controller.text = vmDesc;
    }
    _lastPersisted = vmDesc;
  }

  Future<void> _migrateLegacyNoteIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_legacyKey);
      if (legacy == null || legacy.trim().isEmpty) return;
      final currentDbDesc = _detailVm?.habitDesc ?? '';
      if (currentDbDesc.trim().isEmpty) {
        final ok = await _saveText(legacy);
        if (ok) {
          await prefs.remove(_legacyKey);
          if (mounted && !_focusNode.hasFocus) {
            _controller.text = legacy;
          }
        }
      } else {
        await prefs.remove(_legacyKey);
      }
    } on Object {
      // Best-effort legacy note migration.
    }
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      unawaited(_flushIfDirty());
    }
  }

  Future<void> _flushIfDirty() async {
    final current = _controller.text;
    if (current == _lastPersisted) return;
    await _saveText(current);
  }

  Future<bool> _saveText(String value) async {
    final vm = _detailVm;
    if (vm == null || !vm.mounted) return false;
    if (_saving && value == _lastPersisted) return true;
    if (mounted) {
      setState(() => _saving = true);
    } else {
      _saving = true;
    }
    try {
      final ok = await vm.updateHabitDesc(value, summary: _summaryAdapter);
      if (ok) {
        _lastPersisted = value;
      }
      return ok;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      } else {
        _saving = false;
      }
    }
  }

  Future<void> _clearNote() async {
    _controller.clear();
    await _saveText('');
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    final pending = _controller.text;
    final vm = _detailVm;
    final summary = _summaryAdapter;
    vm?.removeListener(_syncFromVm);
    if (pending != _lastPersisted && vm != null && vm.mounted) {
      unawaited(vm.updateHabitDesc(pending, summary: summary));
    }
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fa = widget.localeName?.startsWith('fa') ?? false;
    final isDirty = _controller.text != _lastPersisted;
    final hasText = _controller.text.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        minLines: 1,
        maxLines: 4,
        maxLength: 400,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onEditingComplete: () {
          _focusNode.unfocus();
          unawaited(_flushIfDirty());
        },
        onSubmitted: (_) => unawaited(_flushIfDirty()),
        decoration: InputDecoration(
          isDense: true,
          counterText: '',
          labelText: fa ? 'یادداشت و توضیح عادت' : 'Habit note',
          hintText: fa
              ? 'یادداشت کوتاه (در لیست عادت‌ها هم نمایش داده می‌شود)…'
              : 'Short note (shown inline in habit lists)…',
          prefixIcon: const Icon(Icons.sticky_note_2_outlined, size: 20),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isDirty)
                IconButton(
                  tooltip: fa ? 'ذخیره یادداشت' : 'Save note',
                  onPressed: _saving ? null : () => unawaited(_flushIfDirty()),
                  icon: const Icon(Icons.check_rounded, size: 20),
                ),
              if (hasText)
                IconButton(
                  tooltip: fa ? 'حذف یادداشت' : 'Clear note',
                  onPressed: _saving ? null : () => unawaited(_clearNote()),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
            ],
          ),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}
