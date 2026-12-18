import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_reminder/core/shared/models.dart';

DoctorPrescription _with(String doctor) => DoctorPrescription(
      id: 'p',
      title: 't',
      doctorName: doctor,
      visitDate: DateTime(2026, 1, 1),
      visitNumber: '1',
      notes: '',
      advice: '',
    );

void main() {
  test('adds a single Dr. title', () {
    expect(_with('Sample Doe').doctorDisplayName, 'Dr. Sample Doe');
    expect(_with('Dr. Sample Doe').doctorDisplayName, 'Dr. Sample Doe');
    expect(_with('dr sample doe').doctorDisplayName, 'dr sample doe');
    expect(_with('Dr.Sample Doe').doctorDisplayName, 'Dr.Sample Doe');
    expect(_with('Doctor Sample Doe').doctorDisplayName, 'Doctor Sample Doe');
  });

  test('does not mistake names that merely start with Dr', () {
    expect(_with('Drew Sample').doctorDisplayName, 'Dr. Drew Sample');
    expect(_with('  Sample Doe ').doctorDisplayName, 'Dr. Sample Doe');
    expect(_with('').doctorDisplayName, '');
  });
}
