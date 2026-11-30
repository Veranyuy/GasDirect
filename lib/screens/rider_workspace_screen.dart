import 'dart:async';

import 'package:flutter/material.dart';

import '../data/rider_service.dart';
import '../l10n/gaz_strings.dart';
import '../models/cash_reconciliation.dart';
import '../models/order.dart';
import '../models/order_alert.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../utils/format.dart';
import '../utils/phone_call.dart';
import '../widgets/cash_handover_card.dart';
import '../widgets/gaz_top_bar.dart';

/// The workspace an approved smartphone rider opens from their profile.
///
/// It is deliberately separate from the PIN-gated ops console: this surface
/// runs as the rider's own Supabase session, so the database policies decide
/// which deliveries are visible and writable.
class RiderWorkspaceScreen extends StatefulWidget {
  const RiderWorkspaceScreen({super.key});

  @override
  State<RiderWorkspaceScreen> createState() => _RiderWorkspaceScreenState();
}

class _RiderWorkspaceScreenState extends State<RiderWorkspaceScreen> {
  List<Order> _jobs = const [];
  DailyCod _day = const DailyCod();
  RiderCashDay? _cash;
  bool _loading = true;
  bool _busy = false;
  bool _started = false;
  String? _error;
  StreamSubscription<OrderAlert>? _alerts;
  AppState? _alertsState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindAlerts();
    if (_started) return;
    _started = true;
    _load();
  }

  /// Follows the signed-in rider's own delivery topic while the workspace is
  /// open: a new assignment or a cancellation is announced and reloaded.
  void _bindAlerts() {
    final state = GazScope.of(context);
    if (identical(_alertsState, state)) return;
    _alerts?.cancel();
    _alertsState = state;
    _alerts = state.orderAlerts
        .where((alert) => alert.audience == OrderAudience.rider)
        .listen((alert) {
      if (!mounted) return;
      _snack(state.t.orderAlertText(alert));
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
      _error = null;
    });
    try {
      final jobs = await state.riderJobs();
      final day = await state.riderDailyCod();
      final cash = await state.riderCashDay();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _day = day;
        _cash = cash;
        _loading = false;
      });
    } on RiderException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.failure.name;
      });
    } catch (error) {
      debugPrint('GazDirect: rider workspace load failed ($error)');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'unavailable';
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _step(Order order) async {
    final state = GazScope.of(context);
    setState(() => _busy = true);
    try {
      await state.riderAdvance(order);
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdated);
      await _load();
    } on RiderException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(switch (error.failure) {
        // The server refused the change itself; only a refreshed order helps.
        RiderFailure.rejected => state.t.riderStepRejected,
        RiderFailure.unavailable => state.t.dispatchUpdateFailed,
        RiderFailure.notSignedIn ||
        RiderFailure.alreadyRegistered ||
        RiderFailure.invalid ||
        RiderFailure.notApproved =>
          state.t.dispatchUpdateFailed,
      });
    } catch (error) {
      debugPrint('GazDirect: rider step failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  Future<void> _toggleOnline(bool value) async {
    final state = GazScope.of(context);
    setState(() => _busy = true);
    try {
      await state.setRiderOnline(value);
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (error) {
      debugPrint('GazDirect: rider availability failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  Future<void> _call(String phone) async {
    final t = GazScope.of(context).t;
    final result = await callPhone(phone);
    if (!mounted) return;
    switch (result) {
      case PhoneCallResult.diallerOpened:
        return;
      // A browser cannot confirm the dialler opened, so show the number where
      // the rider can still read it out or dial it by hand.
      case PhoneCallResult.noDialler:
        _snack(t.callNoDialler(PaymentPhone.pretty(phone)));
      case PhoneCallResult.unavailable:
        _snack(t.callUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final rider = state.myRider;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(
              title: t.riderWorkspaceTitle,
              trailing: IconButton(
                key: const ValueKey('rider-workspace-refresh'),
                onPressed: _busy ? null : _load,
                tooltip: t.riderRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                color: AppColors.inkMuted,
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.flame,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    if (rider == null || !rider.isApproved)
                      _NotApproved(strings: t)
                    else ...[
                      _RiderHeader(
                        rider: rider,
                        strings: t,
                        busy: _busy,
                        onOnlineChanged: _toggleOnline,
                      ),
                      const SizedBox(height: 14),
                      _DaySummary(day: _day, strings: t),
                      if (_cash != null) ...[
                        const SizedBox(height: 12),
                        CashHandoverCard(day: _cash!, onChanged: _load),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.riderActiveJobs,
                              style: AppText.sectionTitle,
                            ),
                          ),
                          if (_jobs.isNotEmpty)
                            Text(
                              '${_jobs.length}',
                              style: AppText.label,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 34),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.flame,
                            ),
                          ),
                        )
                      else if (_error != null)
                        _Notice(
                          message: t.riderJobsFailed,
                          action: t.riderRefresh,
                          onAction: _load,
                        )
                      else if (_jobs.isEmpty)
                        _Notice(message: t.riderNoJobs)
                      else
                        for (final order in _jobs) ...[
                          _JobCard(
                            order: order,
                            strings: t,
                            busy: _busy,
                            onStep: () => _step(order),
                            onCall: order.customerPhone.isEmpty
                                ? null
                                : () => _call(order.customerPhone),
                          ),
                          const SizedBox(height: 12),
                        ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RiderHeader extends StatelessWidget {
  const _RiderHeader({
    required this.rider,
    required this.strings,
    required this.busy,
    required this.onOnlineChanged,
  });

  final Rider rider;
  final GazStrings strings;
  final bool busy;
  final ValueChanged<bool> onOnlineChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.flameSoft,
            child: Text(
              rider.initials,
              style: const TextStyle(
                fontSize: 14,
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
                  '${rider.plateNumber} · ${rider.city} · '
                  '${rider.isTricycle ? strings.riderTricycle : strings.riderMotorbike}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          Column(
            children: [
              Switch(
                key: const ValueKey('rider-workspace-online'),
                value: rider.isOnline,
                onChanged: busy ? null : onOnlineChanged,
              ),
              Text(
                rider.isOnline
                    ? strings.riderWorkspaceOnline
                    : strings.riderWorkspaceOffline,
                style: AppText.label.copyWith(fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.day, required this.strings});

  final DailyCod day;
  final GazStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.riderTodayCash,
                  style: AppText.label.copyWith(color: const Color(0xB3FFFFFF)),
                ),
                const SizedBox(height: 4),
                Text(
                  fcfa(day.cashFcfa),
                  key: const ValueKey('rider-workspace-cash'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 34,
            color: const Color(0x3DFFFFFF),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.riderTodayDeliveries,
                style: AppText.label.copyWith(color: const Color(0xB3FFFFFF)),
              ),
              const SizedBox(height: 4),
              Text(
                '${day.deliveries}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.order,
    required this.strings,
    required this.busy,
    required this.onStep,
    required this.onCall,
  });

  final Order order;
  final GazStrings strings;
  final bool busy;
  final VoidCallback onStep;
  final VoidCallback? onCall;

  String? get _action => switch (order.status) {
        OrderStatus.pending || OrderStatus.confirmed =>
          strings.dispatchConfirmPickup,
        OrderStatus.pickedUp => strings.dispatchStartDelivery,
        OrderStatus.enRoute || OrderStatus.arrived =>
          strings.dispatchCompleteDelivery,
        _ => null,
      };

  bool get _cash => order.paymentMethod == PaymentMethod.cashOnDelivery &&
      order.paymentStatus != PaymentStatus.paid;

  @override
  Widget build(BuildContext context) {
    final action = _action;
    final accessories = strings.accessorySummary(order.accessories);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.code,
                  style: AppText.cardTitle.copyWith(fontSize: 12.5),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.flameSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  strings.statusLabel(order.status),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.flame,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 16,
                color: AppColors.inkMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  order.customerName.isEmpty
                      ? strings.riderCustomerLabel
                      : order.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle.copyWith(fontSize: 13),
                ),
              ),
              if (onCall != null)
                TextButton.icon(
                  key: ValueKey('rider-workspace-call-${order.id}'),
                  onPressed: busy ? null : onCall,
                  icon: const Icon(Icons.call_rounded, size: 15),
                  label: Text(
                    order.customerPhone.isEmpty
                        ? strings.dispatchCallCustomer
                        : '+237 ${_pretty(order.customerPhone)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${order.hasGas ? order.itemLabel : strings.extrasOnly} · ${order.zoneName}',
            style: AppText.label.copyWith(color: AppColors.ink),
          ),
          if (accessories.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '${strings.extrasLabel}: $accessories',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.label,
            ),
          ],
          const SizedBox(height: 3),
          Text(
            order.landmark,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.label,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _cash ? AppColors.cashGreen : AppColors.canvas,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _cash ? strings.riderCollectCash : strings.paymentLabel(order.paymentMethod),
                    style: AppText.label.copyWith(
                      color: _cash ? AppColors.cashGreenDeep : AppColors.inkMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  fcfa(order.totalFcfa),
                  style: AppText.price.copyWith(fontSize: 17),
                ),
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: FilledButton(
                key: ValueKey('rider-workspace-step-${order.id}'),
                onPressed: busy ? null : onStep,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  action,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _pretty(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final local = digits.length > 9 ? digits.substring(digits.length - 9) : digits;
    if (local.length != 9) return phone;
    return '${local[0]} ${local.substring(1, 3)} ${local.substring(3, 5)} '
        '${local.substring(5, 7)} ${local.substring(7)}';
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, this.action, this.onAction});

  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: AppText.label.copyWith(height: 1.4)),
          if (action != null && onAction != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.flame,
                padding: EdgeInsets.zero,
              ),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotApproved extends StatelessWidget {
  const _NotApproved({required this.strings});

  final GazStrings strings;

  @override
  Widget build(BuildContext context) {
    return _Notice(message: strings.riderNotApprovedBody);
  }
}
