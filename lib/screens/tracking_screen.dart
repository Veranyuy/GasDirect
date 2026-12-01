import 'package:flutter/material.dart';

import '../l10n/gaz_strings.dart';
import '../models/order.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';
import '../utils/format.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/order_refresh.dart';
import '../utils/payment_phone.dart';
import '../utils/phone_call.dart';
import '../utils/zone_coverage.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/cancel_order_action.dart';
import '../widgets/depot_decline_notice.dart';
import '../widgets/map_backdrop.dart';
import '../widgets/payment_badge.dart';
import '../widgets/report_order_issue_sheet.dart';
import 'support_screen.dart';

/// Live delivery tracking. The order is re-read from [AppState] on every
/// rebuild, so realtime status and rider fixes animate without a reload.
class TrackingScreen extends StatelessWidget {
  const TrackingScreen({super.key, required this.order});

  final Order order;

  void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// `tel:` when the number is published (phone-call deliveries only).
  Future<void> _callRider(BuildContext context, Rider rider) async {
    final t = GazScope.of(context).t;
    if (rider.phone.isEmpty) {
      _notify(context, t.calling(rider.name));
      return;
    }
    final result = await callPhone(rider.phone);
    if (!context.mounted) return;
    switch (result) {
      case PhoneCallResult.diallerOpened:
        return;
      case PhoneCallResult.noDialler:
        _notify(context, t.callNoDialler(PaymentPhone.pretty(rider.phone)));
      case PhoneCallResult.unavailable:
        _notify(context, t.callUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final live = state.orderById(order.id) ?? order;
    final rider = live.rider;
    // A phone-call rider has no live GPS: the map is replaced by a status card.
    final phoneDispatch = !live.isTracked;
    final mapCity = _orderCity(live, state.city);
    final mapZones = zonesForCity(state.zones, mapCity);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(
              title: t.deliveryInProgress,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LiveChip(label: t.live),
                  IconButton(
                    key: const ValueKey('tracking-support-top'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SupportScreen(),
                      ),
                    ),
                    tooltip: t.supportLink,
                    icon: const Icon(
                      Icons.support_agent_rounded,
                      size: 21,
                    ),
                    color: AppColors.inkMuted,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _StatusCard(
                status: live.status,
                label: t.orderStateLabel(live),
                eta: t.etaForStatus(live.status),
                // The map must keep its height, so the cancel action rides in
                // the status card instead of taking a row of its own.
                cancelKey: ValueKey('tracking-cancel-${live.id}'),
                onCancel: live.customerCanCancel
                    ? () => cancelCustomerOrder(context, live)
                    : null,
              ),
            ),
            if (live.depotDeclined)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: DepotDeclineNotice(order: live),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _PaymentStrip(order: live, strings: t),
            ),
            if (live.accessories.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: _ExtrasStrip(
                  lines: live.accessories,
                  total: live.accessoriesTotalFcfa,
                  label: t.extrasLabel,
                  summary: t.accessorySummary(live.accessories),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _ProgressRail(status: live.status, strings: t),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: phoneDispatch
                  ? _PhoneDeliveryBody(
                      strings: t,
                      order: live,
                      onCall: rider == null || rider.phone.isEmpty
                          ? null
                          : () => _callRider(context, rider),
                    )
                  : Stack(
                children: [
                  Positioned.fill(
                    // The order's own town and the zones its depot serves
                    // there, so a nationwide delivery is never labelled with
                    // the launch city.
                    child: MapBackdrop(
                      showRoute: true,
                      cityLabel: mapCity,
                      neighbourhoodLabels: neighbourhoodLabelsNear(
                        mapZones,
                        live.latitude,
                        live.longitude,
                      ),
                    ),
                  ),
                  Align(
                    alignment: _deliveryAlignment(live),
                    child: _LocationTag(label: t.yourLocation),
                  ),
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    alignment: _riderAlignment(live, rider),
                    child: _RiderMarker(
                      label: t.etaBadge(live.status),
                      onTap: rider == null
                          ? () => _notify(context, t.assigningRider)
                          : () => _notify(context, t.riderAway(rider.name)),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 16,
                    child: _RefreshPill(
                      label: t.trackingRefresh,
                      // Manual fallback when mobile data swallowed a frame.
                      onTap: () => refreshOrdersWithFeedback(context),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 16,
                    child: Column(
                      children: [
                        MapControlButton(
                          icon: Icons.my_location_rounded,
                          tooltip: t.recenter,
                          onPressed: () => _notify(context, t.recentred),
                        ),
                        const SizedBox(height: 10),
                        MapControlButton(
                          icon: Icons.ios_share_rounded,
                          tooltip: t.shareTrackingLink,
                          onPressed: () =>
                              _notify(context, t.trackingLinkCopied),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _RiderSheet(
              strings: t,
              status: live.status,
              rider: rider,
              address: live.landmark,
              onCall: rider == null ? null : () => _callRider(context, rider),
              onShare: () => _notify(context, t.statusShared),
              onSupport: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SupportScreen(),
                ),
              ),
              onReport: () => showReportOrderIssueSheet(context, live),
            ),
          ],
        ),
      ),
    );
  }
}

/// The town an order belongs to: `orders.city`, else the city suffix of the
/// zone it was priced with, else the customer's selected city.
String _orderCity(Order order, String fallback) {
  final stored = order.city.trim();
  if (stored.isNotEmpty) return stored;
  final parts = order.zoneName.split(',');
  final suffix = parts.length > 1 ? parts.last.trim() : '';
  return suffix.isNotEmpty ? suffix : fallback;
}

const double _latMin = 3.95;
const double _latMax = 4.23;
const double _lngMin = 9.12;
const double _lngMax = 9.38;

Alignment _rawAlignment(double latitude, double longitude) {
  final x = ((longitude - _lngMin) / (_lngMax - _lngMin)).clamp(0.0, 1.0);
  final y = ((latitude - _latMin) / (_latMax - _latMin)).clamp(0.0, 1.0);
  return Alignment(x * 2 - 1, (1 - y) * 2 - 1);
}

Alignment _deliveryAlignment(Order order) {
  final raw = _rawAlignment(order.latitude, order.longitude);
  return Alignment(
    raw.x.clamp(-0.86, 0.86),
    raw.y.clamp(-0.92, -0.34),
  );
}

Alignment _riderAlignment(Order order, Rider? rider) {
  if (rider == null) return const Alignment(0.12, -0.12);
  final raw = _rawAlignment(rider.latitude, rider.longitude);
  return Alignment(
    raw.x.clamp(-0.88, 0.88),
    raw.y.clamp(-0.86, 0.2),
  );
}

Color _statusTint(OrderStatus status) => switch (status) {
      OrderStatus.delivered => AppColors.cashGreen,
      OrderStatus.arrived => const Color(0xFFE7F7EE),
      OrderStatus.cancelled => const Color(0xFFF1F2F4),
      _ => AppColors.flameSoft,
    };

Color _statusInk(OrderStatus status) => switch (status) {
      OrderStatus.delivered => AppColors.cashGreenDeep,
      OrderStatus.arrived => const Color(0xFF0D7B45),
      OrderStatus.cancelled => AppColors.inkMuted,
      _ => AppColors.flame,
    };

class _RefreshPill extends StatelessWidget {
  const _RefreshPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.line),
            boxShadow: floatingShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.refresh_rounded,
                size: 15,
                color: AppColors.ink,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.cashGreen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFBFE7CE)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.cashGreenDeep,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.cashGreenDeep,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.status,
    required this.label,
    required this.eta,
    this.onCancel,
    this.cancelKey,
  });

