import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_update/app_update_visibility.dart';
import '../services/device_login_pc_session_guard.dart';
import '../services/student_session_resume.dart';

/// Ripristina la sessione allievo personale al ritorno in foreground.
///
/// Non arma idle PC e non interferisce con [DeviceLoginPcSessionGuard].
class StudentSessionLifecycleHost extends StatefulWidget {
  const StudentSessionLifecycleHost({super.key, required this.child});

  final Widget child;

  @override
  State<StudentSessionLifecycleHost> createState() =>
      _StudentSessionLifecycleHostState();
}

class _StudentSessionLifecycleHostState
    extends State<StudentSessionLifecycleHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // iOS Safari/PWA: standby spesso non emette solo AppLifecycle resumed.
    installAppUpdateVisibilityListener(_resumePersonalSession);
  }

  @override
  void dispose() {
    uninstallAppUpdateVisibilityListener(_resumePersonalSession);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _resumePersonalSession() {
    if (DeviceLoginPcSessionGuard.instance.isQrPcSession) return;
    unawaited(StudentSessionResume.recoverAfterForeground());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _resumePersonalSession();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
