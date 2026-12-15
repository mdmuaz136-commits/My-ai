import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/scheduler/schedule_logic.dart';

void main() {
  final monday1010 = DateTime(2026, 12, 14, 10, 10); // সোমবার

  test('daily: later today or tomorrow', () {
    final next = nextRun('daily', '09:00', monday1010);
    expect(next, DateTime(2026, 12, 15, 9, 0)); // আজ ৯টা গত হয়ে গেছে

    final next2 = nextRun('daily', '12:00', monday1010);
    expect(next2, DateTime(2026, 12, 14, 12, 0));
  });

  test('once: future only', () {
    final future = monday1010.add(const Duration(hours: 2));
    final next = nextRun('once',
        (future.millisecondsSinceEpoch).toString(), monday1010);
    expect(next, future);

    final past = monday1010.subtract(const Duration(hours: 2));
    expect(nextRun('once', (past.millisecondsSinceEpoch).toString(), monday1010),
        isNull);
  });

  test('weekly: next matching weekday', () {
    // বুধবার (3) ১০:০০
    final next = nextRun('weekly', '3,10:00', monday1010);
    expect(next, DateTime(2026, 12, 16, 10, 0));
  });

  test('custom: interval minutes', () {
    final next = nextRun('custom', 'every:30', monday1010);
    expect(next, monday1010.add(const Duration(minutes: 30)));
  });

  test('invalid specs return null', () {
    expect(nextRun('daily', 'xx:yy', monday1010), isNull);
    expect(nextRun('weekly', '9,10:00', monday1010), isNull);
  });
}
