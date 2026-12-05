import 'package:flutter/widgets.dart';

import '../config/device_login_admin_qr_config.dart';
import '../domain/staff/staff_school_role.dart';
import 'staff_access_service.dart';

/// Gate UI per scanner/conferma QR gestionale admin.
///
/// Allineato a Edge admin-approve: solo `school_admin` + feature flag.
/// Staff, instructor, allievi e ospiti restano esclusi.
bool canUseAdminDeviceLogin({
  required StaffAccessSnapshot staffSnap,
  bool featureEnabled = DeviceLoginAdminQrConfig.enabled,
}) {
  if (!featureEnabled) return false;
  if (staffSnap.isLoading) return false;
  return staffSnap.staffRole == StaffSchoolRole.schoolAdmin;
}

bool canUseAdminDeviceLoginFromContext(BuildContext context) {
  return canUseAdminDeviceLogin(staffSnap: staffAccessNotifier.value);
}
