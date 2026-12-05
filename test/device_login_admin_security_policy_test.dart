import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_access.dart';
import 'package:scuola_nautica_liana/services/device_login_student_access.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/models/student_session.dart';

/// Specifica escalation: allinea UI gates al contratto Edge documentato.
/// I casi Edge MFA/audience restano collaudati su staging (vedi piano ops).
void main() {
  const noStaff = StaffAccessSnapshot(
    isLoading: false,
    hasAuthSession: true,
  );
  final activeStudent = StudentSession(
    studentId: 'stu-1',
    firstName: 'Ada',
    lastName: 'Lovelace',
    email: 'ada@example.com',
    enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
    registrationStatus: StudentRegistrationStatus.active,
  );

  test('studente non vede scanner admin (feature ON)', () {
    expect(
      canUseAdminDeviceLogin(
        staffSnap: noStaff,
        featureEnabled: true,
      ),
      isFalse,
    );
  });

  test('studente resta sul gate QR allievo; admin UI non lo apre', () {
    expect(
      canUseStudentDeviceLogin(
        student: activeStudent,
        staffSnap: noStaff,
      ),
      isTrue,
    );
    expect(
      canUseStudentDeviceLogin(
        student: activeStudent,
        staffSnap: const StaffAccessSnapshot(
          isLoading: false,
          hasAuthSession: true,
          staffRole: StaffSchoolRole.schoolAdmin,
        ),
      ),
      isFalse,
    );
  });

  test('staff non-admin falsifica ruolo in UI → DENY scanner admin', () {
    expect(
      canUseAdminDeviceLogin(
        staffSnap: const StaffAccessSnapshot(
          isLoading: false,
          hasAuthSession: true,
          staffRole: StaffSchoolRole.staff,
        ),
        featureEnabled: true,
      ),
      isFalse,
    );
  });

  test('ruoli autorizzati Edge = solo school_admin', () {
    expect(DeviceLoginAdminQrConfig.authorizedDbRoles, {'school_admin'});
    expect(
      DeviceLoginAdminQrConfig.authorizedDbRoles.contains('staff'),
      isFalse,
    );
    expect(
      DeviceLoginAdminQrConfig.authorizedDbRoles.contains('student'),
      isFalse,
    );
  });

  test('feature flag default OFF (no attivazione accidentale)', () {
    expect(DeviceLoginAdminQrConfig.enabled, isFalse);
  });
}
