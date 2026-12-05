import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_access.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

void main() {
  group('canUseAdminDeviceLogin', () {
    test('feature OFF → DENY anche school_admin', () {
      expect(
        canUseAdminDeviceLogin(
          staffSnap: const StaffAccessSnapshot(
            isLoading: false,
            hasAuthSession: true,
            staffRole: StaffSchoolRole.schoolAdmin,
          ),
          featureEnabled: false,
        ),
        isFalse,
      );
    });

    test('school_admin + feature ON → ALLOW', () {
      expect(
        canUseAdminDeviceLogin(
          staffSnap: const StaffAccessSnapshot(
            isLoading: false,
            hasAuthSession: true,
            staffRole: StaffSchoolRole.schoolAdmin,
          ),
          featureEnabled: true,
        ),
        isTrue,
      );
    });

    test('staff / instructor / null → DENY', () {
      for (final role in [
        StaffSchoolRole.staff,
        StaffSchoolRole.instructor,
        null,
      ]) {
        expect(
          canUseAdminDeviceLogin(
            staffSnap: StaffAccessSnapshot(
              isLoading: false,
              hasAuthSession: true,
              staffRole: role,
            ),
            featureEnabled: true,
          ),
          isFalse,
          reason: 'role=$role',
        );
      }
    });

    test('loading → DENY', () {
      expect(
        canUseAdminDeviceLogin(
          staffSnap: const StaffAccessSnapshot(
            isLoading: true,
            hasAuthSession: true,
            staffRole: StaffSchoolRole.schoolAdmin,
          ),
          featureEnabled: true,
        ),
        isFalse,
      );
    });
  });
}
