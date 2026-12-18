import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';

import 'alarm_schedule.dart';
import 'database_service.dart';

class AlarmService {
  static final AlarmService _instance = AlarmService._internal();
  factory AlarmService() => _instance;
  AlarmService._internal();

  Future<void> _pending = Future.value();
  bool _initialized = false;

  Stream<AlarmSettings?> get ringing =>
      Alarm.ringing.map((set) => set.alarms.firstOrNull).distinct();

  Future<void> init() async {
    await Alarm.init();
    _initialized = true;
    await refresh();
    ringing.where((alarm) => alarm != null).listen((_) {
      unawaited(
        refresh().catchError(
          (Object e, StackTrace stack) => FlutterError.reportError(
            FlutterErrorDetails(exception: e, stack: stack),
          ),
        ),
      );
    });
  }

  Future<void> _serialize(Future<void> Function() action) {
    final next = _pending.then((_) => action());
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> refresh() => _serialize(() => _reconcile());

  Future<void> _reconcile({AlarmSettings? snooze}) async {
    if (!_initialized) return;
    final existing = await Alarm.getAlarms();
    final medicines = DatabaseService().getAllMedicines();
    // The Android plugin rounds trigger delays down to whole seconds.
    final now = DateTime.now().add(const Duration(seconds: 1));
    final wanted = planMedicineAlarms(
      medicines,
      now,
      existing: existing,
      snooze: snooze,
    );

    for (final alarm in existing) {
      if (Alarm.ringing.value.containsId(alarm.id)) {
        wanted.remove(alarm.id);
        continue;
      }
      final replacement = wanted[alarm.id];
      if (replacement == alarm) {
        wanted.remove(alarm.id);
      } else if (replacement == null) {
        // A native alarm may be firing while its platform callback is in flight.
        if (alarm.payload != null &&
            now.difference(alarm.dateTime).inMilliseconds.abs() < 1500)
          continue;
        await Alarm.stop(alarm.id);
      }
    }

    for (final alarm in wanted.values) {
      if (!await Alarm.set(alarmSettings: alarm)) {
        throw StateError(
          'Could not schedule medicine alarm at ${alarm.dateTime}',
        );
      }
    }
  }

  Future<void> stopAlarm(int id) => _serialize(() async {
    if (Alarm.ringing.value.containsId(id)) await Alarm.stop(id);
  });

  Future<void> snoozeAlarm(AlarmSettings alarm) => _serialize(() async {
    if (!Alarm.ringing.value.containsId(alarm.id)) return;
    await _reconcile(snooze: alarm);
    await Alarm.stop(alarm.id);
  });
}
