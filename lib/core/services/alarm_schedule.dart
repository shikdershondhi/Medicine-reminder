import 'dart:convert';

import 'package:alarm/alarm.dart';

import '../shared/models.dart';

int alarmMinute(DateTime time) => time.millisecondsSinceEpoch ~/ 60000;

DateTime _date(int minute) =>
    DateTime.fromMillisecondsSinceEpoch(minute * 60000);

String _clock(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

bool _withinCourse(Medicine medicine, DateTime time) {
  final start = medicine.startDate;
  final end = medicine.endDate;
  return !time.isBefore(DateTime(start.year, start.month, start.day)) &&
      time.isBefore(DateTime(end.year, end.month, end.day + 1));
}

// Each payload records which original dose(s) contributed to this alarm.
// This also lets a pending snooze survive app restarts and medicine edits.
Map<String, dynamic> _doses(AlarmSettings alarm) => alarm.payload == null
    ? {}
    : jsonDecode(alarm.payload!) as Map<String, dynamic>;

/// Reserve room in Android's per-app alarm queue for ordinary reminders.
/// Refill the next slots on startup, on schedule changes, and as alarms ring.
const _slotLimit = 128;

Map<int, AlarmSettings> planMedicineAlarms(
  List<Medicine> medicines,
  DateTime now, {
  Iterable<AlarmSettings> existing = const [],
  AlarmSettings? snooze,
}) {
  final slots = <int, Map<String, Set<int>>>{};
  final times = <int, DateTime>{};
  final enabled = {
    for (final med in medicines)
      if (med.alarmEnabled) med.id: med,
  };

  void add(String id, int original, DateTime when) {
    final minute = alarmMinute(when);
    ((slots[minute] ??= {})[id] ??= {}).add(original);
    if (times[minute] == null || when.isBefore(times[minute]!))
      times[minute] = when;
  }

  for (final med in enabled.values) {
    for (final clock in med.reminderTimes.toSet()) {
      final parts = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(clock);
      if (parts == null) continue;
      final hour = int.parse(parts[1]!);
      final minute = int.parse(parts[2]!);
      if (hour > 23 || minute > 59) continue;
      final start = med.startDate;
      final first = start.isAfter(now) ? start : now;
      var time = DateTime(first.year, first.month, first.day, hour, minute);
      for (var i = 0; i <= _slotLimit && _withinCourse(med, time); i++) {
        if (time.isAfter(now)) add(med.id, alarmMinute(time), time);
        time = DateTime(time.year, time.month, time.day + 1, hour, minute);
      }
    }
  }

  void restoreDoses(AlarmSettings alarm, DateTime when, {required bool all}) {
    for (final entry in _doses(alarm).entries) {
      final med = enabled[entry.key];
      if (med == null) continue;
      for (final origin in (entry.value as List).cast<int>()) {
        final date = _date(origin);
        if ((all || origin != alarm.id) &&
            _withinCourse(med, date) &&
            med.reminderTimes.any((t) => t.padLeft(5, '0') == _clock(date))) {
          add(med.id, origin, when);
        }
      }
    }
  }

  for (final alarm in existing) {
    if (alarm.dateTime.isAfter(now))
      restoreDoses(alarm, alarm.dateTime, all: false);
  }
  if (snooze != null) {
    restoreDoses(snooze, now.add(const Duration(minutes: 5)), all: true);
  }

  final sorted = slots.keys.toList()..sort();
  final result = <int, AlarmSettings>{};
  for (final id in sorted.take(_slotLimit)) {
    final doses = slots[id]!;
    final members = doses.keys.map((key) => enabled[key]!).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final names = members.map((med) => '${med.name} ${med.strength}'.trim());
    result[id] = AlarmSettings(
      id: id,
      dateTime: times[id]!,
      assetAudioPath: 'assets/audio/alarm.mp3',
      volumeSettings: const VolumeSettings.fixed(volume: 0.8),
      notificationSettings: NotificationSettings(
        title: 'Medicine alarm',
        body: names.join(', '),
        stopButton: 'Stop',
      ),
      androidStopAlarmOnTermination: false,
      warningNotificationOnKill: false,
      payload: jsonEncode({
        for (final med in members) med.id: doses[med.id]!.toList()..sort(),
      }),
    );
  }
  return result;
}