  final OrderStatus status;
  final String label;
  final String eta;

  /// Set while the customer may still call the order off.
  final VoidCallback? onCancel;
  final Key? cancelKey;

  @override
  Widget build(BuildContext context) {
    final ink = _statusInk(status);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: _statusTint(status),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ink.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ink,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _statusIcon(status),
              size: 20,
              color: AppColors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    label,
                    key: ValueKey<String>(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  eta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: ink.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          if (onCancel == null)
            Icon(
              Icons.graphic_eq_rounded,
              size: 18,
              color: ink.withValues(alpha: 0.55),
            )
          else
            IconButton(
              key: cancelKey,
              onPressed: onCancel,
              tooltip: GazScope.of(context).t.cancelOrder,
              icon: const Icon(Icons.close_rounded, size: 18),
              color: const Color(0xFFB42318),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: 34,
                height: 34,
              ),
            ),
        ],
      ),
    );
  }

  IconData _statusIcon(OrderStatus status) => switch (status) {
        OrderStatus.pending => Icons.hourglass_empty_rounded,
        OrderStatus.confirmed => Icons.receipt_long_rounded,
        OrderStatus.pickedUp => Icons.inventory_2_rounded,
        OrderStatus.enRoute => Icons.two_wheeler_rounded,
        OrderStatus.arrived => Icons.location_on_rounded,
        OrderStatus.delivered => Icons.check_rounded,
        OrderStatus.cancelled => Icons.close_rounded,
      };
}

