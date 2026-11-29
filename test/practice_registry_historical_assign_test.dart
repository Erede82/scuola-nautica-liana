import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';

PracticeLicenseDossier _dossier(BackofficeDemoStore store, StudentId id) {
  final d = store.aggregateFor(id)?.practiceDossier;
  expect(d, isNotNull);
  return d!;
}

void main() {
  group('registry historical / year / manual', () {
    test('SQL draft additivo contiene assign con anno e manuale', () {
      final sql = File(
        'supabase/migrations_draft/20261126b_practice_registry_historical_year_manual.sql',
      ).readAsStringSync();
      expect(sql, contains('p_registry_year'));
      expect(sql, contains('assign_practice_registry_number_manual'));
      expect(sql, contains('not_authorized_admin_only'));
      expect(sql, contains("'historical'"));
      expect(sql, contains('assegnazione_'));
      expect(sql, contains('registry_number_blocked_by_ledger'));
    });

    test('1-2. storico 2025/00001 e 2025/00037', () {
      final store = BackofficeDemoStore.initial();
      final a = store.createBackofficeStudent(
        firstName: 'Storico',
        lastName: 'Uno',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 3, 10),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 1,
        registryAssignReason: 'Import registro cartaceo 2025/00001',
        isHistoricalImport: true,
        registryConfirmationStatus:
            PracticeRegistryConfirmationStatus.confermatoUfficiale,
      );
      expect(a.assignedRegistryCode, '2025/00001');
      expect(_dossier(store, a.profile.id).registryYear, 2025);
      expect(
        _dossier(store, a.profile.id).registryConfirmationStatus,
        PracticeRegistryConfirmationStatus.confermatoUfficiale,
      );

      final b = store.createBackofficeStudent(
        firstName: 'Storico',
        lastName: 'Trentasette',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 11, 2),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 37,
        registryAssignReason: 'Import registro cartaceo 2025/00037',
        isHistoricalImport: true,
      );
      expect(b.assignedRegistryCode, '2025/00037');
    });

    test('3. 2026 progressivo indipendente dal 2025', () {
      final store = BackofficeDemoStore.initial();
      store.createBackofficeStudent(
        firstName: 'Y25',
        lastName: 'Man',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 1, 1),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 37,
        registryAssignReason: 'Storico 2025',
        isHistoricalImport: true,
      );
      final y26 = store.createBackofficeStudent(
        firstName: 'Y26',
        lastName: 'Auto',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 6, 1),
        registryAssignMode: PracticeRegistryAssignMode.automatic,
        registryYear: 2026,
      );
      expect(_dossier(store, y26.profile.id).registryYear, 2026);
      // Indipendente: non parte da 38.
      expect(_dossier(store, y26.profile.id).registryNumber, isNot(38));
    });

    test('4. manuale su numero occupato → DENY', () {
      final store = BackofficeDemoStore.initial();
      store.createBackofficeStudent(
        firstName: 'Occ',
        lastName: 'A',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 2, 1),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 10,
        registryAssignReason: 'Primo occupante',
        isHistoricalImport: true,
      );
      expect(
        () => store.createBackofficeStudent(
          firstName: 'Occ',
          lastName: 'B',
          enrolledCoursePath: 'entro_12_miglia_motore',
          practiceType: 'new_license',
          registrationDate: DateTime(2025, 2, 2),
          registryAssignMode: PracticeRegistryAssignMode.manual,
          registryYear: 2025,
          manualRegistryNumber: 10,
          registryAssignReason: 'Duplicato',
          isHistoricalImport: true,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('5. numero voided/ledger → DENY', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Void',
        lastName: 'Src',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 4, 1),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 20,
        registryAssignReason: 'Da rettificare',
        isHistoricalImport: true,
      );
      final d = _dossier(store, created.profile.id);
      store.rectifyPracticeRegistryNumber(
        practiceDossierId: d.id,
        newRegistryNumber: 21,
        reason: 'Sposta e void 20',
        registryYear: 2025,
      );
      final other = store.createBackofficeStudent(
        firstName: 'Void',
        lastName: 'Try',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 4, 2),
        registryAssignMode: PracticeRegistryAssignMode.none,
        registryYear: 2025,
      );
      final otherDossier = _dossier(store, other.profile.id);
      expect(
        () => store.assignPracticeRegistryNumberManual(
          practiceDossierId: otherDossier.id,
          registryYear: 2025,
          registryNumber: 20,
          reason: 'Riuso vietato',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('blocked_by_ledger'),
          ),
        ),
      );
    });

    test('6-7. senza numero poi assegnazione successiva', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Prov',
        lastName: 'Senza',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 7, 1),
        registryAssignMode: PracticeRegistryAssignMode.none,
        registryYear: 2026,
      );
      final d0 = _dossier(store, created.profile.id);
      expect(d0.registryNumber, isNull);
      final assign = store.assignPracticeRegistryNumber(
        practiceDossierId: d0.id,
        registrationDate: DateTime(2026, 7, 1),
        registryYear: 2026,
      );
      expect(assign.registryYear, 2026);
      expect(assign.registryNumber, isNotNull);
    });

    test('8-9. rettifica stesso anno e cambio anno con audit', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Rett',
        lastName: 'Anno',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 5, 1),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 5,
        registryAssignReason: 'Base rettifica',
        isHistoricalImport: true,
      );
      final d = _dossier(store, created.profile.id);
      final sameYear = store.rectifyPracticeRegistryNumber(
        practiceDossierId: d.id,
        newRegistryNumber: 6,
        reason: 'Rettifica stesso anno',
        registryYear: 2025,
      );
      expect(sameYear.registryYear, 2025);
      expect(sameYear.registryNumber, 6);

      final crossYear = store.rectifyPracticeRegistryNumber(
        practiceDossierId: d.id,
        newRegistryNumber: 1,
        reason: 'Rettifica cambio anno tracciata',
        registryYear: 2026,
      );
      expect(crossYear.registryYear, 2026);
      expect(store.mockRectificationAudit.length, greaterThanOrEqualTo(3));
    });

    test('10. auto dopo manuale usa max ledger', () {
      final store = BackofficeDemoStore.initial();
      store.createBackofficeStudent(
        firstName: 'Man',
        lastName: 'High',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 8, 1),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 40,
        registryAssignReason: 'Alto progressivo',
        isHistoricalImport: true,
      );
      final next = store.createBackofficeStudent(
        firstName: 'Auto',
        lastName: 'After',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 8, 2),
        registryAssignMode: PracticeRegistryAssignMode.automatic,
        registryYear: 2025,
      );
      expect(_dossier(store, next.profile.id).registryNumber, greaterThan(40));
    });

    test('12. createdAt non alterato da registrationDate storica', () {
      final store = BackofficeDemoStore.initial();
      final before = DateTime.now();
      final created = store.createBackofficeStudent(
        firstName: 'Date',
        lastName: 'Check',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2025, 1, 15),
        registryAssignMode: PracticeRegistryAssignMode.manual,
        registryYear: 2025,
        manualRegistryNumber: 3,
        registryAssignReason: 'Check created_at',
        isHistoricalImport: true,
      );
      expect(created.profile.createdAt, isNotNull);
      expect(
        created.profile.createdAt!.isBefore(before.subtract(const Duration(days: 1))),
        isFalse,
      );
      expect(_dossier(store, created.profile.id).registrationDate,
          DateTime(2025, 1, 15));
    });

    test('13. rinnovo senza numero', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Rinn',
        lastName: 'No',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'renewal',
        registrationDate: DateTime(2025, 9, 1),
        assignRegistryNumber: false,
        registryAssignMode: PracticeRegistryAssignMode.none,
      );
      expect(_dossier(store, created.profile.id).registryNumber, isNull);
    });
  });
}
