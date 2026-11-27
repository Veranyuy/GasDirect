import 'package:flutter/material.dart';

import '../state/app_state.dart';

/// Refetches the order snapshot and tells the customer whether it worked.
///
/// Shared by Live Tracking, Orders and the payment screen so a dropped
/// realtime frame always has the same translated fallback.
Future<void> refreshOrdersWithFeedback(BuildContext context) async {
  final state = GazScope.of(context);
  final ok = await state.refreshOrders();
  if (!context.mounted) return;
  final t = state.t;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(ok ? t.statusRefreshed : t.statusRefreshFailed),
      ),
    );
}
