import 'package:flutter/material.dart';

import '../models/order.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/order_refresh.dart';
import '../widgets/cancel_order_action.dart';
import '../widgets/depot_decline_notice.dart';
import '../widgets/payment_badge.dart';
import '../widgets/rate_order_sheet.dart';
import '../widgets/recover_order_sheet.dart';
import '../widgets/report_order_issue_sheet.dart';
import '../widgets/refill_reminder_banner.dart';
import '../widgets/reorder_order_action.dart';
import 'tracking_screen.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 8, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(t.myOrders, style: AppText.screenTitle),
                ),
                TextButton.icon(
                  key: const ValueKey('recover-order'),
                  onPressed: () => showRecoverOrderSheet(context),
                  icon: const Icon(Icons.manage_search_rounded, size: 18),
                  label: Text(
                    t.recoverShort,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.flame,
                  ),
                ),
              ],
            ),
          ),
          if (state.refillReminder != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: RefillReminderBanner(
                reminder: state.refillReminder!,
                onReorder: () {
                  final order = state.refillReminder?.order;
                  if (order != null) reorderPastOrder(context, order);
                },
                onDismiss: state.dismissRefillReminder,
              ),
            ),
          Expanded(
            child: state.orders.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        t.noOrders,
                        textAlign: TextAlign.center,
                        style: AppText.label,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: AppColors.flame,
                    onRefresh: () => refreshOrdersWithFeedback(context),
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: state.orders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _OrderTile(order: state.orders[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final isActive = order.status.isActive;
    final date = order.createdAt;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.hasGas ? order.itemLabel : t.extrasOnly,
                  style: AppText.cardTitle,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 148),
                child: _StatusChip(
                  label: t.orderChipLabel(order),
                  status: order.status,
                ),
              ),
            ],
          ),
          if (order.depotDeclined) ...[
            const SizedBox(height: 10),
            DepotDeclineNotice(order: order),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  '${order.code} · ${date.day.toString().padLeft(2, '0')}/'
                  '${date.month.toString().padLeft(2, '0')}/${date.year}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label,
                ),
              ),
              if (isActive) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.cashGreen,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: AppColors.cashGreenDeep,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        t.live,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.cashGreenDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  order.zoneName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label,
                ),
              ),
              const SizedBox(width: 8),
              Text(fcfa(order.deliveryFeeFcfa), style: AppText.label),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            order.landmark,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(color: AppColors.ink),
          ),
          for (final line in order.accessories)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.shopping_bag_outlined,
                    size: 12,
                    color: AppColors.inkMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${t.accessoryName(line)} ×${line.quantity}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(color: AppColors.ink),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(fcfa(line.totalFcfa), style: AppText.label),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                order.paymentMethod.icon,
                size: 14,
                color: AppColors.inkMuted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  t.paymentLabel(order.paymentMethod),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label,
                ),
              ),
              const SizedBox(width: 8),
              PaymentBadge(order: order),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  fcfa(order.totalFcfa),
                  style: AppText.price,
                ),
              ),
              if (isActive)
                SizedBox(
                  height: 40,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TrackingScreen(order: order),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.flame,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(
                      t.trackOrder,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
          // Its own line: the button must not squeeze the total and Track
          // order on a narrow phone or at large text sizes.
          if (order.customerCanCancel)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: ValueKey('orders-cancel-${order.id}'),
                onPressed: () => cancelCustomerOrder(context, order),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFB42318),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(t.cancelOrder),
              ),
            ),
          // Repeat a finished order in one tap, with checkout prefilled.
          if (order.status.isClosed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('orders-reorder-${order.id}'),
                onPressed: () => reorderPastOrder(context, order),
                icon: const Icon(Icons.replay_rounded, size: 17),
                label: Text(t.reorder),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.flame,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          // Any order — live or finished — can be reported, with the order id,
          // depot and contact number attached by the sheet.
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('orders-report-${order.id}'),
              onPressed: () => showReportOrderIssueSheet(context, order),
              icon: const Icon(Icons.report_problem_outlined, size: 17),
              label: Text(t.reportProblem),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkMuted,
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          // The delivery is done and has its one review left to give.
          if (order.canReview)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('orders-rate-${order.id}'),
                onPressed: () => showRateOrderSheet(context, order),
                icon: const Icon(Icons.star_rounded, size: 17),
                label: Text(t.rateOrder),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF9A6A00),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                  textStyle: const TextStyle(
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.status});

  final String label;
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, background) = switch (status) {
      OrderStatus.delivered => (AppColors.cashGreenDeep, AppColors.cashGreen),
      OrderStatus.arrived => (const Color(0xFF0D7B45), const Color(0xFFE7F7EE)),
      OrderStatus.cancelled => (AppColors.inkMuted, const Color(0xFFF1F2F4)),
      _ => (AppColors.flame, AppColors.flameSoft),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
