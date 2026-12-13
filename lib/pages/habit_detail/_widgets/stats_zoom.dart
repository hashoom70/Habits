// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kStatsZoomDefaultKey = 'stats_zoom_default';
const String kStatsZoomMinKey = 'stats_zoom_min';
const String kStatsZoomMaxKey = 'stats_zoom_max';
const String kStatsZoomCurrentKey = 'stats_zoom_current';

const double kStatsZoomDefaultScale = 1.0;
const double kStatsZoomDefaultMin = 0.7;
const double kStatsZoomDefaultMax = 2.0;

/// Holds and persists the two-finger zoom state of the habit statistics page.
///
/// The zoom only scales text and spacing that follow the text scaler inside
/// the statistics body; it never touches the stored data.
double _clamp(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

class StatsZoomController extends ChangeNotifier {
  StatsZoomController._();

  static final StatsZoomController instance = StatsZoomController._();

  double _default = kStatsZoomDefaultScale;
  double _min = kStatsZoomDefaultMin;
  double _max = kStatsZoomDefaultMax;
  double _current = kStatsZoomDefaultScale;
  bool _loaded = false;
  Future<void>? _loading;

  double get defaultScale => _default;
  double get minScale => _min;
  double get maxScale => _max;
  double get current => _current;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _min = _clamp(
        prefs.getDouble(kStatsZoomMinKey) ?? kStatsZoomDefaultMin,
        0.5,
        1.0,
      );
      _max = _clamp(
        prefs.getDouble(kStatsZoomMaxKey) ?? kStatsZoomDefaultMax,
        1.0,
        3.0,
      );
      _default = _clamp(
        prefs.getDouble(kStatsZoomDefaultKey) ?? kStatsZoomDefaultScale,
        _min,
        _max,
      );
      _current = _clamp(
        prefs.getDouble(kStatsZoomCurrentKey) ?? _default,
        _min,
        _max,
      );
    } on Object {
      // Keep the in-memory defaults when preferences are unavailable.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save(String key, double value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(key, value);
    } on Object {
      // The value still applies for this session.
    }
  }

  /// Live update while the fingers move; persisted by [commitCurrent].
  void updateCurrent(double value) {
    final next = _clamp(value, _min, _max);
    if (next == _current) return;
    _current = next;
    notifyListeners();
  }

  void commitCurrent() => unawaited(_save(kStatsZoomCurrentKey, _current));

  Future<void> setDefault(double value) async {
    _default = _clamp(value, _min, _max);
    await _save(kStatsZoomDefaultKey, _default);
    notifyListeners();
  }

  Future<void> setMin(double value) async {
    _min = _clamp(value, 0.5, 1.0);
    if (_default < _min) _default = _min;
    if (_current < _min) _current = _min;
    await _save(kStatsZoomMinKey, _min);
    await _save(kStatsZoomDefaultKey, _default);
    await _save(kStatsZoomCurrentKey, _current);
    notifyListeners();
  }

  Future<void> setMax(double value) async {
    _max = _clamp(value, 1.0, 3.0);
    if (_default > _max) _default = _max;
    if (_current > _max) _current = _max;
    await _save(kStatsZoomMaxKey, _max);
    await _save(kStatsZoomDefaultKey, _default);
    await _save(kStatsZoomCurrentKey, _current);
    notifyListeners();
  }

  /// Back to the default size (also the target of the in-page reset button).
  Future<void> resetToDefault() async {
    _current = _default;
    await _save(kStatsZoomCurrentKey, _current);
    notifyListeners();
  }

  /// Restores every zoom setting to its factory value.
  Future<void> resetAll() async {
    _min = kStatsZoomDefaultMin;
    _max = kStatsZoomDefaultMax;
    _default = kStatsZoomDefaultScale;
    _current = kStatsZoomDefaultScale;
    await _save(kStatsZoomMinKey, _min);
    await _save(kStatsZoomMaxKey, _max);
    await _save(kStatsZoomDefaultKey, _default);
    await _save(kStatsZoomCurrentKey, _current);
    notifyListeners();
  }

  bool get isLoaded => _loaded;
}

/// Watches two pointers on top of [child] and turns pinch in / pinch out into
/// zoom changes. It only listens to raw pointer events, so it does not take
/// part in the gesture arena: scrolling, taps and chart touches keep working.
class StatsZoomGestureDetector extends StatefulWidget {
  final Widget child;

  const StatsZoomGestureDetector({super.key, required this.child});

  @override
  State<StatsZoomGestureDetector> createState() =>
      _StatsZoomGestureDetectorState();
}

class _StatsZoomGestureDetectorState extends State<StatsZoomGestureDetector> {
  final Map<int, Offset> _pointers = <int, Offset>{};
  double? _startDistance;
  double _startScale = 1.0;

  @override
  void initState() {
    super.initState();
    unawaited(StatsZoomController.instance.ensureLoaded());
  }

  double _distance() {
    final points = _pointers.values.take(2).toList();
    return (points[0] - points[1]).distance;
  }

  void _onDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.position;
    if (_pointers.length == 2) {
      _startDistance = _distance();
      _startScale = StatsZoomController.instance.current;
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.position;
    final start = _startDistance;
    if (_pointers.length != 2 || start == null || start < 24.0) return;
    StatsZoomController.instance.updateCurrent(
      _startScale * (_distance() / start),
    );
  }

  void _onEnd(PointerEvent event) {
    final wasPinching = _startDistance != null;
    _pointers.remove(event.pointer);
    if (_pointers.length < 2) {
      _startDistance = null;
      if (wasPinching) StatsZoomController.instance.commitCurrent();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onEnd,
      onPointerCancel: _onEnd,
      child: widget.child,
    );
  }
}

/// Applies the current zoom to the text scaler of everything below it. Works
/// for sliver children too (it only inserts a [MediaQuery]).
class StatsZoomTextScale extends StatelessWidget {
  final Widget child;

  const StatsZoomTextScale({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StatsZoomController.instance,
      builder: (context, _) {
        final zoom = StatsZoomController.instance.current;
        if (zoom == 1.0) return child;
        final media = MediaQuery.of(context);
        final base = media.textScaler.scale(10.0) / 10.0;
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(base * zoom)),
          child: child,
        );
      },
    );
  }
}

/// Small "back to default size" button shown only while the page is zoomed.
class StatsZoomResetButton extends StatelessWidget {
  final bool fa;

  const StatsZoomResetButton({super.key, this.fa = false});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StatsZoomController.instance,
      builder: (context, _) {
        final c = StatsZoomController.instance;
        if ((c.current - c.defaultScale).abs() < 0.01) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: c.resetToDefault,
            icon: const Icon(Icons.zoom_out_map, size: 18),
            label: Text(fa ? 'اندازه پیش‌فرض' : 'Default size'),
          ),
        );
      },
    );
  }
}
