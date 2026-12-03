import 'package:flutter/material.dart';

import '../data/admin_inbox_badge_notifier.dart';
import '../pages/admin_inbox_page.dart';

/// Icona campanella + badge numerico per AppBar admin.
class AdminInboxBellAction extends StatefulWidget {
  const AdminInboxBellAction({super.key});

  @override
  State<AdminInboxBellAction> createState() => _AdminInboxBellActionState();
}

class _AdminInboxBellActionState extends State<AdminInboxBellAction> {
  @override
  void initState() {
    super.initState();
    AdminInboxBadgeNotifier.refresh();
  }

  Future<void> _openInbox() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AdminInboxPage()),
    );
    await AdminInboxBadgeNotifier.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdminInboxBadgeNotifier.openCount,
      builder: (context, count, _) {
        return IconButton(
          key: const ValueKey('admin-inbox-bell'),
          tooltip: 'Notifiche registrazioni',
          onPressed: _openInbox,
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: const Icon(Icons.notifications_outlined, color: Colors.white),
          ),
        );
      },
    );
  }
}
