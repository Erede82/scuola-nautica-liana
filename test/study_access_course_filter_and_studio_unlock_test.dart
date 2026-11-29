import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/school_backoffice_demo_data.dart';
import 'package:scuola_nautica_liana/data/license_catalog.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/models/license_models.dart';
import 'package:scuola_nautica_liana/pages/lesson_list_page.dart';
import 'package:scuola_nautica_liana/pages/quiz_dashboard_page.dart';
import 'package:scuola_nautica_liana/pages/study_access_admin_page.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/backoffice_repository_mock.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/lesson_study_access_ui.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/student_360_detail_view.dart';

void _staffAdmin() {
  staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
    isLoading: false,
    hasAuthSession: true,
    staffRole: StaffSchoolRole.schoolAdmin,
    clearError: true,
  );
}

void _clearStaff() {
  staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
    isLoading: false,
    hasAuthSession: false,
    clearError: true,
  );
}

Widget _wrap(Widget child, {Size size = const Size(1366, 768)}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(width: size.width, height: size.height, child: child),
      ),
    ),
  );
}

class _UnlockCountingRepo extends BackofficeRepositoryMock {
  int lessonMutations = 0;
  LicenseCategoryId? lastCategory;
  int? lastLesson;

  @override
  Future<void> setLessonSheetsUnlockedForLesson({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetCount,
    required bool unlocked,
  }) async {
    lessonMutations++;
    lastCategory = categoryId;
    lastLesson = lessonNumber;
    return super.setLessonSheetsUnlockedForLesson(
      studentId: studentId,
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      sheetCount: sheetCount,
      unlocked: unlocked,
    );
  }
}

