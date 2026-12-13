// Copyright 2026 mhabit fork contributors
// Licensed under the Apache License, Version 2.0.

import 'package:flutter/foundation.dart' show FlutterErrorDetails, kReleaseMode;
import 'package:flutter/widgets.dart';

/// In a release build Flutter replaces a widget that failed while building
/// with a plain light-grey box that has no text and takes all the space its
/// parent offers. Inside a scrolling settings page that is a huge empty grey
/// rectangle covering the rest of the page, and nothing says what went wrong.
///
/// This swaps it for a small, bounded line with the error text, so a broken
/// widget can never hide its neighbours and the cause can be read (and sent
/// in a screenshot). Debug builds keep Flutter's own red error screen.
void installBoundedErrorWidget() {
  if (!kReleaseMode) return;
  ErrorWidget.builder = _buildBoundedError;
}

Widget _buildBoundedError(FlutterErrorDetails details) {
  final text = details.exceptionAsString().replaceAll('\n', ' ');
  final short = text.length > 180 ? '${text.substring(0, 180)}...' : text;
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 64),
        child: Text(
          'Error: $short',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.normal,
            color: Color(0xFFB3261E),
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}
