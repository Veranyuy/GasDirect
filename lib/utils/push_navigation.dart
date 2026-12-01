import 'package:flutter/material.dart';

import '../data/push_service.dart';
import '../screens/tracking_screen.dart';
import '../state/app_state.dart';
import '../widgets/reorder_order_action.dart';

/// Opens what a notification tap was about: the order's live tracking, or the
/// refill checkout for the last cylinder.
///
/// The order may not be in memory yet (a tap can cold-start the app), so a
/// miss reads the customer's orders once before giving up quietly.
Future<void> openPushTarget(
  BuildContext context,
  AppState state,
  PushTap tap,
) async {
  final orderId = tap.orderId;
  if (orderId == null || orderId.isEmpty) return;

  var order = state.orderById(orderId);
  if (order == null) {
    try {
      await state.refreshOrders();
    } catch (_) {
      // Offline: nothing to open, and no error should reach the customer.
    }
    order = state.orderById(orderId);
  }
  if (order == null || !context.mounted) return;
  final target = order;

  if (tap.refill) {
    // Same path as the in-app refill banner: checkout, prefilled.
    await reorderPastOrder(context, target);
    return;
  }

  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => TrackingScreen(order: target)),
  );
}
