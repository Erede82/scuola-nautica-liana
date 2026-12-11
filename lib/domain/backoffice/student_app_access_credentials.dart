import 'ids.dart';

/// Modalità di consegna credenziali accesso app (Edge `create-student-app-access`).
enum StudentAppAccessDeliveryMode {
  /// Invito Auth: email per impostare password (nessuna password in chiaro).
  emailInvite,

  /// Password temporanea solo in risposta HTTP (mai via email).
  temporaryPassword,
}

/// Risposta Edge Function `create-student-app-access` (credenziali solo in memoria).
class StudentAppAccessCredentials {
  const StudentAppAccessCredentials({
    required this.studentId,
    required this.userId,
    required this.email,
    required this.deliveryMode,
    required this.emailSent,
    this.temporaryPassword,
  });

  final StudentId studentId;
  final String userId;
  final String email;
  final StudentAppAccessDeliveryMode deliveryMode;
  final bool emailSent;

  /// Presente solo con [StudentAppAccessDeliveryMode.temporaryPassword].
  final String? temporaryPassword;

  factory StudentAppAccessCredentials.fromEdgeJson(Map<String, dynamic> json) {
    final sid = json['studentId'] as String?;
    final uid = json['userId'] as String?;
    final em = json['email'] as String?;
    if (sid == null || uid == null || em == null) {
      throw FormatException('Risposta accesso app incompleta.');
    }
    final modeRaw = json['deliveryMode']?.toString();
    final mode = modeRaw == 'temporary_password'
        ? StudentAppAccessDeliveryMode.temporaryPassword
        : StudentAppAccessDeliveryMode.emailInvite;
    final pw = json['temporaryPassword'] as String?;
    if (mode == StudentAppAccessDeliveryMode.temporaryPassword &&
        (pw == null || pw.isEmpty)) {
      throw FormatException('Risposta accesso app senza password temporanea.');
    }
    return StudentAppAccessCredentials(
      studentId: sid,
      userId: uid,
      email: em,
      deliveryMode: mode,
      emailSent: json['emailSent'] == true,
      temporaryPassword: pw,
    );
  }
}

/// Esito Edge `student-auth-email` (reinvio attivazione / recovery).
class StudentAuthEmailResult {
  const StudentAuthEmailResult({
    required this.email,
    required this.emailSent,
    this.note,
  });

  final String email;
  final bool emailSent;
  final String? note;

  factory StudentAuthEmailResult.fromEdgeJson(Map<String, dynamic> json) {
    final em = json['email']?.toString();
    if (em == null || em.isEmpty) {
      throw FormatException('Risposta email Auth incompleta.');
    }
    if (json['emailSent'] != true) {
      throw FormatException('Provider email non ha confermato l’invio.');
    }
    return StudentAuthEmailResult(
      email: em,
      emailSent: true,
      note: json['note']?.toString(),
    );
  }
}
