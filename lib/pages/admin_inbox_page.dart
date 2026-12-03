import 'package:flutter/material.dart';

import '../data/admin_inbox_badge_notifier.dart';
import '../domain/admin_inbox/admin_inbox_event.dart';
import '../repositories/admin_inbox/admin_inbox_registry.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';
import '../widgets/staff/staff_access_gate.dart';
import 'backoffice/student_360_direct_page.dart';

/// Inbox amministrativa: nuove registrazioni da verificare.
class AdminInboxPage extends StatelessWidget {
  const AdminInboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StaffAccessGate(
      showStaffWelcomeSnack: false,
      gateTitle: 'Notifiche amministrative',
      child: const _AdminInboxBody(),
    );
  }
}

class _AdminInboxBody extends StatefulWidget {
  const _AdminInboxBody();

  @override
  State<_AdminInboxBody> createState() => _AdminInboxBodyState();
}

class _AdminInboxBodyState extends State<_AdminInboxBody> {
  List<AdminInboxEvent> _events = const [];
  Object? _error;
  bool _loading = true;

  String _formatWhen(DateTime dt) {
    final d = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await adminInboxRepository.listEvents();
      if (!mounted) return;
      setState(() {
        _events = list;
        _loading = false;
      });
      final open = list.where((e) => e.isOpen).length;
      AdminInboxBadgeNotifier.setLocal(open);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _openScheda360(AdminInboxEvent event) async {
    // Apertura: Letta, non Gestita.
    try {
      await adminInboxRepository.markRead(event.id);
    } catch (_) {
      // Continua comunque alla scheda; stato si aggiorna al ritorno.
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Student360DirectPage(studentId: event.studentId),
      ),
    );
    await _reload();
  }

  Future<void> _markHandled(AdminInboxEvent event) async {
    await adminInboxRepository.markHandled(event.id);
    await _reload();
  }

  Future<void> _reopen(AdminInboxEvent event) async {
    await adminInboxRepository.reopen(event.id);
    await _reload();
  }

  String _statusLabel(AdminInboxDisplayStatus s) {
    switch (s) {
      case AdminInboxDisplayStatus.daVerificare:
        return 'Da verificare';
      case AdminInboxDisplayStatus.letta:
        return 'Letta';
      case AdminInboxDisplayStatus.gestita:
        return 'Gestita';
    }
  }

  Color _statusColor(AdminInboxDisplayStatus s) {
    switch (s) {
      case AdminInboxDisplayStatus.daVerificare:
        return const Color(0xFFB45309);
      case AdminInboxDisplayStatus.letta:
        return AppVisual.logoBlue;
      case AdminInboxDisplayStatus.gestita:
        return AppVisual.inkMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: 'Notifiche',
        automaticallyImplyLeading: false,
        homeLogoOnPressed: () => lianaNavigateToAppHome(context),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _reload,
          child: _loading
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    Center(child: CircularProgressIndicator()),
                  ],
                )
              : _error != null
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'Impossibile caricare le notifiche.',
                      style: textTheme.titleMedium?.copyWith(
                        color: AppVisual.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Riprova. Se il problema continua, verifica i permessi staff.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppVisual.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _reload,
                        child: const Text('Riprova'),
                      ),
                    ),
                  ],
                )
              : _events.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 48),
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 48,
                      color: AppVisual.inkMuted.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Nessuna notifica',
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppVisual.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Le nuove registrazioni dall’app compariranno qui.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppVisual.inkMuted,
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  itemCount: _events.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final e = _events[index];
                    final status = e.displayStatus;
                    return Material(
                      color: AppVisual.ivory,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openScheda360(e),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      e.title,
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: AppVisual.ink,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _statusColor(
                                        status,
                                      ).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _statusLabel(status),
                                      style: textTheme.labelSmall?.copyWith(
                                        color: _statusColor(status),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                e.studentDisplayName,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppVisual.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _formatWhen(e.createdAt),
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppVisual.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => _openScheda360(e),
                                    child: const Text('Scheda 360'),
                                  ),
                                  if (status !=
                                      AdminInboxDisplayStatus.gestita)
                                    FilledButton(
                                      onPressed: () => _markHandled(e),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppVisual.logoBlue,
                                      ),
                                      child: const Text('Segna gestita'),
                                    )
                                  else
                                    TextButton(
                                      onPressed: () => _reopen(e),
                                      child: const Text('Riapri'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
