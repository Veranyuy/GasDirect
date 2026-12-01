import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/market_strings.dart';
import '../../models/distributor.dart';
import '../../models/order.dart';
import '../../models/order_alert.dart';
import '../../models/rider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/depot_decline_sheet.dart';
import '../../widgets/market_ui.dart';

/// Live orders for the depot: assign one of its riders and move the delivery
/// forward, exactly like the ops console but scoped to this distributor.
class PortalOrdersTab extends StatefulWidget {
  const PortalOrdersTab({super.key, required this.depot});

  final Distributor depot;

  @override
  State<PortalOrdersTab> createState() => _PortalOrdersTabState();
}

class _PortalOrdersTabState extends State<PortalOrdersTab> {
  List<Order> _orders = const [];
  List<Rider> _riders = const [];
  bool _loading = true;
  bool _failed = false;
  String? _busyOrderId;
  StreamSubscription<OrderAlert>? _alerts;
  AppState? _alertsState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = GazScope.of(context);
    if (identical(_alertsState, state)) return;
    _alerts?.cancel();
    _alertsState = state;
    // New orders and cancellations arrive while the tab is open; the reload
    // then shows the row the alert is about.
    _alerts = state.orderAlerts
        .where((alert) => alert.audience == OrderAudience.depot)
        .listen((alert) {
      if (!mounted) return;
      _toast(state.t.orderAlertText(alert));
      _load();
    });
  }

  @override
  void dispose() {
    _alerts?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final state = GazScope.of(context);
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final api = state.distributorApi;
      final orders = await api.orders(widget.depot.id);
      final riders = await api.riders(widget.depot.id);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _riders = riders;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _assign(Order order) async {
    final strings = MarketStrings(GazScope.of(context).language);
    final approved = [
      for (final rider in _riders)
        if (rider.isApproved) rider,
    ];
    if (approved.isEmpty) {
      _toast(strings.noRidersToAssign);
      return;
    }
    final picked = await showModalBottomSheet<Rider>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(strings.assignRider, style: AppText.sectionTitle),
            const SizedBox(height: 8),
            for (final rider in approved)
              ListTile(
                key: ValueKey('assign-rider-${rider.id}'),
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
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                subtitle: Text(
                  '${rider.plateNumber} · '
                  '${rider.usesApp ? strings.riderUsesApp : strings.riderPhoneOnly}',
                  style: AppText.label.copyWith(fontSize: 11),
                ),
                onTap: () => Navigator.of(sheetContext).pop(rider),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;

    setState(() => _busyOrderId = order.id);
    try {
      await GazScope.of(context)
          .distributorApi
          .assignRider(order, picked);
      _toast(strings.assigned);
      await _load();
    } catch (_) {
      _toast(strings.assignmentFailed);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  /// Answers an incoming order: acceptance moves it to `confirmed`, which is
  /// what the customer reads as "accepted by the depot".
  Future<void> _accept(Order order) async {
    final strings = MarketStrings(GazScope.of(context).language);
    setState(() => _busyOrderId = order.id);
    try {
      await GazScope.of(context).distributorApi.acceptOrder(order);
      _toast(strings.orderAccepted);
      await _load();
    } catch (_) {
      _toast(strings.acceptFailed);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  /// Turns the order down with a reason the customer will read; the order is
  /// cancelled and its reserved extras go back on the shelf.
  Future<void> _decline(Order order) async {
    final strings = MarketStrings(GazScope.of(context).language);
    final choice = await showDepotDeclineSheet(context);
    if (choice == null || !mounted) return;
    setState(() => _busyOrderId = order.id);
    try {
      await GazScope.of(context).distributorApi.declineOrder(
            order,
            reason: choice.reason,
            note: choice.note,
          );
      _toast(strings.orderDeclined);
      await _load();
    } catch (_) {
      _toast(strings.declineFailed);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  Future<void> _advance(Order order) async {
    final strings = MarketStrings(GazScope.of(context).language);
    setState(() => _busyOrderId = order.id);
    try {
      final api = GazScope.of(context).distributorApi;
      final next = order.status.next;
      if (next == OrderStatus.delivered) {
        await api.completeOrder(order);
      } else {
        await api.advanceOrder(order);
      }
      _toast(strings.orderAdvanced);
      await _load();
    } catch (_) {
      _toast(strings.orderFailed);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    if (_loading) return const MarketLoading();
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                strings.orderFailed,
                textAlign: TextAlign.center,
                style: AppText.label,
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _load, child: Text(strings.save)),
            ],
          ),
        ),
      );
    }

    final active = [
      for (final order in _orders)
        if (order.status.isActive) order,
    ];
    final past = [
      for (final order in _orders)
        if (!order.status.isActive) order,
    ];

    if (_orders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MarketCard(
            child: MarketEmpty(
              icon: Icons.receipt_long_outlined,
              message: strings.noPortalOrders,
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          MarketSectionTitle(
            title: strings.liveOrders,
            trailing: MarketChip(label: '${active.length}'),
          ),
          for (final order in active)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _OrderCard(
                order: order,
                strings: strings,
                busy: _busyOrderId == order.id,
                onAccept: order.awaitingDepot ? () => _accept(order) : null,
                onDecline: order.awaitingDepot ? () => _decline(order) : null,
                onAssign: () => _assign(order),
                // An unanswered order advances by Accept, never by skipping
                // the customer's answer.
                onAdvance: order.awaitingDepot ? null : () => _advance(order),
              ),
            ),
          if (past.isNotEmpty) ...[
            const SizedBox(height: 12),
            MarketSectionTitle(title: strings.pastOrders),
            for (final order in past.take(10))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _OrderCard(
                  order: order,
                  strings: strings,
                  busy: false,
                  onAccept: null,
                  onDecline: null,
                  onAssign: null,
                  onAdvance: null,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.strings,
    required this.busy,
    required this.onAssign,
    required this.onAdvance,
    this.onAccept,
    this.onDecline,
  });

  final Order order;
  final MarketStrings strings;
  final bool busy;
  final VoidCallback? onAssign;
  final VoidCallback? onAdvance;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final next = order.status.next;

    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.code,
                  style: AppText.cardTitle.copyWith(fontSize: 13),
                ),
              ),
              MarketChip(
                label: order.awaitingDepot
                    ? strings.awaitingYourAnswer
                    : t.stepLabel(order.status),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            order.hasGas
                ? '${order.brand} ${order.sizeKg.toStringAsFixed(1)} kg ×${order.quantity}'
                : strings.extrasOnlyLabel,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          if (order.accessories.isNotEmpty)
            Text(
              t.accessorySummary(order.accessories),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.label.copyWith(fontSize: 11),
            ),
          const SizedBox(height: 4),
          Text(
            '${order.zoneName} · ${fcfa(order.totalFcfa)} FCFA',
            style: AppText.label.copyWith(fontSize: 11),
          ),
          if (order.customerPhone.isNotEmpty)
            Text(
              '${strings.customerPhone}: +237 ${order.customerPhone}',
              style: AppText.label.copyWith(fontSize: 11),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  order.rider == null
                      ? strings.noRiderAssigned
                      : '${order.rider!.name} · ${order.rider!.plateNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ),
              if (order.rider != null && order.isTracked)
                const Icon(
                  Icons.gps_fixed_rounded,
                  size: 13,
                  color: AppColors.inkMuted,
                ),
              if (order.rider != null && !order.isTracked)
                const Icon(
                  Icons.phone_in_talk_outlined,
                  size: 13,
                  color: AppColors.inkMuted,
                ),
            ],
          ),
          if (onAccept != null || onDecline != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (onAccept != null)
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: FilledButton(
                        key: ValueKey('portal-accept-${order.id}'),
                        onPressed: busy ? null : onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.flame,
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(strings.acceptOrder),
                      ),
                    ),
                  ),
                if (onAccept != null && onDecline != null)
                  const SizedBox(width: 8),
                if (onDecline != null)
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: OutlinedButton(
                        key: ValueKey('portal-decline-${order.id}'),
                        onPressed: busy ? null : onDecline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB42318),
                          side: const BorderSide(color: Color(0xFFF3C6C2)),
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(strings.declineOrder),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (onAssign != null || onAdvance != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (onAssign != null)
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: OutlinedButton(
                        key: ValueKey('portal-assign-${order.id}'),
                        onPressed: busy ? null : onAssign,
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(strings.assignRider),
                      ),
                    ),
                  ),
                if (onAssign != null && onAdvance != null)
                  const SizedBox(width: 8),
                if (onAdvance != null && next != null)
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: FilledButton(
                        key: ValueKey('portal-advance-${order.id}'),
                        onPressed: busy ? null : onAdvance,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.flame,
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(
                          next == OrderStatus.delivered
                              ? strings.completeOrder
                              : '${strings.advanceOrder} · ${t.stepLabel(next)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
