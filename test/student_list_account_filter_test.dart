import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/school_backoffice_demo_data.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/backoffice_repository_mock.dart';

void main() {
  group('StudentListAccountFilter.matches', () {
    test('ordinary esclude TEST', () {
      expect(
        StudentListAccountFilter.ordinary.matches(isTestAccount: false),
        isTrue,
      );
      expect(
        StudentListAccountFilter.ordinary.matches(isTestAccount: true),
        isFalse,
      );
    });

    test('test include solo TEST', () {
      expect(
        StudentListAccountFilter.test.matches(isTestAccount: true),
        isTrue,
      );
      expect(
        StudentListAccountFilter.test.matches(isTestAccount: false),
        isFalse,
      );
    });

    test('all include entrambi', () {
      expect(
        StudentListAccountFilter.all.matches(isTestAccount: true),
        isTrue,
      );
      expect(
        StudentListAccountFilter.all.matches(isTestAccount: false),
        isTrue,
      );
    });
  });

  group('BackofficeRepositoryMock listStudentProfiles accountFilter', () {
    const lucia = SchoolBackofficeDemoData.demoStudentLucia;
    late BackofficeRepositoryMock repo;

    setUp(() async {
      repo = BackofficeRepositoryMock();
      await repo.setStudentTestAccountFlag(
        studentId: lucia,
        isTestAccount: true,
        reason: 'test filter Gate J.1',
      );
    });

    tearDown(() async {
      await repo.setStudentTestAccountFlag(
        studentId: lucia,
        isTestAccount: false,
        reason: 'restore after Gate J.1 test',
      );
    });

    test('ordinary: Rossi-like (Lucia TEST) assente; altri ordinari ok', () async {
      final list = await repo.listStudentProfiles(
        accountFilter: StudentListAccountFilter.ordinary,
      );
      expect(list.any((p) => p.id == lucia), isFalse);
      expect(list.every((p) => !p.isTestAccount), isTrue);
      expect(list, isNotEmpty);
    });

    test('test: Lucia/TEST visibile; ordinari assenti', () async {
      final list = await repo.listStudentProfiles(
        accountFilter: StudentListAccountFilter.test,
      );
      expect(list.any((p) => p.id == lucia && p.isTestAccount), isTrue);
      expect(list.every((p) => p.isTestAccount), isTrue);
    });

    test('all: TEST e ordinari insieme', () async {
      final list = await repo.listStudentProfiles(
        accountFilter: StudentListAccountFilter.all,
      );
      expect(list.any((p) => p.id == lucia && p.isTestAccount), isTrue);
      expect(list.any((p) => !p.isTestAccount), isTrue);
    });
  });
}
