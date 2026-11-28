import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/distributor.dart';
import '../../models/rider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';

/// Rider verification and the dispatch roster.
///
/// Self-registered riders land here as `pending`: an admin checks the name,
/// phone, city, vehicle, plate and ID number before approving. Phone-call-only
/// riders can also be added here without an app account.
class AdminRidersTab extends StatefulWidget {
  const AdminRidersTab({super.key});

  @override
  State<AdminRidersTab> createState() => _AdminRidersTabState();
}

class _AdminRidersTabState extends State<AdminRidersTab> {
  List<Rider> _riders = const [];
  bool _loading = true;
  bool _busy = false;
  bool _started = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final gateway = GazScope.of(context).admin;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final riders = await gateway.fetchRiders();
      if (!mounted) return;
      setState(() {
        _riders = riders;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: admin riders load failed ($error)');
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

  Future<void> _setApproval(Rider rider, RiderApproval approval) async {
    final gateway = GazScope.of(context).admin;
    final s = AdminStrings(GazScope.of(context).language);
    setState(() => _busy = true);
    try {
      await gateway.setRiderApproval(rider.id, approval);
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(switch (approval) {
        RiderApproval.approved => s.riderApprovedToast,
        RiderApproval.rejected => s.riderRejectedToast,
        RiderApproval.suspended => s.riderSuspendedToast,
        RiderApproval.pending => s.saved,
      });
      await _load();
    } catch (error) {
      debugPrint('GazDirect: rider approval failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.saveFailed);
    }
  }

  Future<void> _toggleOnline(Rider rider, bool value) async {
    final gateway = GazScope.of(context).admin;
    final s = AdminStrings(GazScope.of(context).language);
    try {
      await gateway.setRiderOnline(rider.id, value);
      if (!mounted) return;
      setState(() {
        _riders = [
          for (final row in _riders)
            row.id == rider.id ? row.copyWith(isOnline: value) : row,
        ];
      });
    } catch (error) {
      debugPrint('GazDirect: rider online toggle failed ($error)');
      if (!mounted) return;
      _snack(s.saveFailed);
    }
  }

  Future<void> _addPhoneRider() async {
    final s = AdminStrings(GazScope.of(context).language);
    final draft = await showDialog<_PhoneRiderDraft>(
      context: context,
      builder: (_) => _PhoneRiderDialog(strings: s),
    );
    if (draft == null || !mounted) return;
    final gateway = GazScope.of(context).admin;
    setState(() => _busy = true);
    try {
      await gateway.saveRider(
        name: draft.name,
        phone: draft.phone,
        plate: draft.plate,
        city: draft.city,
        vehicleType: draft.vehicleType,
        isOnline: true,
        usesApp: false,
        approvalStatus: RiderApproval.approved,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.riderSaved);
      await _load();
    } catch (error) {
      debugPrint('GazDirect: phone rider save failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminStrings(GazScope.of(context).language);
    if (_loading) return const AdminLoading();

    final pending = [
      for (final rider in _riders)
        if (rider.approvalStatus == RiderApproval.pending) rider,
    ];
    final roster = [
      for (final rider in _riders)
        if (rider.approvalStatus != RiderApproval.pending) rider,
    ];

    return RefreshIndicator(
      color: AppColors.flame,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          AdminSectionHeader(title: s.ridersTitle),
          if (_error != null)
            AdminErrorView(
              message: s.loadFailed,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.pendingApplications,
                    style: AppText.cardTitle,
                  ),
                ),
                if (pending.isNotEmpty)
                  AdminChip(
                    label: '${pending.length}',
                    color: AppColors.flame,
                    background: AppColors.flameSoft,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (pending.isEmpty)
              AdminEmptyView(
                message: s.noPendingApplications,
                icon: Icons.assignment_turned_in_outlined,
              )
            else
              for (final rider in pending)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ApplicationCard(
                    rider: rider,
                    strings: s,
                    busy: _busy,
                    onApprove: () =>
                        _setApproval(rider, RiderApproval.approved),
                    onReject: () =>
                        _setApproval(rider, RiderApproval.rejected),
                  ),
                ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Text(s.riderRoster, style: AppText.cardTitle)),
                Flexible(
                  child: TextButton.icon(
                    key: const ValueKey('admin-add-phone-rider'),
                    onPressed: _busy ? null : _addPhoneRider,
                    icon: const Icon(Icons.add_call, size: 16),
                    label: Text(
                      s.addPhoneRider,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.flame,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            if (roster.isEmpty)
              AdminEmptyView(
                message: s.noRiders,
                icon: Icons.two_wheeler_outlined,
              )
            else
              for (final rider in roster)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RosterCard(
                    rider: rider,
                    strings: s,
                    busy: _busy,
                    onOnlineChanged: (value) => _toggleOnline(rider, value),
                    onSuspend: () =>
                        _setApproval(rider, RiderApproval.suspended),
                    onReinstate: () =>
                        _setApproval(rider, RiderApproval.approved),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.rider,
    required this.strings,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final Rider rider;
  final AdminStrings strings;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      key: ValueKey('admin-rider-application-${rider.id}'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(rider.name, style: AppText.cardTitle),
              ),
              AdminChip(
                label: strings.riderPendingShort,
                color: AppColors.flame,
                background: AppColors.flameSoft,
              ),
            ],
          ),
          const SizedBox(height: 6),
          _Detail(label: strings.riderPhone, value: rider.phone),
          _Detail(
            label: strings.riderVehicle,
            value: rider.isTricycle
                ? strings.riderTricycle
                : strings.riderMotorbike,
            suffix: '${rider.city} · ${rider.plateNumber}',
          ),
          _Detail(label: strings.riderIdNumber, value: rider.idNumber ?? '—'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('admin-reject-${rider.id}'),
                  onPressed: busy ? null : onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFA32424),
                    side: const BorderSide(color: Color(0xFFF2D4D4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(strings.reject),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: ValueKey('admin-approve-${rider.id}'),
                  onPressed: busy ? null : onApprove,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(strings.approve),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RosterCard extends StatelessWidget {
  const _RosterCard({
    required this.rider,
    required this.strings,
    required this.busy,
    required this.onOnlineChanged,
    required this.onSuspend,
    required this.onReinstate,
  });

  final Rider rider;
  final AdminStrings strings;
  final bool busy;
  final ValueChanged<bool> onOnlineChanged;
  final VoidCallback onSuspend;
  final VoidCallback onReinstate;

  @override
  Widget build(BuildContext context) {
    final approved = rider.isApproved;

    return AdminCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.flameSoft,
            child: Text(
              rider.initials,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.flame,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(rider.name, style: AppText.cardTitle),
                    AdminChip(
                      label: switch (rider.approvalStatus) {
                        RiderApproval.approved => strings.riderApprovedShort,
                        RiderApproval.rejected => strings.riderRejectedShort,
                        RiderApproval.suspended => strings.riderSuspendedShort,
                        RiderApproval.pending => strings.riderPendingShort,
                      },
                      color: approved ? AppColors.cashGreenDeep : AppColors.inkMuted,
                      background: approved
                          ? AppColors.cashGreen
                          : AppColors.canvas,
                    ),
                  ],
                ),
                Text(
                  '${rider.plateNumber} · ${rider.phone}',
                  style: AppText.label.copyWith(fontSize: 11),
                ),
                Text(
                  '${rider.city} · '
                  '${rider.isTricycle ? strings.riderTricycle : strings.riderMotorbike}'
                  ' · ${rider.usesApp ? strings.riderUsesAppShort : strings.riderPhoneOnlyShort}',
                  style: AppText.label.copyWith(fontSize: 11),
                ),
                Text(
                  rider.isOnline ? strings.online : strings.offlineRider,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
                if (!approved)
                  TextButton(
                    key: ValueKey('admin-rider-approve-${rider.id}'),
                    onPressed: busy ? null : onReinstate,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      foregroundColor: AppColors.cashGreenDeep,
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(strings.reinstate),
                  ),
              ],
            ),
          ),
          if (approved)
            Switch(
              key: ValueKey('admin-rider-online-${rider.id}'),
              value: rider.isOnline,
              onChanged: busy ? null : onOnlineChanged,
            ),
          if (approved)
            IconButton(
              key: ValueKey('admin-rider-suspend-${rider.id}'),
              onPressed: busy ? null : onSuspend,
              tooltip: strings.suspend,
              icon: const Icon(Icons.pause_circle_outline_rounded, size: 19),
              color: AppColors.inkMuted,
            ),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value, this.suffix});

  final String label;
  final String value;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final extra = suffix;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: AppText.label.copyWith(fontSize: 11)),
          ),
          Expanded(
            child: Text(
              extra == null ? value : '$value · $extra',
              style: AppText.label.copyWith(
                fontSize: 11.5,
                color: AppColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneRiderDraft {
  const _PhoneRiderDraft({
    required this.name,
    required this.phone,
    required this.plate,
    required this.city,
    required this.vehicleType,
  });

  final String name;
  final String phone;
  final String plate;
  final String city;
  final String vehicleType;
}

class _PhoneRiderDialog extends StatefulWidget {
  const _PhoneRiderDialog({required this.strings});

  final AdminStrings strings;

  @override
  State<_PhoneRiderDialog> createState() => _PhoneRiderDialogState();
}

class _PhoneRiderDialogState extends State<_PhoneRiderDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _plate = TextEditingController();
  String _city = 'Buea';
  String _vehicleType = 'motorbike';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _plate.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        _plate.text.trim().isEmpty) {
      setState(() => _error = widget.strings.riderRequired);
      return;
    }
    Navigator.of(context).pop(
      _PhoneRiderDraft(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        plate: _plate.text.trim().toUpperCase(),
        city: _city,
        vehicleType: _vehicleType,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(s.addPhoneRider),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.addPhoneRiderBody, style: AppText.label),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('admin-phone-rider-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: s.riderName,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-phone-rider-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: s.riderPhone,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-phone-rider-plate'),
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: s.riderPlate,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _city,
              decoration: InputDecoration(labelText: s.riderCity, isDense: true),
              items: [
                for (final city in kCameroonCities)
                  DropdownMenuItem(value: city, child: Text(city)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _city = value);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _vehicleType,
              decoration: InputDecoration(
                labelText: s.riderVehicle,
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: 'motorbike',
                  child: Text(s.riderMotorbike),
                ),
                DropdownMenuItem(
                  value: 'tricycle',
                  child: Text(s.riderTricycle),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _vehicleType = value);
              },
            ),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFA32424),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey('admin-phone-rider-save'),
          onPressed: _save,
          child: Text(s.save),
        ),
      ],
    );
  }
}