/// Payment method + live payment state, straight from the order row.
class _PaymentStrip extends StatelessWidget {
  const _PaymentStrip({required this.order, required this.strings});

  final Order order;
  final GazStrings strings;

  @override
  Widget build(BuildContext context) {
    final method = order.paymentMethod;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Icon(method.icon, size: 17, color: AppColors.inkMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              order.customerPhone.isEmpty
                  ? strings.paymentLabel(method)
                  : '${strings.paymentLabel(method)} · '
                      '${PaymentPhone.pretty(order.customerPhone)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: PaymentBadge(order: order)),
        ],
      ),
    );
  }
}

/// Compact receipt of the extras the same rider brings along.
class _ExtrasStrip extends StatelessWidget {
  const _ExtrasStrip({
    required this.lines,
    required this.total,
    required this.label,
    required this.summary,
  });

  final List<AccessoryLine> lines;
  final int total;
  final String label;
  final String summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.flameSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFC7B3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.shopping_bag_outlined,
            size: 17,
            color: AppColors.flame,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label · $summary',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            fcfa(total),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressRail extends StatelessWidget {
  const _ProgressRail({required this.status, required this.strings});

  final OrderStatus status;
  final GazStrings strings;

  @override
  Widget build(BuildContext context) {
    final steps = OrderStatus.journey;
    final current = status.step;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 9),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 420),
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: steps[i].step <= current || status == OrderStatus.delivered
                            ? AppColors.flame
                            : AppColors.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                _StepDot(
                  done: steps[i].step < current ||
                      status == OrderStatus.delivered,
                  active: steps[i] == status,
                ),
              ],
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              for (final step in steps)
                Expanded(
                  child: Text(
                    strings.stepLabel(step),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: step == status ? FontWeight.w800 : FontWeight.w500,
                      color: step.step <= current || status == OrderStatus.delivered
                          ? AppColors.ink
                          : AppColors.inkFaint,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.done, required this.active});

  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final filled = done || active;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      width: active ? 24 : 20,
      height: active ? 24 : 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? AppColors.flame : AppColors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: filled ? AppColors.flame : AppColors.line,
          width: 2,
        ),
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 12, color: AppColors.white)
          : active
              ? Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    shape: BoxShape.circle,
                  ),
                )
              : null,
    );
  }
}

