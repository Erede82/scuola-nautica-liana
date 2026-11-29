import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../domain/practice_cycle.dart';
import '../domain/quiz_license_category.dart';
import '../models/license_models.dart';

class PracticeCycleException implements Exception {
  const PracticeCycleException(
    this.message, {
    this.unavailable = false,
    this.denied = false,
  });

  final String message;
  final bool unavailable;
  final bool denied;

  @override
  String toString() => message;
}

class PracticeCycleState {
  const PracticeCycleState({
    required this.cycleId,
    required this.studentId,
    required this.licenseCategory,
    required this.completedQuestionIds,
    required this.reviewItems,
    this.requestStatus,
  });

  final String cycleId;
  final String studentId;
  final String licenseCategory;
  final Set<String> completedQuestionIds;
  final List<PracticeReviewItem> reviewItems;

  /// `pending`, `approved`, `rejected` oppure null.
  final String? requestStatus;

  int get activeReviewCount =>
      reviewItems.where((item) => item.isActive).length;
}

class PracticeRecordedAnswer {
  const PracticeRecordedAnswer({
    required this.questionId,
    required this.topic,
    required this.selectedOption,
  });

  final String questionId;
  final int topic;

  /// Null: domanda solo visualizzata, non completata.
  final String? selectedOption;
}

class PracticeCycleRequestResult {
  const PracticeCycleRequestResult({
    required this.ok,
    required this.status,
    required this.created,
  });

  final bool ok;
  final String status;
  final bool created;

  bool get pending => ok && status == 'pending';
}

class PracticeCycleStaffRequest {
  const PracticeCycleStaffRequest({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.licenseCategory,
    required this.requestedAt,
    required this.status,
    required this.completedCount,
    required this.activeReviewCount,
    this.cycleCompletedAt,
  });

  final String id;
  final String studentId;
  final String studentName;
  final String licenseCategory;
  final DateTime requestedAt;
  final String status;
  final DateTime? cycleCompletedAt;
  final int completedCount;
  final int activeReviewCount;
}

abstract class PracticeCycleRepository {
  Future<PracticeCycleState> load({required LicenseCategoryId category});

  Future<PracticeCycleState> recordSheet({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  });

  Future<PracticeCycleState> recordReview({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  });

  Future<PracticeCycleRequestResult> requestNewCycle({
    required LicenseCategoryId category,
  });

  Future<List<PracticeCycleStaffRequest>> listRequests();

  Future<String> approve({
    required String studentId,
    required String licenseCategory,
  });

  Future<void> reject({required String requestId});

  /// Staff: chiude il ciclo aperto e ne apre uno vuoto (storico precedente intatto).
  Future<String> openFresh({
    required String studentId,
    required String licenseCategory,
  });
}

class PracticeCycleRepositoryUnavailable implements PracticeCycleRepository {
  const PracticeCycleRepositoryUnavailable();

  static final _error = Future<Never>.error(
    const PracticeCycleException(
      'Connessione non disponibile. I dati del ciclo non sono stati letti.',
      unavailable: true,
    ),
  );

  @override
  Future<PracticeCycleState> load({required LicenseCategoryId category}) {
    return _error;
  }

