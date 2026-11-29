import 'package:flutter/material.dart';

import '../models/order.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Asks before calling off an order, then reports what the server did.
///
/// The depot must not have started the delivery. That window is enforced by
/// `cancel_order()` in the database; this only mirrors it in the copy.
Future<void> cancelCustomerOrder(BuildContext context, Order order) async {
  final state = GazScope.of(context);
  final t = state.t;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('cancel-order-dialog'),
      backgroundColor: AppColors.white,
      title: Text(t.cancelOrderTitle, style: AppText.cardTitle),
      content: Text(
        t.cancelOrderBody,
        style: AppText.label.copyWith(height: 1.4),
      ),
      actions: [
        TextButton(
          key: const ValueKey('cancel-order-keep'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(t.cancelOrderKeep),
        ),
        FilledButton(
          key: const ValueKey('cancel-order-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB42318),
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(t.cancelOrderConfirm),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await state.cancelOrder(order);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.cancelOrderDone)));
  } catch (error) {
    final tooLate =
        error.toString().toLowerCase().contains('already dispatched');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tooLate ? t.cancelOrderTooLate : t.cancelOrderFailed),
        ),
      );
  }
}
