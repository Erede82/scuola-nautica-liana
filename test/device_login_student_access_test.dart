import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/models/student_session.dart';
import 'package:scuola_nautica_liana/services/device_login_student_access.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

StudentSession _student(StudentRegistrationStatus status) {
  return StudentSession(
    studentId: 'stu-1',
    firstName: 'Ada',
    lastName: 'Lovelace',
    email: 'ada@example.com',
    enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
    registrationStatus: status,
  );
}

void main() {
  const noStaff = StaffAccessSnapshot(
    isLoading: false,
    hasAuthSession: true,
  );

  test('active student può collegare PC', () {
    expect(
      canUseStudentDeviceLogin(
        student: _student(StudentRegistrationStatus.active),
        staffSnap: noStaff,
      ),
      isTrue,
    );
  });

  test('completed non passa gate UI (Edge approve solo active)', () {
    expect(
      canUseStudentDeviceLogin(
        student: _student(StudentRegistrationStatus.completed),
        staffSnap: noStaff,
      ),
      isFalse,
    );
  });

  test('pending / staff / preview bloccati', () {
    expect(
      canUseStudentDeviceLogin(
        student: _student(StudentRegistrationStatus.pending),
        staffSnap: noStaff,
      ),
      isFalse,
    );
    expect(
      canUseStudentDeviceLogin(
        student: _student(StudentRegistrationStatus.active),
        staffSnap: const StaffAccessSnapshot(
          isLoading: false,
          hasAuthSession: true,
          staffRole: StaffSchoolRole.schoolAdmin,
        ),
      ),
      isFalse,
    );
    expect(
      canUseStudentDeviceLogin(
        student: _student(StudentRegistrationStatus.active),
        staffSnap: noStaff,
        isStaffPreview: true,
      ),
      isFalse,
    );
    expect(
      canUseStudentDeviceLogin(student: null, staffSnap: noStaff),
      isFalse,
    );
  });
}
