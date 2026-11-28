import 'package:flutter/material.dart';

import '../models/rider.dart';
import '../screens/auth_screen.dart';
import '../screens/rider_application_screen.dart';
import '../screens/rider_workspace_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Profile entry point for the rider programme.
///
/// Guests are told to get an account first, a signed-in customer without a
/// rider row gets the application form, and an existing application shows its
/// verdict. Only an approved rider is offered the workspace, and the database
/// enforces the same rule on every read and write.
class RiderStatusCard extends StatelessWidget {
  const RiderStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final rider = state.myRider;

    if (!state.isSignedIn) {
      return _Shell(
        key: const ValueKey('rider-card-guest'),
        icon: Icons.two_wheeler_outlined,
        title: t.riderApplyTitle,
        body: t.riderGuestPrompt,
        action: OutlinedButton(
          key: const ValueKey('rider-sign-in'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
          ),
          style: _outlined,
          child: Text(t.riderSignInAction),
        ),
      );
    }

    if (rider == null) {
      return _Shell(
        key: const ValueKey('rider-card-apply'),
        icon: Icons.two_wheeler_outlined,
        title: t.riderApplyTitle,
        body: t.riderApplyBody,
        action: FilledButton(
          key: const ValueKey('rider-apply'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const RiderApplicationScreen(),
            ),
          ),
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(t.riderApplyAction),
        ),
      );
    }

    final approval = rider.approvalStatus;
    // An approved rider without the app is dispatched by phone, so they get no
    // workspace; the badge tells them where their jobs will arrive.
    final worksInApp = approval.isApproved && rider.usesApp;
    final (badge, body) = switch (approval) {
      RiderApproval.pending => (t.riderStatusPending, t.riderStatusPendingBody),
      RiderApproval.approved => (
          t.riderStatusApproved,
          worksInApp ? t.riderStatusApprovedBody : t.riderStatusPhoneOnlyBody,
        ),
      RiderApproval.rejected => (
          t.riderStatusRejected,
          t.riderStatusRejectedBody,
        ),
      RiderApproval.suspended => (
          t.riderStatusSuspended,
          t.riderStatusSuspendedBody,
        ),
    };

    return _Shell(
      key: const ValueKey('rider-card-status'),
      icon: approval.isApproved
          ? Icons.verified_rounded
          : approval == RiderApproval.pending
              ? Icons.hourglass_top_rounded
              : Icons.report_gmailerrorred_rounded,
      title: t.riderApplyTitle,
      body: body,
      badge: _RiderBadge(label: badge, approval: approval),
      detail: '${rider.plateNumber} · ${rider.city} · '
          '${rider.usesApp ? t.riderUsesAppLabel : t.riderPhoneOnlyLabel}',
      action: worksInApp
          ? FilledButton(
              key: const ValueKey('rider-open-workspace'),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RiderWorkspaceScreen(),
                  ),
                );
                if (context.mounted) {
                  await GazScope.of(context).loadRiderProfile();
                }
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
              child: Text(t.riderOpenWorkspace),
            )
          : null,
    );
  }

  static final ButtonStyle _outlined = OutlinedButton.styleFrom(
    foregroundColor: AppColors.ink,
    side: const BorderSide(color: AppColors.line),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );
}

/// White card with an icon, a title and one action, matching the profile rows.
class _Shell extends StatelessWidget {
  const _Shell({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.badge,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? badge;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final detailText = detail;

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
                decoration: const BoxDecoration(
                  color: AppColors.flameSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: AppColors.flame),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(height: 5),
                      Align(alignment: Alignment.centerLeft, child: badge),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(body, style: AppText.label.copyWith(height: 1.4)),
          if (detailText != null) ...[
            const SizedBox(height: 6),
            Text(
              detailText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.label.copyWith(fontSize: 11),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, height: 44, child: action),
          ],
        ],
      ),
    );
  }
}

class _RiderBadge extends StatelessWidget {
  const _RiderBadge({required this.label, required this.approval});

  final String label;
  final RiderApproval approval;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (approval) {
      RiderApproval.approved => (AppColors.cashGreen, AppColors.cashGreenDeep),
      RiderApproval.pending => (AppColors.flameSoft, AppColors.flame),
      RiderApproval.rejected => (
          const Color(0xFFFDECEC),
          const Color(0xFFA32424),
        ),
      RiderApproval.suspended => (AppColors.canvas, AppColors.inkMuted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: foreground,
        ),
      ),
    );
  }
}
