import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../l10n/gaz_strings.dart';
import '../../models/order.dart';
import '../../models/rider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/admin/admin_ui.dart';

/// Live Buea & Limbe queue. Refreshes itself every 20 seconds; every action is
/// a database write whose result replaces the card on screen.
class AdminOrdersTab extends StatefulWidget {
  const AdminOrdersTab({super.key});

  @override
  State<AdminOrdersTab> createState() => _AdminOrdersTabState();
}

class _AdminOrdersTabState extends State<AdminOrdersTab> {
  List<Order> _orders = const [];
  List<Rider> _riders = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String _city = 'all';
  String _status = 'active';
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final gateway = GazScope.of(context).admin;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final orders = await gateway.fetchOrders();
      final riders = await gateway.fetchRiders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _riders = riders;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      debugPrint('GazDirect: admin orders load failed ($error)');
      if (silent) return;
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

  void _merge(Order order) {
    final next = List.of(_orders);
    final index = next.indexWhere((row) => row.id == order.id);
    if (index >= 0) {
      next[index] = order;
    } else {
      next.insert(0, order);
    }
    _orders = next;
  }

  Future<void> _apply(Future<Order> Function() action) async {
    if (_busy) return;
    final s = AdminStrings(GazScope.of(context).language);
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() {
        _merge(updated);
        _busy = false;
      });
      _snack(s.orderUpdated);
    } catch (error) {
      debugPrint('GazDirect: admin order action failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.updateFailed);
    }
  }

  Future<void> _assignRider(Order order) async {
    final s = AdminStrings(GazScope.of(context).language);
    if (_riders.isEmpty) {
      _snack(s.noRiders);
      return;
    }
    final chosen = await showModalBottomSheet<Rider>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(s.chooseRider, style: AppText.sectionTitle),
            ),
            for (final rider in _riders)
              ListTile(
                leading: CircleAvatar(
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
                title: Text(
                  rider.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${rider.bikePlate} · ${rider.phone}',
                  style: AppText.label,
                ),
                onTap: () => Navigator.of(sheetContext).pop(rider),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final gateway = GazScope.of(context).admin;
    await _apply(() => gateway.assignRider(order, chosen));
  }

  Future<void> _cancel(Order order) async {
    final s = AdminStrings(GazScope.of(context).language);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(s.cancelConfirmTitle),
        content: Text(s.cancelConfirmBody, style: AppText.label.copyWith(height: 1.45)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.keepOrder),
          ),
          FilledButton(
            key: const ValueKey('admin-cancel-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB0202F)),
            child: Text(s.cancelOrder),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final gateway = GazScope.of(context).admin;
    await _apply(() => gateway.cancelOrder(order));
  }

  Future<void> _simulateGps(Order order) async {
    final s = AdminStrings(GazScope.of(context).language);
    final rider = order.rider;
    if (rider == null) {
      _snack(s.assignRiderFirst);
      return;
    }
    final gateway = GazScope.of(context).admin;
    setState(() => _busy = true);
    try {
      await gateway.moveRider(
        rider,
        latitude: rider.latitude + (order.latitude - rider.latitude) * 0.28,
        longitude: rider.longitude + (order.longitude - rider.longitude) * 0.28,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.riderMoved);
      await _load(silent: true);
    } catch (error) {
      debugPrint('GazDirect: rider simulation failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(s.updateFailed);
    }
  }

  List<Order> get _visible => _orders.where((order) {
        if (_city != 'all' && order.city.toLowerCase() != _city) return false;
        return switch (_status) {
          'active' => order.status.isActive,
          'confirm' => order.needsConfirmation,
          'delivered' => order.status == OrderStatus.delivered,
          'cancelled' => order.status == OrderStatus.cancelled,
          _ => true,
        };
      }).toList();

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);
    final t = GazStrings(state.language);

    if (_loading) return const AdminLoading();

    final visible = _visible;

    return RefreshIndicator(
      color: AppColors.flame,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          AdminSectionHeader(
            title: s.ordersTitle,
            trailing: AdminChip(
              label: '${visible.length}',
              color: AppColors.flame,
              background: AppColors.flameSoft,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final entry in [
                ('all', s.allCities),
                ('buea', s.buea),
                ('limbe', s.limbe),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _city == entry.$1,
                  onSelected: (_) => setState(() => _city = entry.$1),
                  visualDensity: VisualDensity.compact,
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _city == entry.$1 ? AppColors.white : AppColors.ink,
                  ),
                  selectedColor: AppColors.ink,
                  backgroundColor: AppColors.white,
                  side: const BorderSide(color: AppColors.line),
                ),
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.line),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _status,
                    isDense: true,
                    icon: const Icon(Icons.expand_more_rounded, size: 18),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                    onChanged: (value) {
                      if (value != null) setState(() => _status = value);
                    },
                    items: [
                      DropdownMenuItem(value: 'active', child: Text(s.filterActive)),
                      DropdownMenuItem(
                          value: 'confirm', child: Text(s.filterNeedsConfirm)),
                      DropdownMenuItem(value: 'all', child: Text(s.filterAll)),
                      DropdownMenuItem(
                          value: 'delivered', child: Text(s.filterDelivered)),
                      DropdownMenuItem(
                          value: 'cancelled', child: Text(s.filterCancelled)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_error != null)
            AdminErrorView(
              message: s.loadFailed,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else if (visible.isEmpty)
            AdminEmptyView(
              message: s.noOrders,
              icon: Icons.receipt_long_outlined,
            )
          else
            for (final order in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _OrderCard(
                  order: order,
                  strings: s,
                  statusLabel: t.stepLabel(order.status),
                  busy: _busy,
                  onConfirm: () {
                    final gateway = state.admin;
                    _apply(() => gateway.confirmOrder(order));
                  },
                  onAssign: () => _assignRider(order),
                  onAdvance: () {
                    final gateway = state.admin;
                    _apply(() => gateway.advanceOrder(order));
                  },
                  onCancel: () => _cancel(order),
                  onGps: () => _simulateGps(order),
                ),
              ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.strings,
    required this.statusLabel,
    required this.busy,
    required this.onConfirm,
    required this.onAssign,
    required this.onAdvance,
    required this.onCancel,
    required this.onGps,
  });

  final Order order;
  final AdminStrings strings;
  final String statusLabel;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onAssign;
  final VoidCallback onAdvance;
  final VoidCallback onCancel;
  final VoidCallback onGps;

  @override
  Widget build(BuildContext context) {
    final next = order.status.next;
    final rider = order.rider;

    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                order.code,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 8),
              if (order.city.isNotEmpty)
                AdminChip(label: order.city.toUpperCase()),
              const Spacer(),
              AdminChip(
                label: statusLabel,
                color: order.status == OrderStatus.cancelled
                    ? const Color(0xFFA32424)
                    : order.status.isActive
                        ? AppColors.flame
                        : AppColors.cashGreenDeep,
                background: order.status == OrderStatus.cancelled
                    ? const Color(0xFFFDECEC)
                    : order.status.isActive
                        ? AppColors.flameSoft
                        : AppColors.cashGreen,
              ),
            ],
          ),
          if (order.needsConfirmation) ...[
            const SizedBox(height: 8),
            AdminChip(
              label: strings.needsConfirm,
              color: const Color(0xFF6B4600),
              background: const Color(0xFFFFF4D6),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            order.hasGas
                ? '${order.brand} (${order.sizeKg.toStringAsFixed(1)} KG) ×${order.quantity}'
                : strings.extras,
            style: AppText.cardTitle,
          ),
          if (order.accessories.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              order.accessories
                  .map((line) =>
                      '${strings.isFrench ? line.nameFr : line.nameEn} ×${line.quantity}')
                  .join(', '),
              style: AppText.label.copyWith(height: 1.35),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 10),
          _InfoRow(
            icon: Icons.phone_outlined,
            label: strings.customerPhone,
            value: order.customerPhone.isEmpty ? '—' : order.customerPhone,
          ),
          const SizedBox(height: 6),
          _InfoRow(
            icon: Icons.place_outlined,
            label: strings.landmark,
            value: order.landmark,
          ),
          if (rider != null) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.two_wheeler_outlined,
              label: strings.assignRider,
              value: '${rider.name} · ${rider.bikePlate}',
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(strings.total, style: AppText.label),
              const SizedBox(width: 8),
              Text(
                fcfa(order.totalFcfa),
                style: AppText.price.copyWith(fontSize: 16),
              ),
              const Spacer(),
              if (order.paymentMethod.isMobileMoney)
                AdminChip(
                  label: order.paymentMethod.id == 'mtn_momo'
                      ? 'MTN MoMo'
                      : 'Orange Money',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (order.needsConfirmation)
                FilledButton(
                  key: ValueKey('admin-confirm-${order.id}'),
                  onPressed: busy ? null : onConfirm,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(strings.confirmOrder),
                ),
              if (order.status.isActive)
                OutlinedButton.icon(
                  key: ValueKey('admin-assign-${order.id}'),
                  onPressed: busy ? null : onAssign,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 15),
                  label: Text(strings.assignRider),
                  style: _outlined,
                ),
              if (order.status.isActive && next != null)
                OutlinedButton(
                  key: ValueKey('admin-advance-${order.id}'),
                  onPressed: busy ? null : onAdvance,
                  style: _outlined,
                  child: Text('${strings.advanceStatus} →'),
                ),
              if (order.status.isActive && rider != null)
                OutlinedButton.icon(
                  key: ValueKey('admin-gps-${order.id}'),
                  onPressed: busy ? null : onGps,
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: Text(strings.simulateGps),
                  style: _outlined,
                ),
              if (order.status.isActive)
                TextButton(
                  key: ValueKey('admin-cancel-${order.id}'),
                  onPressed: busy ? null : onCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFB0202F),
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(strings.cancelOrder),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static final ButtonStyle _outlined = OutlinedButton.styleFrom(
    foregroundColor: AppColors.ink,
    minimumSize: const Size(0, 38),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    side: const BorderSide(color: AppColors.line),
    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.inkFaint),
        const SizedBox(width: 8),
        SizedBox(
          width: 92,
          child: Text(label, style: AppText.label.copyWith(fontSize: 11.5)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}
