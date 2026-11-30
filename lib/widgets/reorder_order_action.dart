import 'package:flutter/material.dart';

import '../models/order.dart';
import '../screens/checkout_screen.dart';
import '../state/app_state.dart';

/// Repeats a past order: checkout opens already filled with its cylinder,
/// extras, landmark and payment method, so confirming is the only step left.
Future<void> reorderPastOrder(BuildContext context, Order order) async {
  final state = GazScope.of(context);
  final t = state.t;
  final ready = await state.reorderFrom(order);
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  if (!ready) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.reorderUnavailable)));
    return;
  }
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()));
}
