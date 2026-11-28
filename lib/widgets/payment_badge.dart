import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Compact "Paid / Pay on Delivery / Processing / Failed" tag.
class PaymentBadge extends StatelessWidget {
  const PaymentBadge({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final strings = GazScope.of(context).t;
    final (color, background, icon) = _style(order);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              strings.paymentBadge(order.paymentStatus, order.paymentMethod),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  (Color, Color, IconData) _style(Order order) {
    if (order.paymentMethod == PaymentMethod.cashOnDelivery &&
        order.paymentStatus == PaymentStatus.pending) {
      return (
        AppColors.cashGreenDeep,
        AppColors.cashGreen,
        Icons.payments_outlined,
      );
    }
    return switch (order.paymentStatus) {
      PaymentStatus.pending => (
          AppColors.inkMuted,
          const Color(0xFFF1F2F4),
          Icons.schedule_rounded,
        ),
      PaymentStatus.processing => (
          const Color(0xFF8A5A00),
          const Color(0xFFFFF4D6),
          Icons.sync_rounded,
        ),
      PaymentStatus.paid => (
          AppColors.cashGreenDeep,
          AppColors.cashGreen,
          Icons.check_rounded,
        ),
      PaymentStatus.failed => (
          const Color(0xFFB42318),
          const Color(0xFFFDECEA),
          Icons.error_outline_rounded,
        ),
    };
  }
}
