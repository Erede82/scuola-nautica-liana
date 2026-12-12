import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/domain/backoffice/student_app_access_email_precheck.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/backoffice_repository_mock.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/backoffice_new_practice_dialog.dart';

void main() {
  setUp(() {
    backofficeDemoStore.clearStudentAppAccessLink('stu-demo-lucia-001');
    backofficeDemoStore.clearStudentAppAccessLink('stu-demo-marco-002');
  });

  tearDown(() {
    backofficeDemoStore.clearStudentAppAccessLink('stu-demo-lucia-001');
    backofficeDemoStore.clearStudentAppAccessLink('stu-demo-marco-002');
  });

  test('precheck email nuova → available', () async {
    final repo = BackofficeRepositoryMock();
    final pre = await repo.precheckStudentAppAccessEmail(
      email: 'nuova.k12b12@example.test',
    );
    expect(pre.available, isTrue);
    expect(pre.code, isNull);
  });

  test('precheck email già collegata → conflitto tipizzato, emailSent false', () async {
    final repo = BackofficeRepositoryMock();
    await repo.createStudentAppAccess(
      studentId: 'stu-demo-lucia-001',
      email: 'lucia.k12b12@example.test',
    );
    final pre = await repo.precheckStudentAppAccessEmail(
      email: 'lucia.k12b12@example.test',
      studentId: 'stu-demo-marco-002',
    );
    expect(pre.available, isFalse);
    expect(pre.code, StudentAppAccessConflictCode.emailLinkedStudent);
    expect(pre.openableStudentId, 'stu-demo-lucia-001');
    expect(pre.message, isNotNull);
    expect(pre.message!.toLowerCase(), isNot(contains('inviata con successo')));

    expect(
      () => repo.createStudentAppAccess(
        studentId: 'stu-demo-marco-002',
        email: 'lucia.k12b12@example.test',
      ),
      throwsA(
        isA<StudentAppAccessConflictException>().having(
          (e) => e.emailSent,
          'emailSent',
          isFalse,
        ),
      ),
    );
  });

  test('fromEdgeJson non marca available su 409', () {
    final pre = StudentAppAccessEmailPrecheck.fromEdgeJson(
      {
        'success': false,
        'available': false,
        'code': 'EMAIL_SELF_REGISTERED',
        'error': 'Privatista già registrato.',
        'emailSent': false,
        'linkedStudentId': 'abc',
        'email': 'x@y.z',
      },
      fallbackEmail: 'fallback@y.z',
    );
    expect(pre.available, isFalse);
    expect(pre.code, StudentAppAccessConflictCode.emailSelfRegistered);
    expect(pre.linkedStudentId, 'abc');
  });

  testWidgets('dialog conflitto: Apri anagrafica solo se openable', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                opened = await showStudentAppAccessConflictDialog(
                  context,
                  message: 'Email già collegata.',
                  openableStudentId: 'stu-1',
                  linkedStudentName: 'Mario Rossi',
                );
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nessuna email di attivazione'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-access-conflict-open-existing')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('app-access-conflict-open-existing')));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });
}
