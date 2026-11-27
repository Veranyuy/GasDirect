import 'package:flutter/material.dart';

import '../../config/admin_config.dart';
import '../../data/admin_service.dart';
import '../../l10n/admin_strings.dart';
import '../../models/admin_user.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';

/// Super-admin only: grant, deactivate and remove team members.
///
/// The lock is a courtesy for delegated admins; `admin_users` RLS refuses them
/// even if they call the gateway directly.
class AdminTeamTab extends StatefulWidget {
  const AdminTeamTab({super.key});

  @override
  State<AdminTeamTab> createState() => _AdminTeamTabState();
}

class _AdminTeamTabState extends State<AdminTeamTab> {
  List<AdminUser> _admins = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (GazScope.of(context).isSuperAdmin) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    final gateway = GazScope.of(context).admin;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final admins = await gateway.fetchAdmins();
      if (!mounted) return;
      setState(() {
        _admins = admins;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: admin team load failed ($error)');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorText(Object error, AdminStrings s) {
    if (error is AdminActionException) {
      return switch (error.code) {
        'duplicate_email' => s.emailTaken,
        'protected' => s.protectedAdmin,
        'super_admin_only' => s.notAllowed,
        _ => s.saveFailed,
      };
    }
    return s.saveFailed;
  }

  Future<void> _guard(
    Future<void> Function() action, {
    required String success,
  }) async {
    final s = AdminStrings(GazScope.of(context).language);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(success);
      await _load();
    } catch (error) {
      debugPrint('GazDirect: admin team write failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(_errorText(error, s));
    }
  }

  Future<void> _grant() async {
    final s = AdminStrings(GazScope.of(context).language);
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _GrantDialog(strings: s),
    );
    if (email == null || !mounted) return;
    final gateway = GazScope.of(context).admin;
    await _guard(() => gateway.grantAdmin(email), success: s.grantSuccess);
  }

  Future<void> _toggle(AdminUser admin, bool active) async {
    final gateway = GazScope.of(context).admin;
    final s = AdminStrings(GazScope.of(context).language);
    await _guard(
      () => gateway.setAdminActive(admin.id, active),
      success: s.revokeSuccess,
    );
  }

  Future<void> _remove(AdminUser admin) async {
    final s = AdminStrings(GazScope.of(context).language);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(s.removeConfirm),
        content: Text(
          s.removeConfirmBody,
          style: AppText.label.copyWith(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB0202F),
            ),
            child: Text(s.removeAdmin),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final gateway = GazScope.of(context).admin;
    await _guard(() => gateway.removeAdmin(admin.id), success: s.revokeSuccess);
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);

    if (!state.isSuperAdmin) return _Locked(strings: s);
    if (_loading) return const AdminLoading();

    return RefreshIndicator(
      color: AppColors.flame,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          AdminSectionHeader(
            title: s.teamTitle,
            trailing: IconButton(
              key: const ValueKey('admin-grant-open'),
              onPressed: _busy ? null : _grant,
              tooltip: s.grantAdmin,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              color: AppColors.flame,
            ),
          ),
          if (_error != null)
            AdminErrorView(
              message: s.loadFailed,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else if (_admins.isEmpty)
            AdminEmptyView(message: s.noTeam, icon: Icons.group_outlined)
          else
            for (final admin in _admins)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AdminRow(
                  admin: admin,
                  strings: s,
                  isYou: admin.email == state.adminIdentity?.email,
                  busy: _busy,
                  onToggle: (value) => _toggle(admin, value),
                  onRemove: () => _remove(admin),
                ),
              ),
          const SizedBox(height: 12),
          Text(
            s.accessHint,
            style: AppText.label.copyWith(fontSize: 11.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _AdminRow extends StatelessWidget {
  const _AdminRow({
    required this.admin,
    required this.strings,
    required this.isYou,
    required this.busy,
    required this.onToggle,
    required this.onRemove,
  });

  final AdminUser admin;
  final AdminStrings strings;
  final bool isYou;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final owner = admin.email == kSuperAdminEmail;

    return AdminCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        admin.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.cardTitle.copyWith(fontSize: 13),
                      ),
                    ),
                    if (isYou) ...[
                      const SizedBox(width: 6),
                      AdminChip(
                        label: strings.you,
                        color: AppColors.flame,
                        background: AppColors.flameSoft,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AdminChip(
                      label: admin.isSuperAdmin
                          ? strings.roleSuper
                          : strings.roleAdmin,
                    ),
                    AdminChip(
                      label: admin.isActive ? strings.active : strings.revoked,
                      color: admin.isActive
                          ? AppColors.cashGreenDeep
                          : const Color(0xFFA32424),
                      background: admin.isActive
                          ? AppColors.cashGreen
                          : const Color(0xFFFDECEC),
                    ),
                    if (admin.addedBy != null)
                      Text(
                        '${strings.addedBy}: ${admin.addedBy}',
                        style: AppText.label.copyWith(fontSize: 10.5),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!owner) ...[
            Switch(
              key: ValueKey('admin-team-active-${admin.id}'),
              value: admin.isActive,
              onChanged: busy ? null : onToggle,
            ),
            IconButton(
              key: ValueKey('admin-team-remove-${admin.id}'),
              onPressed: busy ? null : onRemove,
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              color: AppColors.inkMuted,
            ),
          ],
        ],
      ),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.strings});

  final AdminStrings strings;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        AdminSectionHeader(title: strings.teamTitle),
        AdminCard(
          key: const ValueKey('admin-team-locked'),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.canvas,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  color: AppColors.inkMuted,
                  size: 22,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                strings.teamSuperOnly,
                textAlign: TextAlign.center,
                style: AppText.cardTitle,
              ),
              const SizedBox(height: 6),
              Text(
                strings.teamSuperOnlyBody,
                textAlign: TextAlign.center,
                style: AppText.label.copyWith(height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GrantDialog extends StatefulWidget {
  const _GrantDialog({required this.strings});

  final AdminStrings strings;

  @override
  State<_GrantDialog> createState() => _GrantDialogState();
}

class _GrantDialogState extends State<_GrantDialog> {
  final TextEditingController _email = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _email.text.trim().toLowerCase();
    if (!value.contains('@') || !value.contains('.')) {
      setState(() => _error = widget.strings.emailRequired);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(s.grantAdmin),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.grantAdminBody, style: AppText.label.copyWith(height: 1.45)),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('admin-grant-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              labelText: s.email,
              hintText: s.emailHint,
              errorText: _error,
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey('admin-grant-save'),
          onPressed: _submit,
          child: Text(s.grant),
        ),
      ],
    );
  }
}
