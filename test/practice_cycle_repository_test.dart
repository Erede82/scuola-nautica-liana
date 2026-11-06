import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/practice_cycle.dart';
import 'package:scuola_nautica_liana/models/license_models.dart';
import 'package:scuola_nautica_liana/models/quiz_question.dart';
import 'package:scuola_nautica_liana/pages/practice_cycle_requests_admin_page.dart';
import 'package:scuola_nautica_liana/pages/practice_review_player_page.dart';
import 'package:scuola_nautica_liana/repositories/practice_cycle_repository.dart';

PracticeRecordedAnswer _answer(String id, String? selected) {
  return PracticeRecordedAnswer(
    questionId: id,
    topic: 2,
    selectedOption: selected,
  );
}

PracticeCycleRepositoryMemory _student(
  PracticeCycleMemoryStore store, {
  String studentId = 'ada',
  bool staff = false,
  Set<String> bank = const {'q1', 'q2'},
  Set<String> completed = const {},
  List<VerifiablePracticeAnswer> lessons = const [],
}) {
  return PracticeCycleRepositoryMemory(
    store: store,
    studentId: studentId,
    callerIsStaff: staff,
    bankQuestionIds: bank,
    correctOptionByQuestionId: const {'q1': 'A', 'q2': 'A', 'q3': 'B'},
    lessonAnswers: lessons,
    alreadyCompletedQuestionIds: completed,
  );
}