class _LocationTag extends StatelessWidget {
  const _LocationTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: floatingShadow,
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on_rounded, size: 14, color: AppColors.ink),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _RiderMarker extends StatelessWidget {
  const _RiderMarker({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 13,
                  color: AppColors.white,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.ink,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.white, width: 2.5),
              boxShadow: floatingShadow,
            ),
            child: const Icon(
              Icons.two_wheeler_rounded,
              color: AppColors.white,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _RiderSheet extends StatelessWidget {
  const _RiderSheet({
    required this.strings,
    required this.status,
    required this.rider,
    required this.address,
    required this.onCall,
    required this.onShare,
    required this.onSupport,
    required this.onReport,
  });

  final GazStrings strings;
  final OrderStatus status;
  final Rider? rider;
  final String address;
  final VoidCallback? onCall;
  final VoidCallback onShare;
  final VoidCallback onSupport;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final assigned = rider;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A121417),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFFE9EDF2),
                    child: assigned == null
                        ? const Icon(
                            Icons.person_search_rounded,
                            size: 20,
                            color: AppColors.inkMuted,
                          )
                        : Text(
                            assigned.initials,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoRow(
                          label: strings.rider,
                          value: assigned?.name ?? strings.assigningRider,
                        ),
                        if (assigned != null) ...[
                          const SizedBox(height: 3),
                          _InfoRow(
                            label: strings.bike,
                            value: assigned.bikePlate,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (assigned != null && assigned.ratingCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.flameSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: AppColors.flame,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            assigned.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.flame,
                            ),
                          ),
                        ],
                      ),
                    ),
                  IconButton(
                    key: const ValueKey('tracking-report'),
                    onPressed: onReport,
                    tooltip: strings.reportProblem,
                    icon: const Icon(
                      Icons.report_problem_outlined,
                      size: 18,
                    ),
                    color: AppColors.inkMuted,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('tracking-support'),
                    onPressed: onSupport,
                    tooltip: strings.supportLink,
                    icon: const Icon(Icons.support_agent_rounded, size: 18),
                    color: AppColors.flame,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: AppColors.inkMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      // Address and ETA stack so neither can overflow the sheet,
                      // in either language.
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: Text(
                              strings.etaForStatus(status),
                              key: ValueKey<OrderStatus>(status),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: onCall,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.cashGreenDeep,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(strings.callRider),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: onShare,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.ink,
                          side: const BorderSide(
                            color: AppColors.line,
                            width: 1.4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text(strings.shareStatus),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// Reassuring status card for a delivery handled by phone.
///
/// There is no live map and no rider GPS to plot, so the customer sees the
/// rider's name, plate and phone number, a one-tap call and - once the rider is
/// on the way - the button that closes the delivery.
class _PhoneDeliveryBody extends StatefulWidget {
  const _PhoneDeliveryBody({
    required this.strings,
    required this.order,
    required this.onCall,
  });

  final GazStrings strings;
  final Order order;
  final VoidCallback? onCall;

  @override
  State<_PhoneDeliveryBody> createState() => _PhoneDeliveryBodyState();
}

class _PhoneDeliveryBodyState extends State<_PhoneDeliveryBody> {
  bool _busy = false;

  Future<void> _confirm() async {
    final state = GazScope.of(context);
    final t = state.t;
    setState(() => _busy = true);
    final ok = await state.confirmOrderDelivered(widget.order);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(ok ? t.confirmReceivedDone : t.confirmReceivedFailed),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.strings;
    final order = widget.order;
    final rider = order.rider;
    final delivered = order.status == OrderStatus.delivered;
    final canConfirm = !delivered &&
        (order.status == OrderStatus.enRoute ||
            order.status == OrderStatus.arrived);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.line),
            boxShadow: softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: delivered
                        ? AppColors.cashGreen
                        : AppColors.flameSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    delivered
                        ? Icons.check_rounded
                        : Icons.two_wheeler_rounded,
                    size: 28,
                    color: delivered
                        ? AppColors.cashGreenDeep
                        : AppColors.flame,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                delivered ? t.deliveredEnjoy : t.orderSentTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  height: 1.25,
                ),
              ),
              if (rider != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${rider.name} · ${rider.bikePlate}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
              if (!delivered) ...[
                const SizedBox(height: 10),
                Text(
                  t.orderSentHelper,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(height: 1.4),
                ),
              ],
              if (!delivered && widget.onCall != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    key: const ValueKey('call-rider'),
                    onPressed: widget.onCall,
                    icon: const Icon(Icons.call_rounded, size: 19),
                    label: Text(t.callRider),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.cashGreenDeep,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
              if (canConfirm) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('confirm-received'),
                    onPressed: _busy ? null : _confirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : Text(t.confirmReceived),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: AppColors.inkFaint,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                t.noLiveMap,
                style: AppText.label.copyWith(fontSize: 11.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
