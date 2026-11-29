import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';

void main() {
  group('enrollment date alignment', () {
    test('storico 2025: enrollmentDate e pratica allineate; createdAt tecnico 2026',
        () {
      final store = BackofficeDemoStore.initial();
      final before = DateTime.now();
      final outcome = store.createBackofficeStudent(
        firstName: 'Storico',
        lastName: 'Data',
        enrolledCoursePath: 'entro_12_miglia',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 11, 26),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 250,
        registryAssignReason: 'test storico date',
        isHistoricalImport: true,
      );
      final view = store.aggregateFor(outcome.profile.id)!;
      final p = view.profile;
      final d = view.practiceDossier!;

      expect(d.registrationDate, DateTime(2025, 11, 26));
      expect(p.enrollmentDate, DateTime(2025, 11, 26));
      expect(
        p.effectiveEnrollmentDate(
          practiceRegistrationDate: d.registrationDate,
        ),
        DateTime(2025, 11, 26),
      );
      expect(p.createdAt, isNotNull);
      expect(p.createdAt!.year, greaterThanOrEqualTo(before.year));
      expect(p.createdAt!.isAfter(DateTime(2025, 12, 31)), isTrue);
      expect(outcome.assignedRegistryCode, '2025/00250');
    });

    test('senza enrollmentDate usa data pratica; mai createdAt', () {
      final p = StudentProfile(
        id: 'x',
        firstName: 'A',
        lastName: 'A',
        enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
        registrationStatus: StudentRegistrationStatus.pending,
        createdAt: DateTime(2026, 11, 26),
      );
      expect(
        p.effectiveEnrollmentDate(
          practiceRegistrationDate: DateTime(2025, 11, 26),
        ),
        DateTime(2025, 11, 26),
      );
      expect(p.effectiveEnrollmentDate(), isNull);
    });

    test('ordinaria 2026: enrollment e pratica 2026', () {
      final store = BackofficeDemoStore.initial();
      final outcome = store.createBackofficeStudent(
        firstName: 'Ord',
        lastName: '2026',
        enrolledCoursePath: 'entro_12_miglia',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 3, 1),
        registryAssignMode: PracticeRegistryAssignMode.automatic,
        registryYear: 2026,
      );
      final view = store.aggregateFor(outcome.profile.id)!;
      expect(view.profile.enrollmentDate, DateTime(2026, 3, 1));
      expect(view.practiceDossier!.registrationDate, DateTime(2026, 3, 1));
    });
  });
}
