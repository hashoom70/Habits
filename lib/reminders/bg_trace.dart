// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:shared_preferences/shared_preferences.dart';

/// A tiny trace of what the background handler of the notification buttons
/// did, kept in the preferences (a ring buffer of the last lines).
///
/// A notification button runs in a separate background isolate, where nothing
/// is visible. When a button seems to do nothing, this trace shows how far it
/// got (it is displayed in the sticky status dialog of the settings page).
const String _kTraceKey = 'pref_bg_trace';
const int _kTraceMaxLines = 24;

String _two(int v) => v.toString().padLeft(2, '0');

String _stamp(DateTime t) =>
    '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

/// Appends [message] (never throws).
Future<void> traceBackground(String message) async {
  try {
    // No reload here: every platform call counts when the process may be
    // stopped by the system any moment after the broadcast.
    final prefs = await SharedPreferences.getInstance();
    final lines = List<String>.of(prefs.getStringList(_kTraceKey) ?? const []);
    lines.add('${_stamp(DateTime.now())} $message');
    while (lines.length > _kTraceMaxLines) {
      lines.removeAt(0);
    }
    await prefs.setStringList(_kTraceKey, lines);
  } on Object {
    // A trace must never break the button it traces.
  }
}

/// The last trace lines, oldest first.
Future<List<String>> readBackgroundTrace() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return List<String>.of(prefs.getStringList(_kTraceKey) ?? const []);
  } on Object {
    return const [];
  }
}

Future<void> clearBackgroundTrace() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kTraceKey);
  } on Object {
    // ignore
  }
}