void main() {
  setUp(_staffAdmin);
  tearDown(_clearStaff);

  group('course filter mapping (DB CHECK paths only)', () {
    test('domain: tre soli percorsi, nessun oltre_12 separato', () {
      expect(EnrollmentCoursePath.values, hasLength(3));
      expect(
        EnrollmentCoursePathStorage.toStorage(
          EnrollmentCoursePath.entro12Miglia,
        ),
        'entro_12_miglia',
      );
      expect(
        EnrollmentCoursePathStorage.toStorage(EnrollmentCoursePath.d1),
        'd1',
      );
      expect(
        EnrollmentCoursePathStorage.toStorage(
          EnrollmentCoursePath.entro12MigliaVela,
        ),
        'entro_12_miglia_vela',
      );
      expect(EnrollmentCoursePathStorage.tryParse('oltre_12'), isNull);
      expect(
        EnrollmentCoursePathStorage.tryParse('oltre_12_miglia_vela_motore'),
        isNull,
      );
    });

    testWidgets('chip Entro 12 + Vela filtra solo enrolledCoursePath misto', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1366, 768));
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(
        _wrap(StudyAccessAdminPage(embedded: true, repository: _UnlockCountingRepo())),
      );
      await tester.pumpAndSettle();

      final list = find.byKey(const Key('study_access_student_list'));
      expect(
        find.descendant(of: list, matching: find.text('Lucia Bianchi')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: list, matching: find.text('Marco Verdi')),
        findsOneWidget,
      );

      Future<void> tapFilter(Key key) async {
        final chip = find.byKey(key);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }

      await tapFilter(const Key('study_access_course_filter_d1'));
      expect(
        find.descendant(of: list, matching: find.text('Marco Verdi')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: list, matching: find.text('Lucia Bianchi')),
        findsNothing,
      );

      await tapFilter(const Key('study_access_course_filter_entro12'));
      // Demo: nessuno iscritto solo a entro_12_miglia.
      expect(
        find.descendant(of: list, matching: find.text('Marco Verdi')),
        findsNothing,
      );
      expect(
        find.descendant(of: list, matching: find.text('Lucia Bianchi')),
        findsNothing,
      );

      await tapFilter(const Key('study_access_course_filter_entro12Vela'));
      expect(
        find.descendant(of: list, matching: find.text('Lucia Bianchi')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: list, matching: find.text('Marco Verdi')),
        findsNothing,
      );
      expect(find.text('Oltre le 12'), findsNothing);
      expect(find.text('Entro 12 + Vela'), findsOneWidget);
    });
  });

  group('LessonStudyAccessLessonGrid 7+7', () {
    testWidgets('14 lezioni → 7 sinistra + 7 destra da 720px', (tester) async {
      final lessons = LicenseCatalog.patenteMotore.lessons
          .where((l) => l.quizSheets > 0)
          .toList(growable: false);
      expect(lessons, hasLength(14));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 1200,
              child: SingleChildScrollView(
                child: LessonStudyAccessLessonGrid(
                  children: [
                    for (final l in lessons)
                      SizedBox(
                        key: Key('lesson_cell_${l.number}'),
                        height: 40,
                        child: Text('L${l.number}'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final leftX = tester.getTopLeft(find.byKey(const Key('lesson_cell_1'))).dx;
      final rightX = tester
          .getTopLeft(find.byKey(const Key('lesson_cell_8')))
          .dx;
      expect(rightX, greaterThan(leftX + 100));
      expect(
        tester.getTopLeft(find.byKey(const Key('lesson_cell_7'))).dx,
        leftX,
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('lesson_cell_14'))).dx,
        rightX,
      );
    });

    test('vela: catalogo senza lezioni quiz (niente griglia inventata)', () {
      final vela = LicenseCatalog.byId(LicenseCategoryId.vela);
      expect(vela.lessons.where((l) => l.quizSheets > 0), isEmpty);
    });
  });

  group('Student360 Studio unlock (mock, no prod)', () {
    testWidgets('Sblocca chiama setLessonSheetsUnlockedForLesson', (
      tester,
    ) async {
      final repo = _UnlockCountingRepo();
      final view = await repo.getStudentAdmin360(
        SchoolBackofficeDemoData.demoStudentMarco,
      );
      expect(view, isNotNull);

      var refreshed = 0;
      await tester.binding.setSurfaceSize(const Size(1366, 768));
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(
        _wrap(
          Student360DetailView(
            view: view!,
            repository: repo,
            onRefreshDetail: ([updated]) async {
              refreshed++;
            },
            isStaffPreview: true,
            initialTabIndex: Student360DetailView.tabIndexStudio,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sblocca = find.widgetWithText(FilledButton, 'Sblocca');
      expect(sblocca, findsWidgets);
      await tester.ensureVisible(sblocca.first);
      await tester.pumpAndSettle();
      await tester.tap(sblocca.first);
      await tester.pumpAndSettle();

      expect(repo.lessonMutations, 1);
      expect(repo.lastCategory, LicenseCategoryId.d1);
      expect(repo.lastLesson, isNotNull);
      expect(refreshed, greaterThanOrEqualTo(1));
    });
  });

  group('responsive smoke (no overflow)', () {
    for (final size in const [
      Size(1920, 1080),
      Size(1366, 768),
      Size(768, 1024),
      Size(390, 844),
    ]) {
      testWidgets('QuizDashboard $size', (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
        });
        await tester.pumpWidget(_wrap(const QuizDashboardPage(), size: size));
        await tester.pumpAndSettle();
        expect(find.text('Lezioni e schede'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('LessonListPage motore $size', (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
        });
        await tester.pumpWidget(
          _wrap(const LessonListPage(categoryId: LicenseCategoryId.motore), size: size),
        );
        await tester.pumpAndSettle();
        expect(find.text('Lezioni e schede'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('StudyAccessAdmin $size', (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
        });
        await tester.pumpWidget(
          _wrap(
            StudyAccessAdminPage(
              embedded: true,
              repository: _UnlockCountingRepo(),
            ),
            size: size,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('study_access_course_filter_entro12Vela')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
