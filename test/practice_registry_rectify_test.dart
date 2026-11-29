import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/backoffice_repository_mock.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/rectify_practice_registry_dialog.dart';

PracticeLicenseDossier _dossierOf(BackofficeDemoStore store, StudentId id) {
  final view = store.aggregateFor(id);
  final d = view?.practiceDossier;
  expect(d, isNotNull);
  return d!;
}

void main() {
  group('practice registry rectify', () {
    test('SQL draft contiene RPC admin, ledger, audit e helper next', () {
      final sql = File(
        'supabase/migrations_draft/20261126_practice_registry_rectify_ledger_classification.sql',
      ).readAsStringSync();
      expect(sql, contains('rectify_practice_registry_number'));
      expect(sql, contains('practice_registry_number_ledger'));
      expect(sql, contains('practice_registry_rectification_audit'));
      expect(sql, contains('practice_registry_next_number'));
      expect(sql, contains('is_school_admin'));
      expect(sql, contains('set_practice_registry_confirmation_status'));
      expect(sql, contains('set_student_test_account_flag'));
      expect(sql, contains('void_practice_registry_number'));
      expect(sql, contains('not_authorized_admin_only'));
      expect(sql, isNot(contains('CASCADE indiscriminat')));
    });

    test('1. rettifica verso numero libero', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Rettifica',
        lastName: 'Libero',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 1, 10),
        assignRegistryNumber: true,
      );
      final dossier = _dossierOf(store, created.profile.id);
      final old = dossier.registryNumber!;

      final result = store.rectifyPracticeRegistryNumber(
        practiceDossierId: dossier.id,
        newRegistryNumber: old + 50,
        reason: 'Allineamento registro cartaceo prova',
      );

      expect(result.registryNumber, old + 50);
      expect(
        result.registryCode,
        '2026/${(old + 50).toString().padLeft(5, '0')}',
      );
      expect(store.mockRectificationAudit, isNotEmpty);
      expect(
        _dossierOf(store, created.profile.id).registryNumber,
        old + 50,
      );
    });

    test('2. rettifica verso numero occupato → rifiuto', () {
      final store = BackofficeDemoStore.initial();
      final a = store.createBackofficeStudent(
        firstName: 'A',
        lastName: 'Uno',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 2, 1),
        assignRegistryNumber: true,
      );
      final b = store.createBackofficeStudent(
        firstName: 'B',
        lastName: 'Due',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 2, 2),
        assignRegistryNumber: true,
      );
      final da = _dossierOf(store, a.profile.id);
      final db = _dossierOf(store, b.profile.id);

      expect(
        () => store.rectifyPracticeRegistryNumber(
          practiceDossierId: db.id,
          newRegistryNumber: da.registryNumber!,
          reason: 'Tentativo conflitto',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('registry_number_already_assigned'),
          ),
        ),
      );
    });

    test('3-4. rettifica massimo + assign successivo non riusa voided', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Max',
        lastName: 'Num',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 3, 1),
        assignRegistryNumber: true,
      );
      final d = _dossierOf(store, created.profile.id);
      final oldMax = d.registryNumber!;

      store.rectifyPracticeRegistryNumber(
        practiceDossierId: d.id,
        newRegistryNumber: oldMax + 10,
        reason: 'Sposta massimo verso avanti',
      );

      final other = store.createBackofficeStudent(
        firstName: 'Next',
        lastName: 'Auto',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 3, 2),
        assignRegistryNumber: true,
      );
      final next = _dossierOf(store, other.profile.id);
      expect(next.registryNumber, greaterThan(oldMax + 10));
      expect(next.registryNumber, isNot(equals(oldMax)));
    });

    test('8. classificazione e TEST non cambiano registration_status', () {
      final store = BackofficeDemoStore.initial();
      final created = store.createBackofficeStudent(
        firstName: 'Flag',
        lastName: 'Test',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'new_license',
        registrationDate: DateTime(2026, 4, 1),
        assignRegistryNumber: true,
      );
      final before = created.profile.registrationStatus;
      final dossier = _dossierOf(store, created.profile.id);

      store.setPracticeRegistryConfirmationStatus(
        practiceDossierId: dossier.id,
        status: PracticeRegistryConfirmationStatus.collaudo,
      );
      store.setStudentTestAccountFlag(
        studentId: created.profile.id,
        isTestAccount: true,
      );

      final after =
          store.profiles.firstWhere((p) => p.id == created.profile.id);
      expect(after.registrationStatus, before);
      expect(after.isTestAccount, isTrue);
      expect(
        _dossierOf(store, created.profile.id).registryConfirmationStatus,
        PracticeRegistryConfirmationStatus.collaudo,
      );
    });

    test('10. rinnovo/duplicato non rettificabili; D1 senza dossier', () {
      final store = BackofficeDemoStore.initial();
      final renewal = store.createBackofficeStudent(
        firstName: 'Rinnovo',
        lastName: 'NoReg',
        enrolledCoursePath: 'entro_12_miglia_motore',
        practiceType: 'renewal',
        registrationDate: DateTime(2026, 5, 1),
        assignRegistryNumber: false,
      );
      final d = _dossierOf(store, renewal.profile.id);
      expect(d.registryNumber, isNull);
      expect(
        canRectifyPracticeRegistryNumber(
          practiceType: d.practiceType,
          hasRegistryNumberAssigned: false,
        ),
        isFalse,
      );
    });

    testWidgets('dialog: anteprima + motivazione obbligatorie', (tester) async {
      final repo = BackofficeRepositoryMock();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    showRectifyPracticeRegistryNumberDialog(
                      context: context,
                      repository: repo,
                      practiceDossierId: 'pd-x',
                      currentRegistryYear: 2026,
                      currentRegistryNumber: 8,
                      currentRegistryCode: '2026/00008',
                      studentFullName: 'Rossi Vin',
                    );
                  },
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Modifica numero registro'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('rectify-registry-year-field')),
        findsOneWidget,
      );
      expect(find.text('Anno del registro'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('rectify-registry-number-field')),
        '88',
      );
      await tester.pump();
      expect(find.textContaining('Anteprima:'), findsOneWidget);

      final confirm =
          find.byKey(const ValueKey('rectify-registry-confirm-button'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('rectify-registry-reason-field')),
        'Allineamento registro ufficiale',
      );
      await tester.tap(
        find.byKey(const ValueKey('rectify-registry-preview-confirm')),
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    });
  });
}
