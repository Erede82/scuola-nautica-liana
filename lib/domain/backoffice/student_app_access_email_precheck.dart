import 'ids.dart';

/// Codici conflitto accesso app (Edge `create-student-app-access`).
abstract final class StudentAppAccessConflictCode {
  static const studentAlreadyLinked = 'STUDENT_ALREADY_LINKED';
  static const emailLinkedStudent = 'EMAIL_LINKED_STUDENT';
  static const emailSelfRegistered = 'EMAIL_SELF_REGISTERED';
  static const emailAuthUnlinked = 'EMAIL_AUTH_UNLINKED';
  static const emailStaffConflict = 'EMAIL_STAFF_CONFLICT';
  static const emailOrphanAnagrafica = 'EMAIL_ORPHAN_ANAGRAFICA';
  static const emailLookupFailed = 'EMAIL_LOOKUP_FAILED';
  static const linkFailedAfterInvite = 'LINK_FAILED_AFTER_INVITE';
}

/// Esito precheck email (staff-only). Mai implica invio email.
class StudentAppAccessEmailPrecheck {
  const StudentAppAccessEmailPrecheck({
    required this.available,
    required this.email,
    this.code,
    this.message,
    this.linkedStudentId,
    this.orphanStudentId,
    this.linkedStudentName,
    this.role,
    this.authUserPresent = false,
  });

  final bool available;
  final String email;
  final String? code;
  final String? message;
  final StudentId? linkedStudentId;
  final StudentId? orphanStudentId;
  final String? linkedStudentName;
  final String? role;
  final bool authUserPresent;

  /// Anagrafica da aprire se lo staff sceglie di non creare un duplicato.
  StudentId? get openableStudentId => linkedStudentId ?? orphanStudentId;

  factory StudentAppAccessEmailPrecheck.fromEdgeJson(
    Map<String, dynamic> json, {
    required String fallbackEmail,
  }) {
    final available = json['available'] == true && json['success'] != false;
    final code = json['code']?.toString();
    final linked = json['linkedStudentId']?.toString();
    final orphan = json['orphanStudentId']?.toString();
    final authId = json['authUserId']?.toString();
    return StudentAppAccessEmailPrecheck(
      available: available,
      email: (json['email']?.toString() ?? fallbackEmail).trim().toLowerCase(),
      code: (code == null || code.isEmpty || code == 'null') ? null : code,
      message: json['error']?.toString(),
      linkedStudentId: (linked != null && linked.isNotEmpty) ? linked : null,
      orphanStudentId: (orphan != null && orphan.isNotEmpty) ? orphan : null,
      linkedStudentName: json['linkedStudentName']?.toString(),
      role: json['role']?.toString(),
      authUserPresent: authId != null && authId.isNotEmpty,
    );
  }
}

/// Conflitto accesso app tipizzato (409/422 Edge). [emailSent] sempre false salvo
/// [StudentAppAccessConflictCode.linkFailedAfterInvite].
class StudentAppAccessConflictException implements Exception {
  StudentAppAccessConflictException({
    required this.code,
    required this.message,
    this.linkedStudentId,
    this.orphanStudentId,
    this.linkedStudentName,
    this.emailSent = false,
  });

  final String code;
  final String message;
  final StudentId? linkedStudentId;
  final StudentId? orphanStudentId;
  final String? linkedStudentName;
  final bool emailSent;

  StudentId? get openableStudentId => linkedStudentId ?? orphanStudentId;

  @override
  String toString() => message;
}