void main() {
  test(
    'il progresso resta nel archivio condiviso dopo una nuova istanza',
    () async {
      final store = PracticeCycleMemoryStore();
      final first = _student(store, bank: const {'q1'});
      await first.recordSheet(
        category: LicenseCategoryId.motore,
        submissionId: 'sub-1',
        answers: [_answer('q1', 'B')],
      );
      final second = PracticeCycleRepositoryMemory(
        store: store,
        studentId: 'ada',
        bankQuestionIds: const {'q1'},
        correctOptionByQuestionId: const {'q1': 'A'},
      );
      final loaded = await second.load(category: LicenseCategoryId.motore);
      expect(loaded.completedQuestionIds, {'q1'});
      expect(loaded.activeReviewCount, 1);
    },
  );

  test('due allievi e due categorie restano isolati', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store);
    final leo = _student(store, studentId: 'leo', bank: const {'q3'});
    await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'sub-a',
      answers: [_answer('q1', 'B')],
    );
    await leo.recordSheet(
      category: LicenseCategoryId.d1,
      submissionId: 'sub-l',
      answers: [
        const PracticeRecordedAnswer(
          questionId: 'q3',
          topic: 4,
          selectedOption: 'A',
        ),
      ],
    );
    final adaD1 = await ada.load(category: LicenseCategoryId.d1);
    final leoA12 = await leo.load(category: LicenseCategoryId.motore);
    expect(adaD1.completedQuestionIds, isEmpty);
    expect(leoA12.completedQuestionIds, isEmpty);
    expect(
      (await ada.load(category: LicenseCategoryId.motore)).completedQuestionIds,
      {'q1'},
    );
    expect(
      (await leo.load(category: LicenseCategoryId.d1)).activeReviewCount,
      1,
    );
  });

  test('una risposta solo visualizzata non completa la domanda', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, bank: const {'q1'});
    final state = await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'sub-view',
      answers: [_answer('q1', null)],
    );
    expect(state.completedQuestionIds, isEmpty);
    expect(state.activeReviewCount, 0);
  });

  test('il ripasso corregge, e un nuovo errore resta in coda', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, bank: const {'q1'});
    await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'sub-wrong',
      answers: [_answer('q1', 'B')],
    );
    final sheet = buildReviewSheet(
      pool: [
        QuizQuestion(
          id: 'q1',
          prompt: 'q',
          optionA: 'A',
          optionB: 'B',
          optionC: 'C',
          correctOption: QuizAnswerOption.a,
          lessonNumber: 2,
          licenseCategory: 'A12',
        ),
        QuizQuestion(
          id: 'q1',
          prompt: 'dup',
          optionA: 'A',
          optionB: 'B',
          optionC: 'C',
          correctOption: QuizAnswerOption.a,
          lessonNumber: 2,
          licenseCategory: 'A12',
        ),
      ],
      activeItems: (await ada.load(
        category: LicenseCategoryId.motore,
      )).reviewItems,
      questionsPerSheet: 20,
    );
    expect(sheet.map((question) => question.id).toList(), ['q1']);

    final recovered = await ada.recordReview(
      category: LicenseCategoryId.motore,
      submissionId: 'rev-1',
      answers: [_answer('q1', 'A')],
    );
    expect(recovered.activeReviewCount, 0);
    expect(recovered.reviewItems.single.status, PracticeReviewStatus.recovered);

    final again = await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'sub-again',
      answers: [_answer('q1', 'C')],
    );
    expect(again.activeReviewCount, 1);
    expect(again.reviewItems.single.wrongCount, 2);
  });

  test('lo stesso invio non duplica il progresso', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, bank: const {'q1'});
    await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'same',
      answers: [_answer('q1', 'B')],
    );
    final second = await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'same',
      answers: [_answer('q1', 'B')],
    );
    expect(second.reviewItems.single.wrongCount, 1);
  });

  test('la richiesta pendente è persistente e non si duplica', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, completed: const {'q1', 'q2'});
    final first = await ada.requestNewCycle(category: LicenseCategoryId.motore);
    final second = await ada.requestNewCycle(
      category: LicenseCategoryId.motore,
    );
    expect(first.created, isTrue);
    expect(second.created, isFalse);
    expect(second.pending, isTrue);
    final reopened = PracticeCycleRepositoryMemory(
      store: store,
      studentId: 'ada',
      bankQuestionIds: const {'q1', 'q2'},
      correctOptionByQuestionId: const {'q1': 'A', 'q2': 'A'},
    );
    expect(
      (await reopened.load(category: LicenseCategoryId.motore)).requestStatus,
      'pending',
    );
    final incomplete = await _student(
      store,
      studentId: 'leo',
    ).requestNewCycle(category: LicenseCategoryId.motore);
    expect(incomplete.ok, isFalse);
  });

  test('solo lo staff attiva il ciclo e lo storico resta', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, completed: const {'q1', 'q2'});
    await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'err',
      answers: [_answer('q1', 'B')],
    );
    await ada.requestNewCycle(category: LicenseCategoryId.motore);
    await expectLater(
      ada.approve(studentId: 'ada', licenseCategory: 'A12'),
      throwsA(
        isA<PracticeCycleException>().having((e) => e.denied, 'denied', true),
      ),
    );
    final staff = _student(store, studentId: 'segreteria', staff: true);
    final oldId = (await ada.load(category: LicenseCategoryId.motore)).cycleId;
    final nextId = await staff.approve(
      studentId: 'ada',
      licenseCategory: 'A12',
    );
    final again = await staff.approve(studentId: 'ada', licenseCategory: 'A12');
    expect(again, nextId);
    expect(nextId, isNot(oldId));
    expect(store.closed[oldId]!.completedQuestionIds, contains('q1'));
    expect(store.closed[oldId]!.reviewItems, isNotEmpty);
    final fresh = await ada.load(category: LicenseCategoryId.motore);
    expect(fresh.cycleId, nextId);
    expect(fresh.completedQuestionIds, isEmpty);
    expect(fresh.reviewItems, isNotEmpty);
    final rows = await staff.listRequests();
    expect(rows.single.status, 'approved');
    expect(rows.single.licenseCategory, 'A12');
    expect(rows.single.completedCount, greaterThan(0));
  });

  test('lo staff può rifiutare e l’allievo non legge la coda altrui', () async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, completed: const {'q1', 'q2'});
    await ada.requestNewCycle(category: LicenseCategoryId.motore);
    await expectLater(
      ada.listRequests(),
      throwsA(
        isA<PracticeCycleException>().having((e) => e.denied, 'denied', true),
      ),
    );
    final staff = _student(store, studentId: 'segreteria', staff: true);
    final id = (await staff.listRequests()).single.id;
    await staff.reject(requestId: id);
    expect((await staff.listRequests()).single.status, 'rejected');
    final again = await ada.requestNewCycle(category: LicenseCategoryId.motore);
    expect(again.pending, isTrue);
  });

  test(
    'gli errori lezione verificabili entrano nel ciclo senza doppio conteggio',
    () async {
      final store = PracticeCycleMemoryStore();
      final ada = _student(
        store,
        bank: const {'q1'},
        lessons: [
          VerifiablePracticeAnswer(
            questionId: 'q1',
            topic: 2,
            correct: false,
            at: DateTime.utc(2026, 3, 1),
            origin: 'lesson',
          ),
        ],
      );
      final first = await ada.load(category: LicenseCategoryId.motore);
      final second = await ada.load(category: LicenseCategoryId.motore);
      expect(first.reviewItems.single.source, 'lesson');
      expect(second.reviewItems.single.wrongCount, 1);
      expect(first.completedQuestionIds, isEmpty);
    },
  );

  test(
    'un errore lezione dopo il recupero riapre la coda una sola volta',
    () async {
      final store = PracticeCycleMemoryStore();
      final lessons = <VerifiablePracticeAnswer>[
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 3, 1),
          origin: 'lesson',
          eventId: 'lesson-1',
        ),
      ];
      final ada = _student(store, bank: const {'q1'}, lessons: lessons);
      final opened = await ada.load(category: LicenseCategoryId.motore);
      expect(opened.reviewItems.single.isActive, isTrue);
      expect(opened.reviewItems.single.wrongCount, 1);

      final recovered = await ada.recordReview(
        category: LicenseCategoryId.motore,
        submissionId: 'review-1',
        answers: [_answer('q1', 'A')],
      );
      expect(recovered.reviewItems.single.isActive, isFalse);
      final recoveredAt = recovered.reviewItems.single.recoveredAt;

      lessons.add(
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 4, 1),
          origin: 'lesson',
          eventId: 'lesson-2',
        ),
      );
      final reopened = await ada.load(category: LicenseCategoryId.motore);
      expect(reopened.reviewItems.single.isActive, isTrue);
      expect(reopened.reviewItems.single.wrongCount, 2);
      expect(reopened.reviewItems.single.recoveredAt, recoveredAt);
      expect(reopened.reviewItems, hasLength(1));

      final again = await PracticeCycleRepositoryMemory(
        store: store,
        studentId: 'ada',
        bankQuestionIds: const {'q1'},
        correctOptionByQuestionId: const {'q1': 'A'},
        lessonAnswers: lessons,
      ).load(category: LicenseCategoryId.motore);
      expect(again.reviewItems.single.wrongCount, 2);
      expect(again.reviewItems.single.isActive, isTrue);
    },
  );

  test('senza archivio il repository non conferma nulla', () async {
    const repo = PracticeCycleRepositoryUnavailable();
    await expectLater(
      repo.load(category: LicenseCategoryId.motore),
      throwsA(
        isA<PracticeCycleException>().having(
          (error) => error.unavailable,
          'unavailable',
          true,
        ),
      ),
    );
    await expectLater(
      repo.requestNewCycle(category: LicenseCategoryId.motore),
      throwsA(isA<PracticeCycleException>()),
    );
  });

  test('la migrazione protegge staff, risposte vuote e doppi invii', () {
    final sql = File(
      'supabase/migrations/20261105160000_practice_cycles.sql',
    ).readAsStringSync();
    expect(sql, contains('is_school_staff()'));
    expect(sql, contains('selected_option IS NOT NULL'));
    expect(sql, contains('FOR UPDATE'));
    expect(sql, contains("status = 'pending'"));
    expect(sql, contains('ON CONFLICT DO NOTHING'));
    expect(sql, contains('practice_recorded_submissions'));
    expect(sql, contains('practice_imported_events'));
    expect(sql, contains("SET search_path = ''"));
    expect(sql, isNot(contains('DELETE FROM public.quiz_results')));
    expect(sql, isNot(contains('DELETE FROM public.exam_quiz_attempts')));
    expect(sql, isNot(contains('INSERT INTO public.questions')));
  });

  testWidgets('lo staff vede e approva la richiesta dal pannello', (
    tester,
  ) async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, completed: const {'q1', 'q2'});
    await ada.requestNewCycle(category: LicenseCategoryId.motore);
    final staff = _student(store, studentId: 'segreteria', staff: true);
    await tester.pumpWidget(
      MaterialApp(
        home: PracticeCycleRequestsAdminPage(repositoryOverride: staff),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Percorso A12'), findsOneWidget);
    expect(find.textContaining('Domande completate'), findsOneWidget);
    expect(find.textContaining('Errori ancora da ripassare'), findsOneWidget);
    await tester.tap(find.text('APPROVA E ATTIVA NUOVO CICLO'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Stato approved'), findsOneWidget);
    expect(find.text('APPROVA E ATTIVA NUOVO CICLO'), findsNothing);
  });

  testWidgets('la scheda di ripasso registra solo la risposta data', (
    tester,
  ) async {
    final store = PracticeCycleMemoryStore();
    final ada = _student(store, bank: const {'q1'});
    await ada.recordSheet(
      category: LicenseCategoryId.motore,
      submissionId: 'wrong',
      answers: [_answer('q1', 'B')],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PracticeReviewPlayerPage(
          categoryId: LicenseCategoryId.motore,
          repository: ada,
          questions: [
            QuizQuestion(
              id: 'q1',
              prompt: 'Domanda',
              optionA: 'Vela',
              optionB: 'Motore',
              optionC: 'Ancora',
              correctOption: QuizAnswerOption.a,
              lessonNumber: 2,
              licenseCategory: 'A12',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Domanda'), findsOneWidget);
    await tester.tap(find.text('Vela'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chiudi scheda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ripasso registrato'), findsOneWidget);
    final state = await ada.load(category: LicenseCategoryId.motore);
    expect(state.activeReviewCount, 0);
    expect(state.reviewItems.single.status, PracticeReviewStatus.recovered);
  });
}
