import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The `orders.payment_method` values settled in cash on delivery.
///
/// The app writes `cash_on_delivery`; `cash` is the alias the column has always
/// accepted, so a cash report asks for both rather than reading every order and
/// discarding the mobile-money rows in Dart.
const List<String> kCashPaymentMethodIds = <String>[
  'cash_on_delivery',
  'cash',
];

/// Payment options offered at checkout. Maps 1:1 to an `orders.payment_method`
/// text column in Supabase.
enum PaymentMethod {
  mtnMomo(
    id: 'mtn_momo',
    background: AppColors.mtnYellow,
    accent: Color(0xFF3D2E00),
    border: AppColors.mtnYellowDeep,
  ),
  orangeMoney(
    id: 'orange_money',
    background: AppColors.orangeMoney,
    accent: Colors.white,
    border: AppColors.orangeMoney,
  ),
  cashOnDelivery(
    id: 'cash_on_delivery',
    background: AppColors.cashGreen,
    accent: Color(0xFF0C7A3B),
    border: AppColors.cashGreenDeep,
  );

  const PaymentMethod({
    required this.id,
    required this.background,
    required this.accent,
    required this.border,
  });

  final String id;
  final Color background;
  final Color accent;
  final Color border;

  /// Mobile money needs a wallet number and goes through the payment server;
  /// cash is settled by the rider on delivery.
  bool get isMobileMoney =>
      this == PaymentMethod.mtnMomo || this == PaymentMethod.orangeMoney;

  IconData get icon => switch (this) {
        PaymentMethod.mtnMomo => Icons.account_balance_wallet_rounded,
        PaymentMethod.orangeMoney => Icons.phone_android_rounded,
        PaymentMethod.cashOnDelivery => Icons.payments_outlined,
      };

  /// `cash` is accepted as an alias of `cash_on_delivery`.
  static PaymentMethod fromId(String? id) => switch (id) {
        'orange_money' => orangeMoney,
        'cash' || 'cash_on_delivery' => cashOnDelivery,
        _ => mtnMomo,
      };
}
