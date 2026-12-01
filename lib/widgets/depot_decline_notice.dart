import 'package:flutter/material.dart';

import '../models/order.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Takes the customer back to the depot cards in the order's city, ready to
/// order the same refill elsewhere after a depot declined.
Future<void> orderFromAnotherDepot(BuildContext context, Order order) async {
  final state = GazScope.of(context);
  final city = order.city.trim();
  if (city.isNotEmpty && city != state.city) {
    await state.setCity(city);
  }
  state.browseDepotsNow();
  if (!context.mounted) return;
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// What the customer sees when the depot turned the order down: the reason the
/// depot gave and one tap to another depot in the same city.
class DepotDeclineNotice extends StatelessWidget {
  const DepotDeclineNotice({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      key: ValueKey('order-decline-${order.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3C6C2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 18,
                color: Color(0xFFB42318),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.depotDeclinedTitle,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB42318),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${t.declineReason}: ${t.declineReasonText(order.declineCode, order.declineNote)}',
            key: ValueKey('order-decline-reason-${order.id}'),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(t.depotDeclinedBody, style: AppText.label),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: FilledButton.icon(
              key: ValueKey('order-decline-recover-${order.id}'),
              onPressed: () => orderFromAnotherDepot(context, order),
              icon: const Icon(Icons.local_gas_station_rounded, size: 18),
              label: Text(
                t.orderFromAnotherDepot,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
