import 'package:flutter_test/flutter_test.dart';
import 'package:mhabit/reminders/sticky_window.dart';

void main() {
  group('sticky window (03:30 cut-off)', () {
    test('lifetime of a 20:00 reminder runs to 03:30', () {
      final life = stickyLifetimeFrom(DateTime(2026, 12, 13, 20));
      expect(life, const Duration(hours: 7, minutes: 30));
    });

    test('reminder inside the night keeps its short window', () {
      final life = stickyLifetimeFrom(DateTime(2026, 12, 13, 2));
      expect(life, const Duration(hours: 1, minutes: 30));
    });

    test('window of a 20:00 reminder', () {
      expect(isInStickyWindow(DateTime(2026, 12, 13, 20), 20, 0), true);
      expect(isInStickyWindow(DateTime(2026, 12, 13, 23, 59), 20, 0), true);
      expect(isInStickyWindow(DateTime(2026, 12, 14, 3, 29), 20, 0), true);
      expect(isInStickyWindow(DateTime(2026, 12, 14, 3, 30), 20, 0), false);
      expect(isInStickyWindow(DateTime(2026, 12, 14, 10), 20, 0), false);
    });

    test('payload without a time is always allowed', () {
      expect(isPayloadInStickyWindow(null, DateTime(2026, 12, 14, 10)), true);
      expect(isPayloadInStickyWindow('{}', DateTime(2026, 12, 14, 10)), true);
    });

    test('payload time of day decides', () {
      const payload = '{"scheduledDate":"2026-12-13T20:00:00.000"}';
      expect(isPayloadInStickyWindow(payload, DateTime(2026, 12, 14, 1)), true);
      expect(
        isPayloadInStickyWindow(payload, DateTime(2026, 12, 14, 4)),
        false,
      );
    });
  });
}
