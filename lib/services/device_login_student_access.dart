import 'package:flutter/widgets.dart';

import '../domain/backoffice/backoffice_enums.dart';
import '../models/app_auth_summary.dart';
import '../models/student_session.dart';
import 'demo_student_enrollment.dart';
import 'device_login_admin_qr_context.dart';
import 'staff_access_service.dart';
import 'student_area_context.dart';

/// Gate UI per «Collega un computer» / card Home QR-Code.
///
/// Allineato a Edge approve: solo `registration_status=active`.
/// `completed` era mostrato in UI ma rifiutato dal backend (403).
/// Pending, staff, ospiti e anteprima staff restano esclusi.
bool canUseStudentDeviceLogin({
  required StudentSession? student,
  required StaffAccessSnapshot staffSnap,
  bool isStaffPreview = false,
}) {
  if (isStaffPreview) return false;
  if (staffSnap.staffRole != null) return false;
  if (student == null) return false;
  switch (student.registrationStatus) {
    case StudentRegistrationStatus.active:
      return true;
    case StudentRegistrationStatus.completed:
    case StudentRegistrationStatus.pending:
    case StudentRegistrationStatus.suspended:
    case StudentRegistrationStatus.withdrawn:
      return false;
  }
}

bool canUseStudentDeviceLoginFromContext(BuildContext context) {
  return canUseStudentDeviceLogin(
    student: studentSession.value,
    staffSnap: staffAccessNotifier.value,
    isStaffPreview: StudentAreaContext.of(context).isStaffPreview,
  );
}

/// Convenience for Account hub summary.
bool canUseStudentDeviceLoginFromSummary(
  AppAuthSummary summary, {
  bool isStaffPreview = false,
}) {
  if (isStaffPreview) return false;
  if (summary.staffRole != null) return false;
  if (summary.kind == AppUserKind.guest ||
      summary.kind == AppUserKind.staffOnly ||
      summary.kind == AppUserKind.authenticatedLimited) {
    return false;
  }
  final student = summary.studentSession;
  if (student == null) return false;
  return canUseStudentDeviceLogin(
    student: student,
    staffSnap: const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: null,
    ),
  );
}

/// Voce / card «Collega un computer» solo su client autorizzante (smartphone).
///
/// Su desktop web la scansione non è appropriata: il QR si mostra da Login →
/// «Mostra QR allievi sul PC».
bool canShowStudentCollegaComputerEntryFromContext(
  BuildContext context, {
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
  bool? offerScannerOverride,
}) {
  final offerScanner = offerScannerOverride ??
      canOfferQrScanner(
        isDesktopWebOverride: isDesktopWebOverride,
        isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
      );
  return canUseStudentDeviceLoginFromContext(context) && offerScanner;
}

/// Variante Account hub.
bool canShowStudentCollegaComputerEntryFromSummary(
  AppAuthSummary summary, {
  bool isStaffPreview = false,
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
  bool? offerScannerOverride,
}) {
  final offerScanner = offerScannerOverride ??
      canOfferQrScanner(
        isDesktopWebOverride: isDesktopWebOverride,
        isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
      );
  return canUseStudentDeviceLoginFromSummary(
        summary,
        isStaffPreview: isStaffPreview,
      ) &&
      offerScanner;
}
