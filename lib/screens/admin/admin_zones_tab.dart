import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/delivery_zone.dart';
import '../../models/rider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';

/// Delivery fees for Buea & Limbe, and the rider roster.
class AdminZonesTab extends StatefulWidget {
  const AdminZonesTab({super.key});

  @override
  State<AdminZonesTab> createState() => _AdminZonesTabState();
}

class _AdminZonesTabState extends State<AdminZonesTab> {
  List<DeliveryZone> _zones = const [];
  List<Rider> _riders = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _started = false;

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
      final zones = await gateway.fetchZones();
      final riders = await gateway.fetchRiders();
      if (!mounted) return;
      setState(() {
        _zones = zones;
        _riders = riders;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: admin zones load failed ($error)');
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

  Future<void> _saveFee(DeliveryZone zone, int fee) async {
    final gateway = GazScope.of(context).admin;
    final s = AdminStrings(GazScope.of(context).language);
    try {
      await gateway.updateZoneFee(zone.id, fee);
      if (!mounted) return;
      setState(() {
        _zones = [
          for (final row in _zones)
            row.id == zone.id ? row.copyWith(feeFcfa: fee) : row,
        ];
      });
      _snack(s.saved);
    } catch (error) {
      debugPrint('GazDirect: zone fee failed ($error)');
      if (!mounted) return;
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

  Future<void> _edit([Rider? rider]) async {
    final s = AdminStrings(GazScope.of(context).language);
    final draft = await showDialog<_RiderDraft>(
      context: context,
      builder: (_) => _RiderDialog(rider: rider, strings: s),
    );
    if (draft == null || !mounted) return;
    final gateway = GazScope.of(context).admin;
    setState(() => _busy = true);
    try {
      await gateway.saveRider(
        id: rider?.id,
        name: draft.name,
        phone: draft.phone,
        plate: draft.plate,
        city: draft.city,
        isOnline: draft.isOnline,
        usesApp: draft.usesApp,
        latitude: rider?.latitude ?? 4.152,
        longitude: rider?.longitude ?? 9.296,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.riderSaved);
      await _load();
    } catch (error) {
      debugPrint('GazDirect: rider save failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminStrings(GazScope.of(context).language);
    if (_loading) return const AdminLoading();

    return RefreshIndicator(
      color: AppColors.flame,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          AdminSectionHeader(title: s.zonesTitle),
          if (_error != null)
            AdminErrorView(
              message: s.loadFailed,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else ...[
            Text(s.zonesSection, style: AppText.cardTitle),
            const SizedBox(height: 8),
            for (final zone in _zones)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AdminCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          zone.name,
                          style: AppText.cardTitle.copyWith(fontSize: 13),
                        ),
                      ),
                      AdminNumberField(
                        fieldKey: ValueKey('admin-zone-fee-${zone.id}'),
                        value: zone.feeFcfa,
                        label: s.deliveryFee,
                        minValue: 0,
                        width: 130,
                        onSaved: (value) => _saveFee(zone, value),
                        invalidMessage: s.invalidPrice,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Text(s.ridersSection, style: AppText.cardTitle)),
                TextButton.icon(
                  key: const ValueKey('admin-add-rider'),
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(s.addRider),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.flame,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            if (_riders.isEmpty)
              AdminEmptyView(
                message: s.noRiders,
                icon: Icons.two_wheeler_outlined,
              )
            else
              for (final rider in _riders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AdminCard(
                    padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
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
                              Text(rider.name, style: AppText.cardTitle),
                              Text(
                                '${rider.bikePlate} · ${rider.phone}',
                                style: AppText.label.copyWith(fontSize: 11),
                              ),
                              Text(
                                '${rider.city} · '
                                '${rider.usesApp ? s.riderUsesAppShort : s.riderPhoneOnlyShort}',
                                style: AppText.label.copyWith(fontSize: 11),
                              ),
                              Text(
                                rider.isOnline ? s.online : s.offlineRider,
                                style: AppText.label.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          key: ValueKey('admin-rider-online-${rider.id}'),
                          value: rider.isOnline,
                          onChanged: _busy
                              ? null
                              : (value) => _toggleOnline(rider, value),
                        ),
                        IconButton(
                          key: ValueKey('admin-rider-edit-${rider.id}'),
                          onPressed: _busy ? null : () => _edit(rider),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          color: AppColors.inkMuted,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _RiderDraft {
  const _RiderDraft({
    required this.name,
    required this.phone,
    required this.plate,
    required this.city,
    required this.isOnline,
    required this.usesApp,
  });

  final String name;
  final String phone;
  final String plate;
  final String city;
  final bool isOnline;
  final bool usesApp;
}

class _RiderDialog extends StatefulWidget {
  const _RiderDialog({this.rider, required this.strings});

  final Rider? rider;
  final AdminStrings strings;

  @override
  State<_RiderDialog> createState() => _RiderDialogState();
}

class _RiderDialogState extends State<_RiderDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.rider?.name ?? '');
  late final TextEditingController _phone =
      TextEditingController(text: widget.rider?.phone ?? '');
  late final TextEditingController _plate =
      TextEditingController(text: widget.rider?.bikePlate ?? '');
  late String _city = widget.rider?.city ?? 'Buea';
  late bool _online = widget.rider?.isOnline ?? false;
  late bool _usesApp = widget.rider?.usesApp ?? true;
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
      _RiderDraft(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        plate: _plate.text.trim(),
        city: _city,
        isOnline: _online,
        usesApp: _usesApp,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(widget.rider == null ? s.addRider : s.editRider),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('admin-rider-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: s.riderName, isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-rider-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: s.riderPhone, isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-rider-plate'),
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: s.riderPlate, isDense: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _city,
              decoration: InputDecoration(labelText: s.riderCity, isDense: true),
              items: [
                DropdownMenuItem(value: 'Buea', child: Text(s.buea)),
                DropdownMenuItem(value: 'Limbe', child: Text(s.limbe)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _city = value);
              },
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              key: const ValueKey('admin-rider-uses-app'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                _usesApp ? s.riderUsesApp : s.riderPhoneOnly,
                style: AppText.label.copyWith(color: AppColors.ink),
              ),
              subtitle: Text(
                _usesApp ? s.riderUsesAppHint : s.riderPhoneOnlyHint,
                style: AppText.label.copyWith(fontSize: 11),
              ),
              isThreeLine: true,
              value: _usesApp,
              onChanged: (value) => setState(() => _usesApp = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.online, style: AppText.label),
              value: _online,
              onChanged: (value) => setState(() => _online = value),
            ),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFA32424)),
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
          key: const ValueKey('admin-rider-save'),
          onPressed: _save,
          child: Text(s.save),
        ),
      ],
    );
  }
}