  @override
  Future<PracticeCycleState> recordSheet({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) {
    return _error;
  }

  @override
  Future<PracticeCycleState> recordReview({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) {
    return _error;
  }

  @override
  Future<PracticeCycleRequestResult> requestNewCycle({
    required LicenseCategoryId category,
  }) {
    return _error;
  }

  @override
  Future<List<PracticeCycleStaffRequest>> listRequests() {
    return _error;
  }

  @override
  Future<String> approve({
    required String studentId,
    required String licenseCategory,
  }) {
    return Future.error(
      const PracticeCycleException(
        'Solo lo staff può attivare un nuovo ciclo.',
        denied: true,
      ),
    );
  }

  @override
  Future<void> reject({required String requestId}) {
    return Future.error(
      const PracticeCycleException(
        'Solo lo staff può rifiutare una richiesta.',
        denied: true,
      ),
    );
  }

  @override
  Future<String> openFresh({
    required String studentId,
    required String licenseCategory,
  }) {
    return Future.error(
      const PracticeCycleException(
        'Solo lo staff può aprire un ciclo pulito.',
        denied: true,
      ),
    );
  }
}

/// Ciclo in-memory per i test del repository (store condiviso).
class PracticeCycleMemoryCycle {
  PracticeCycleMemoryCycle({
    required this.id,
    required this.studentId,
    required this.licenseCategory,
    Set<String>? completedQuestionIds,
    List<PracticeReviewItem>? reviewItems,
    this.previousCycleId,
  }) : completedQuestionIds = completedQuestionIds ?? <String>{},
       reviewItems = reviewItems ?? <PracticeReviewItem>[],
       submissions = <String>{},
       importedLessonEventIds = <String>{};

  final String id;
  final String studentId;
  final String licenseCategory;
  final Set<String> completedQuestionIds;
  final List<PracticeReviewItem> reviewItems;
  final Set<String> submissions;
  final Set<String> importedLessonEventIds;
  final String? previousCycleId;
  bool reconciled = false;
  String? requestId;
  String? requestStatus;
  DateTime? requestedAt;
  DateTime? lastCompletedAt;
}

/// Archivio condiviso: due istanze dello stesso store simulano due dispositivi.
class PracticeCycleMemoryStore {
  final Map<String, PracticeCycleMemoryCycle> open = {};
  final Map<String, PracticeCycleMemoryCycle> closed = {};
  int _n = 0;

  String nextId(String prefix) => '$prefix-${++_n}';

  static String key(String studentId, String category) =>
      '$studentId|$category';
}

class PracticeCycleRepositoryMemory implements PracticeCycleRepository {
  PracticeCycleRepositoryMemory({
    required this.store,
    required this.studentId,
    this.callerIsStaff = false,
    this.bankQuestionIds = const {},
    this.correctOptionByQuestionId = const {},
    this.lessonAnswers = const [],
    Set<String>? alreadyCompletedQuestionIds,
  }) : _seedCompleted = alreadyCompletedQuestionIds ?? const {};

  final PracticeCycleMemoryStore store;
  final String studentId;
  final bool callerIsStaff;
  final Set<String> bankQuestionIds;
  final Map<String, String> correctOptionByQuestionId;
  final List<VerifiablePracticeAnswer> lessonAnswers;
  final Set<String> _seedCompleted;

  PracticeCycleRepositoryMemory forStudent(
    String otherStudentId, {
    bool? staff,
  }) {
    return PracticeCycleRepositoryMemory(
      store: store,
      studentId: otherStudentId,
      callerIsStaff: staff ?? callerIsStaff,
      bankQuestionIds: bankQuestionIds,
      correctOptionByQuestionId: correctOptionByQuestionId,
      lessonAnswers: lessonAnswers,
      alreadyCompletedQuestionIds: _seedCompleted,
    );
  }

  String _category(LicenseCategoryId category) {
    final db = dbLicenseCategoryFor(category);
    if (db != 'A12' && db != 'D1') {
      throw const PracticeCycleException('Categoria non supportata.');
    }
    return db!;
  }

  PracticeCycleMemoryCycle _open(String category) {
    final key = PracticeCycleMemoryStore.key(studentId, category);
    final existing = store.open[key];
    if (existing != null) {
      _syncLessons(existing);
      return existing;
    }
    final created = PracticeCycleMemoryCycle(
      id: store.nextId('cycle'),
      studentId: studentId,
      licenseCategory: category,
      completedQuestionIds: {..._seedCompleted},
    );
    created.reconciled = true;
    store.open[key] = created;
    _syncLessons(created);
    return created;
  }

  void _syncLessons(PracticeCycleMemoryCycle cycle) {
    if (lessonAnswers.isEmpty) return;
    final merged = mergeVerifiableReviewAnswers(
      studentId: studentId,
      cycleId: cycle.id,
      existing: cycle.reviewItems,
      answers: lessonAnswers,
      importedEventIds: cycle.importedLessonEventIds,
    );
    cycle.reviewItems
      ..clear()
      ..addAll(merged.items);
    cycle.importedLessonEventIds
      ..clear()
      ..addAll(merged.importedEventIds);
    cycle.completedQuestionIds.addAll(merged.completedQuestionIds);
  }

  PracticeCycleState _state(PracticeCycleMemoryCycle cycle) {
    return PracticeCycleState(
      cycleId: cycle.id,
      studentId: cycle.studentId,
      licenseCategory: cycle.licenseCategory,
      completedQuestionIds: {...cycle.completedQuestionIds},
      reviewItems: List<PracticeReviewItem>.from(cycle.reviewItems),
      requestStatus: cycle.requestStatus,
    );
  }

  PracticeCycleSnapshot _snapshot(PracticeCycleMemoryCycle cycle) {
    return PracticeCycleSnapshot(
      cycleId: cycle.id,
      studentId: cycle.studentId,
      licenseCategory: cycle.licenseCategory,
      completedQuestionIds: {...cycle.completedQuestionIds},
      reviewItems: List<PracticeReviewItem>.from(cycle.reviewItems),
      submissionIds: {...cycle.submissions},
      newCycleRequested: cycle.requestStatus == 'pending',
    );
  }

  void _apply(PracticeCycleSnapshot snapshot, PracticeCycleMemoryCycle cycle) {
    cycle.completedQuestionIds
      ..clear()
      ..addAll(snapshot.completedQuestionIds);
    cycle.reviewItems
      ..clear()
      ..addAll(snapshot.reviewItems);
    cycle.submissions
      ..clear()
      ..addAll(snapshot.submissionIds);
  }

  List<PracticeAnswer> _verified(List<PracticeRecordedAnswer> answers) {
    final out = <PracticeAnswer>[];
    for (final answer in answers) {
      final selected = answer.selectedOption?.trim();
      if (selected == null || selected.isEmpty) continue;
      final expected = correctOptionByQuestionId[answer.questionId];
      if (expected == null) {
        throw const PracticeCycleException(
          'Domanda senza risposta verificabile nella banca dati.',
        );
      }
      out.add(
        PracticeAnswer(
          questionId: answer.questionId,
          topic: answer.topic,
          kind: selected.toUpperCase() == expected.toUpperCase()
              ? PracticeAnswerKind.correct
              : PracticeAnswerKind.wrong,
        ),
      );
    }
    return out;
  }

  @override
  Future<PracticeCycleState> load({required LicenseCategoryId category}) async {
    return _state(_open(_category(category)));
  }

  @override
  Future<PracticeCycleState> recordSheet({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) async {
    final cycle = _open(_category(category));
    final update = recordPracticeSheet(
      snapshot: _snapshot(cycle),
      submissionId: submissionId,
      answers: _verified(answers),
      at: DateTime.now(),
    );
    _apply(update.snapshot, cycle);
    if (update.applied && cycle.completedQuestionIds.isNotEmpty) {
      cycle.lastCompletedAt = DateTime.now();
    }
    return _state(cycle);
  }

  @override
  Future<PracticeCycleState> recordReview({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) async {
    final cycle = _open(_category(category));
    if (cycle.submissions.contains(submissionId)) return _state(cycle);
    var snapshot = _snapshot(cycle);
    final at = DateTime.now();
    for (final answer in _verified(answers)) {
      snapshot = recordReviewAnswer(
        snapshot: snapshot,
        questionId: answer.questionId,
        kind: answer.kind,
        at: at,
      );
    }
    cycle.submissions.add(submissionId);
    _apply(
      PracticeCycleSnapshot(
        cycleId: snapshot.cycleId,
        studentId: snapshot.studentId,
        licenseCategory: snapshot.licenseCategory,
        completedQuestionIds: snapshot.completedQuestionIds,
        reviewItems: snapshot.reviewItems,
        submissionIds: cycle.submissions,
        newCycleRequested: snapshot.newCycleRequested,
      ),
      cycle,
    );
    return _state(cycle);
  }

  @override
  Future<PracticeCycleRequestResult> requestNewCycle({
    required LicenseCategoryId category,
  }) async {
    final cycle = _open(_category(category));
    if (bankQuestionIds.isEmpty ||
        !cycle.completedQuestionIds.containsAll(bankQuestionIds)) {
      return const PracticeCycleRequestResult(
        ok: false,
        status: 'incomplete',
        created: false,
      );
    }
    if (cycle.requestStatus == 'pending') {
      return const PracticeCycleRequestResult(
        ok: true,
        status: 'pending',
        created: false,
      );
    }
    if (cycle.requestStatus == 'approved') {
      return const PracticeCycleRequestResult(
        ok: false,
        status: 'approved',
        created: false,
      );
    }
    cycle.requestId ??= store.nextId('request');
    cycle.requestStatus = 'pending';
    cycle.requestedAt = DateTime.now();
    return const PracticeCycleRequestResult(
      ok: true,
      status: 'pending',
      created: true,
    );
  }

  @override
  Future<List<PracticeCycleStaffRequest>> listRequests() async {
    _requireStaff();
    final rows = <PracticeCycleStaffRequest>[];
    for (final cycle in store.open.values) {
      if (cycle.requestStatus == null || cycle.requestId == null) continue;
      rows.add(_staffRow(cycle));
    }
    for (final cycle in store.closed.values) {
      if (cycle.requestStatus == null || cycle.requestId == null) continue;
      rows.add(_staffRow(cycle));
    }
    rows.sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    return rows;
  }

  PracticeCycleStaffRequest _staffRow(PracticeCycleMemoryCycle cycle) {
    return PracticeCycleStaffRequest(
      id: cycle.requestId!,
      studentId: cycle.studentId,
      studentName: cycle.studentId,
      licenseCategory: cycle.licenseCategory,
      requestedAt: cycle.requestedAt ?? DateTime.now(),
      status: cycle.requestStatus!,
      cycleCompletedAt: cycle.lastCompletedAt,
      completedCount: cycle.completedQuestionIds.length,
      activeReviewCount: cycle.reviewItems
          .where((item) => item.isActive)
          .length,
    );
  }

  @override
  Future<String> approve({
    required String studentId,
    required String licenseCategory,
  }) async {
    _requireStaff();
    final key = PracticeCycleMemoryStore.key(studentId, licenseCategory);
    final current = store.open[key];
    if (current == null || current.requestStatus != 'pending') {
      if (current != null) return current.id;
      throw const PracticeCycleException(
        'Nessuna richiesta pendente.',
        denied: true,
      );
    }
    current.requestStatus = 'approved';
    store.closed[current.id] = current;
    final nextId = store.nextId('cycle');
    final next = PracticeCycleMemoryCycle(
      id: nextId,
      studentId: studentId,
      licenseCategory: licenseCategory,
      reviewItems: [
        for (final item in current.reviewItems)
          PracticeReviewItem(
            studentId: item.studentId,
            questionId: item.questionId,
            topic: item.topic,
            cycleId: nextId,
            wrongCount: item.wrongCount,
            lastWrongAt: item.lastWrongAt,
            status: item.status,
            recoveredAt: item.recoveredAt,
            source: item.source,
          ),
      ],
      previousCycleId: current.id,
    );
    next.importedLessonEventIds.addAll(current.importedLessonEventIds);
    next.reconciled = true;
    store.open[key] = next;
    return next.id;
  }

  @override
  Future<void> reject({required String requestId}) async {
    _requireStaff();
    for (final cycle in [...store.open.values, ...store.closed.values]) {
      if (cycle.requestId != requestId) continue;
      if (cycle.requestStatus == 'approved') {
        throw const PracticeCycleException(
          'Una richiesta approvata non può essere rifiutata.',
          denied: true,
        );
      }
      cycle.requestStatus = 'rejected';
      return;
    }
    throw const PracticeCycleException('Richiesta non trovata.');
  }

  @override
  Future<String> openFresh({
    required String studentId,
    required String licenseCategory,
  }) async {
    _requireStaff();
    final key = PracticeCycleMemoryStore.key(studentId, licenseCategory);
    final current = store.open[key];
    if (current != null) {
      if (current.requestStatus == 'pending') {
        current.requestStatus = 'rejected';
      }
      store.closed[current.id] = current;
      store.open.remove(key);
    }
    final nextId = store.nextId('cycle');
    final next = PracticeCycleMemoryCycle(
      id: nextId,
      studentId: studentId,
      licenseCategory: licenseCategory,
      previousCycleId: current?.id,
    );
    next.reconciled = true;
    store.open[key] = next;
    return nextId;
  }

  void _requireStaff() {
    if (!callerIsStaff) {
      throw const PracticeCycleException(
        'Solo lo staff può autorizzare un nuovo ciclo.',
        denied: true,
      );
    }
  }
}

class PracticeCycleRepositorySupabase implements PracticeCycleRepository {
  PracticeCycleRepositorySupabase({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<T> _rpc<T>(String name, Map<String, dynamic> params) async {
    try {
      final raw = await _client.rpc(name, params: params);
      return raw as T;
    } on PracticeCycleException {
      rethrow;
    } catch (error) {
      final message = error.toString();
      final denied =
          message.contains('only school staff') ||
          message.contains('cannot be rejected');
      throw PracticeCycleException(
        denied
            ? 'Operazione non autorizzata.'
            : 'Connessione non disponibile. Nessun dato è stato confermato.',
        unavailable: !denied,
        denied: denied,
      );
    }
  }

  PracticeCycleState _parseState(Map<String, dynamic> json) {
    final reviews = <PracticeReviewItem>[];
    final rawReviews = json['review_items'];
    if (rawReviews is List) {
      for (final row in rawReviews) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        final status = map['status'] == 'recovered'
            ? PracticeReviewStatus.recovered
            : PracticeReviewStatus.active;
        reviews.add(
          PracticeReviewItem(
            studentId: map['student_id'].toString(),
            questionId: map['question_id'].toString(),
            topic: (map['topic'] as num?)?.toInt() ?? 0,
            cycleId: map['cycle_id'].toString(),
            wrongCount: (map['wrong_count'] as num?)?.toInt() ?? 1,
            lastWrongAt:
                DateTime.tryParse(map['last_wrong_at']?.toString() ?? '') ??
                DateTime.now(),
            status: status,
            recoveredAt: DateTime.tryParse(
              map['recovered_at']?.toString() ?? '',
            ),
            source: map['source']?.toString() ?? 'multischeda',
          ),
        );
      }
    }
    final completed = <String>{};
    final rawCompleted = json['completed_question_ids'];
    if (rawCompleted is List) {
      for (final id in rawCompleted) {
        final text = id?.toString().trim() ?? '';
        if (text.isNotEmpty) completed.add(text);
      }
    }
    return PracticeCycleState(
      cycleId: json['cycle_id'].toString(),
      studentId: '',
      licenseCategory: json['license_category'].toString(),
      completedQuestionIds: completed,
      reviewItems: reviews,
      requestStatus: json['request_status']?.toString(),
    );
  }

  String _db(LicenseCategoryId category) {
    final db = dbLicenseCategoryFor(category);
    if (db == null) {
      throw const PracticeCycleException('Categoria non supportata.');
    }
    return db;
  }

  List<Map<String, dynamic>> _payload(List<PracticeRecordedAnswer> answers) {
    return [
      for (final answer in answers)
        {
          'question_id': answer.questionId,
          'topic': answer.topic,
          'selected_option': answer.selectedOption,
        },
    ];
  }

  @override
  Future<PracticeCycleState> load({required LicenseCategoryId category}) async {
    final raw = await _rpc<dynamic>('fetch_practice_cycle_state', {
      'p_license_category': _db(category),
    });
    return _parseState(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<PracticeCycleState> recordSheet({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) async {
    final raw = await _rpc<dynamic>('record_practice_sheet', {
      'p_license_category': _db(category),
      'p_submission_id': submissionId,
      'p_answers': _payload(answers),
    });
    return _parseState(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<PracticeCycleState> recordReview({
    required LicenseCategoryId category,
    required String submissionId,
    required List<PracticeRecordedAnswer> answers,
  }) async {
    final raw = await _rpc<dynamic>('record_practice_review', {
      'p_license_category': _db(category),
      'p_submission_id': submissionId,
      'p_answers': _payload(answers),
    });
    return _parseState(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<PracticeCycleRequestResult> requestNewCycle({
    required LicenseCategoryId category,
  }) async {
    final raw = await _rpc<dynamic>('request_new_practice_cycle', {
      'p_license_category': _db(category),
    });
    final map = Map<String, dynamic>.from(raw as Map);
    return PracticeCycleRequestResult(
      ok: map['ok'] == true,
      status: map['status']?.toString() ?? '',
      created: map['created'] == true,
    );
  }

  @override
  Future<List<PracticeCycleStaffRequest>> listRequests() async {
    final raw = await _rpc<dynamic>('list_practice_cycle_requests', {});
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map)
          PracticeCycleStaffRequest(
            id: row['id'].toString(),
            studentId: row['student_id'].toString(),
            studentName: row['student_name']?.toString() ?? '',
            licenseCategory: row['license_category'].toString(),
            requestedAt:
                DateTime.tryParse(row['requested_at']?.toString() ?? '') ??
                DateTime.now(),
            status: row['status'].toString(),
            cycleCompletedAt: DateTime.tryParse(
              row['cycle_completed_at']?.toString() ?? '',
            ),
            completedCount: (row['completed_count'] as num?)?.toInt() ?? 0,
            activeReviewCount:
                (row['active_review_count'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  @override
  Future<String> approve({
    required String studentId,
    required String licenseCategory,
  }) async {
    final raw = await _rpc<dynamic>('activate_practice_cycle', {
      'p_student_id': studentId,
      'p_license_category': licenseCategory,
    });
    return raw.toString();
  }

  @override
  Future<void> reject({required String requestId}) async {
    await _rpc<dynamic>('reject_practice_cycle_request', {
      'p_request_id': requestId,
    });
  }

  @override
  Future<String> openFresh({
    required String studentId,
    required String licenseCategory,
  }) async {
    final raw = await _rpc<dynamic>('staff_open_fresh_practice_cycle', {
      'p_student_id': studentId,
      'p_license_category': licenseCategory,
    });
    return raw.toString();
  }
}

PracticeCycleRepository get practiceCycleRepository {
  if (SupabaseConfig.isConfigured) {
    return PracticeCycleRepositorySupabase();
  }
  return const PracticeCycleRepositoryUnavailable();
}
