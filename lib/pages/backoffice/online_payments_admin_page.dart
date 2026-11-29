import 'package:flutter/material.dart';

import '../../theme/app_visual_tokens.dart';
import '../../widgets/backoffice/backoffice_ui_tokens.dart';

/// Modulo Pagamenti online — shell UI iniziale (P2), separato da Contabilità.
class OnlinePaymentsAdminPage extends StatelessWidget {
  const OnlinePaymentsAdminPage({super.key, this.embedded = false});

  final bool embedded;

  static const List<_FutureSection> _futureSections = [
    _FutureSection(
      title: 'Ordini online',
      description:
          'Elenco ordini, stati checkout e collegamento facoltativo allievo.',
      icon: Icons.receipt_long_outlined,
    ),
    _FutureSection(
      title: 'Videocorsi / Extra',
      description:
          'Fulfillment accessi video dopo pagamento, senza toccare Contabilità.',
      icon: Icons.video_library_outlined,
    ),
    _FutureSection(
      title: 'Privatisti',
      description:
          'Ordini di clienti esterni senza creare record in anagrafica allievi.',
      icon: Icons.groups_outlined,
    ),
    _FutureSection(
      title: 'Regali / omaggi',
      description: 'Sblocco manuale tracciato come regalo o omaggio.',
      icon: Icons.redeem_outlined,
    ),
    _FutureSection(
      title: 'Provider di pagamento',
      description: 'Stripe, PayPal, Revolut e link pagamento manuale.',
      icon: Icons.account_balance_wallet_outlined,
      providers: ['Stripe', 'PayPal', 'Revolut', 'Link manuale'],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ColoredBox(
      color: AppVisual.canvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!embedded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Pagamenti online',
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: BackofficeUiTokens.text,
                      ),
                    ),
                  ),
                Text(
                  'Riepilogo',
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: BackofficeUiTokens.text,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 10),
                const _NoLiveDataBanner(),
                const SizedBox(height: 24),
                Text(
                  'Sezioni future',
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: BackofficeUiTokens.text,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 10),
                ..._futureSections.map(
                  (section) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _FutureSectionCard(section: section),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NoLiveDataBanner extends StatelessWidget {
  const _NoLiveDataBanner();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppVisual.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppVisual.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 22,
              color: AppVisual.logoBlue.withValues(alpha: 0.85),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Nessun dato disponibile. I contatori di riepilogo saranno '
                'attivi quando la lettura ordini dal database sarà collegata.',
                style: textTheme.bodyMedium?.copyWith(
                  color: BackofficeUiTokens.textMuted,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FutureSection {
  const _FutureSection({
    required this.title,
    required this.description,
    required this.icon,
    this.providers,
  });

  final String title;
  final String description;
  final IconData icon;
  final List<String>? providers;
}

class _FutureSectionCard extends StatelessWidget {
  const _FutureSectionCard({required this.section});

  final _FutureSection section;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BackofficeUiTokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppVisual.brandAzure.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    section.icon,
                    size: 22,
                    color: AppVisual.logoBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              section.title,
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: BackofficeUiTokens.text,
                              ),
                            ),
                          ),
                          const _ComingSoonBadge(),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        section.description,
                        style: textTheme.bodySmall?.copyWith(
                          color: BackofficeUiTokens.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (section.providers != null && section.providers!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: section.providers!
                    .map(
                      (label) => Chip(
                        label: Text(label),
                        labelStyle: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        visualDensity: VisualDensity.compact,
                        side: const BorderSide(color: AppVisual.border),
                        backgroundColor: AppVisual.chipFill,
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComingSoonBadge extends StatelessWidget {
  const _ComingSoonBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppVisual.warmBeige.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppVisual.warmBeige.withValues(alpha: 0.55)),
      ),
      child: Text(
        'In arrivo',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppVisual.logoBlueDeep,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
