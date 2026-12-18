import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_reminder/core/services/alarm_schedule.dart';
import 'package:medicine_reminder/core/shared/models.dart';

void main() {
  final start = DateTime(2026, 12, 19);
  final end = DateTime(2026, 12, 20);
  final first = Medicine.fromMap({
    'id': 'a',
    'name': 'A',
    'startDate': start.toIso8601String(),
    'endDate': end.toIso8601String(),
    'reminderTimes': ['08:00', '08:00'],
    'alarmEnabled': true,
  });
  final second = first.copyWith(id: 'b', name: 'B');

  test('group by local date and minute, respecting course dates and edits', () {
    final medicines = [
      first,
      second.copyWith(startDate: end, reminderTimes: ['08:00', '10:00']),
      first.copyWith(id: 'off', alarmEnabled: false),
    ];
    final plan = planMedicineAlarms(
      medicines,
      start.subtract(const Duration(days: 1)),
    );
    expect(plan.values.map((a) => a.notificationSettings.body), [
      'A',
      'A, B',
      'B',
    ]);
    expect(plan.keys.toSet(), hasLength(3));
    final edited = planMedicineAlarms(
      [
        second.copyWith(reminderTimes: ['09:00']),
      ],
      start,
      existing: plan.values,
    );
    expect(edited.values.every((a) => a.dateTime.hour == 9), isTrue);
    expect(edited, hasLength(2));
    expect(planMedicineAlarms([], start, existing: plan.values), isEmpty);
  });

  test(
    'snooze merges into an occupied minute and survives restart and disable',
    () {
      final later = first.copyWith(
        id: 'c',
        name: 'C',
        reminderTimes: ['08:05'],
      );
      final medicines = [first, second, later];
      final due = DateTime(2026, 12, 19, 8);
      final active = planMedicineAlarms(medicines, start)[alarmMinute(due)]!;
      final now = due.add(const Duration(seconds: 10));
      final next = due.add(const Duration(minutes: 5));
      final snoozed = planMedicineAlarms(medicines, now, snooze: active);
      expect(snoozed[alarmMinute(next)]!.notificationSettings.body, 'A, B, C');
      expect(snoozed.containsKey(active.id), isFalse);
      final restored = planMedicineAlarms(
        [first, later],
        now,
        existing: snoozed.values,
      );
      expect(restored[alarmMinute(next)]!.notificationSettings.body, 'A, C');
      expect(restored, hasLength(3));
    },
  );
}
