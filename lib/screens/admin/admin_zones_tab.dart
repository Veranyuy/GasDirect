import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/delivery_zone.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';

/// Delivery fees for Buea & Limbe. The rider roster and its approvals live in
/// the Riders tab.
class AdminZonesTab extends StatefulWidget {
  const AdminZonesTab({super.key});

  @override
  State<AdminZonesTab> createState() => _AdminZonesTabState();
}

class _AdminZonesTabState extends State<AdminZonesTab> {
  List<DeliveryZone> _zones = const [];
  bool _loading = true;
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
      final zones = await gateway.fetchZones();
      if (!mounted) return;
      setState(() {
        _zones = zones;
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
          ],
        ],
      ),
    );
  }
}
