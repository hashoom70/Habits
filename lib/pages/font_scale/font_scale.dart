// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'app_font_scale';

/// App-wide text scale (1.0 = system size). Applied in the app entry.
final ValueNotifier<double> appFontScale = ValueNotifier<double>(1.0);

Future<void> loadAppFontScale() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    appFontScale.value = (prefs.getDouble(_prefsKey) ?? 1.0).clamp(0.8, 1.6).toDouble();
  } on Object {
    // keep the default scale
  }
}

Future<void> _saveAppFontScale(double value) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsKey, value);
  } on Object {
    // not persisted, still applied for this session
  }
}

/// Slider dialog; text wraps to the next line when it no longer fits.
Future<void> showFontScaleDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('اندازه‌ی فونت'),
    content: ValueListenableBuilder<double>(
      valueListenable: appFontScale,
      builder: (context, scale, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'نمونه‌ی متن ۱۲۳ Abc',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          Slider(
            min: 0.8,
            max: 1.6,
            divisions: 8,
            label: '${(scale * 100).round()}٪',
            value: scale.clamp(0.8, 1.6).toDouble(),
            onChanged: (v) => appFontScale.value = v,
            onChangeEnd: _saveAppFontScale,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () {
          appFontScale.value = 1.0;
          _saveAppFontScale(1.0);
        },
        child: const Text('پیش‌فرض'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('تأیید'),
      ),
    ],
  ),
);
