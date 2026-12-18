// Run on a dedicated Android test emulator.
import 'package:alarm/alarm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:medicine_reminder/core/services/alarm_service.dart';
import 'package:medicine_reminder/core/services/database_service.dart';
import 'package:medicine_reminder/core/services/notification_service.dart';
import 'package:medicine_reminder/core/services/providers.dart';
import 'package:medicine_reminder/core/shared/models.dart';
import 'package:medicine_reminder/features/dashboard/alarm_ring_screen.dart';
import 'package:medicine_reminder/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'one Android alarm rings for both medicines and Stop leaves the next dose armed',
    (tester) async {
      final db = DatabaseService();
      await db.init();
      await NotificationService().init();
      await AlarmService().init();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(medicinesProvider.notifier);
      final now = DateTime.now();
      final due = DateTime(
        now.year,
        now.month,
        now.day,
        now.hour,
        now.minute + (now.second > 44 ? 2 : 1),
      );
      final time =
          '${due.hour.toString().padLeft(2, '0')}:${due.minute.toString().padLeft(2, '0')}';
      final first = Medicine(
        id: 'alarm-test-a',
        prescriptionId: 'alarm-test',
        medicineNumber: '1',
        name: 'Alarm Test A',
        strength: '',
        intakePerDay: 1,
        foodRelation: '',
        startDate: now,
        endDate: due.add(const Duration(days: 1)),
        durationDays: 2,
        notes: '',
        reminderTimes: [time],
        alarmEnabled: true,
      );
      final second = first.copyWith(id: 'alarm-test-b', name: 'Alarm Test B');
      addTearDown(() async {
        await notifier.deleteMedicine(first.id);
        await notifier.deleteMedicine(second.id);
      });
      Future<List<AlarmSettings>> pending() async => (await Alarm.getAlarms())
          .where((a) => a.notificationSettings.body.contains('Alarm Test'))
          .toList();

      await notifier.saveMedicine(first);
      await notifier.saveMedicine(second);
      await notifier.saveMedicine(second.copyWith(alarmEnabled: false));
      expect(
        (await pending()).every(
          (a) => a.notificationSettings.body == first.name,
        ),
        isTrue,
      );
      await notifier.saveMedicine(second);

      final alarms = await pending();
      expect(alarms.length, 2); // Today and tomorrow.
      expect(
        alarms.every(
          (a) => a.notificationSettings.body == 'Alarm Test A, Alarm Test B',
        ),
        isTrue,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MyApp(isFirebaseConfigured: false),
        ),
      );
      final deadline = due.add(const Duration(seconds: 18));
      while (find.byType(AlarmRingScreen).evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(AlarmRingScreen), findsOneWidget);
      expect(find.text('Alarm Test A, Alarm Test B'), findsOneWidget);
      expect(await Alarm.isRinging(), isTrue);
      await tester.tap(find.text('Stop alarm'));
      for (
        var i = 0;
        i < 20 && find.byType(AlarmRingScreen).evaluate().isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(AlarmRingScreen), findsNothing);
      expect(await Alarm.isRinging(), isFalse);
      final remaining = await pending();
      expect(remaining, hasLength(1));
      expect(
        remaining.single.dateTime.day,
        due.add(const Duration(days: 1)).day,
      );
      await notifier.deleteMedicine(first.id);
      expect((await pending()).single.notificationSettings.body, second.name);
      await notifier.deleteMedicine(second.id);
      expect(await pending(), isEmpty);
    },
  );
}
