import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../screens/distributor_application_screen.dart';
import '../screens/distributor_portal_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Profile entry for the distributor programme.
///
/// Only a signed-in customer sees it (guests have no account to own a depot),
/// and it always shows the stored verdict: pending, approved with the portal,
/// rejected or suspended.
class DistributorStatusCard extends StatelessWidget {
  const DistributorStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    if (!state.isSignedIn) return const SizedBox.shrink();

    final strings = MarketStrings(state.language);
    final depot = state.myDistributor;

    if (state.distributorLoading) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            SizedBox(width: 12),
            Text('…', style: TextStyle(color: AppColors.inkMuted)),
          ],
        ),
      );
    }

    if (depot == null) {
      return Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const ValueKey('distributor-register'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  DistributorApplicationScreen(initialCity: state.city),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.flameSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    size: 18,
                    color: AppColors.flame,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.distributorApplyCta,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        strings.distributorStatusTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.inkFaint,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final (title, body, tone) = switch (depot.approvalStatus) {
      DistributorApproval.approved => (
          strings.statusApproved,
          strings.statusApprovedBody,
          const Color(0xFF0F6B39),
        ),
      DistributorApproval.rejected => (
          strings.statusRejected,
          strings.statusRejectedBody,
          const Color(0xFFB3261E),
        ),
      DistributorApproval.suspended => (
          strings.statusSuspended,
          strings.statusSuspendedBody,
          const Color(0xFF8A5A00),
        ),
      DistributorApproval.pending => (
          strings.statusPending,
          strings.statusPendingBody,
          const Color(0xFF8A5A00),
        ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.storefront_rounded, size: 18, color: tone),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      depot.businessName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      depot.locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: tone,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(title, style: AppText.cardTitle.copyWith(fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(body, style: AppText.label.copyWith(height: 1.4)),
          const SizedBox(height: 12),
          if (depot.isApproved)
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton(
                key: const ValueKey('distributor-open-portal'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DistributorPortalScreen(distributor: depot),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(strings.openPortal),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 42,
              child: OutlinedButton.icon(
                key: const ValueKey('distributor-refresh'),
                onPressed: state.refreshDistributor,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  strings.saved,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
