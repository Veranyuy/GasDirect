import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/admin_sales.dart';
import '../../models/order.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/admin/admin_ui.dart';

/// Today's trading figures, derived from the same order rows the queue shows.
class AdminSalesTab extends StatefulWidget {
  const AdminSalesTab({super.key});

  @override
  State<AdminSalesTab> createState() => _AdminSalesTabState();
}

class _AdminSalesTabState extends State<AdminSalesTab> {
  List<Order> _orders = const [];
  bool _loading = true;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final gateway = GazScope.of(context).admin;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      final orders = await gateway.fetchOrders(
        since: DateTime(now.year, now.month, now.day),
      );
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: admin sales load failed ($error)');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminStrings(GazScope.of(context).language);
    if (_loading) return const AdminLoading();

    final sales = AdminSales.from(_orders, DateTime.now());

    return RefreshIndicator(
      color: AppColors.flame,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          AdminSectionHeader(title: s.salesTitle),
          if (_error != null)
            AdminErrorView(
              message: s.loadFailed,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 860
                    ? 3
                    : constraints.maxWidth >= 520
                        ? 2
                        : 1;
                final width =
                    (constraints.maxWidth - 12 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: width,
                      child: _KpiCard(
                        label: s.todaysOrders,
                        value: '${sales.ordersCount}',
                        icon: Icons.receipt_long_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _KpiCard(
                        label: s.deliveredDeliveries,
                        value: '${sales.deliveredCount}',
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _KpiCard(
                        label: s.revenue,
                        value: fcfa(sales.revenueFcfa),
                        icon: Icons.payments_outlined,
                        highlight: true,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(s.splitTitle, style: AppText.cardTitle),
            const SizedBox(height: 2),
            // Names the reading, so nobody expects cancelled orders on cards.
            Text(
              s.splitHint,
              style: AppText.label.copyWith(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 10),
            if (sales.cities.isEmpty)
              AdminEmptyView(
                message: s.noOrders,
                icon: Icons.place_outlined,
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 520 ? 2 : 1;
                  final width =
                      (constraints.maxWidth - 12 * (columns - 1)) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      // One card per city with sales today, so every depot's
                      // town shows up without a hardcoded column list.
                      for (final city in sales.cities)
                        SizedBox(
                          width: width,
                          child: _CityCard(
                            city: city.city,
                            orders: city.orders,
                            revenueFcfa: city.revenueFcfa,
                            ordersLabel: s.ordersWord,
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    this.highlight = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight ? AppColors.ink : AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: highlight ? AppColors.ink : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: highlight ? AppColors.flame : AppColors.inkMuted,
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: AppText.label.copyWith(
              fontSize: 11.5,
              color: highlight ? const Color(0xFFB6BCC5) : AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.price.copyWith(
              fontSize: 20,
              color: highlight ? AppColors.white : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _CityCard extends StatelessWidget {
  const _CityCard({
    required this.city,
    required this.orders,
    required this.revenueFcfa,
    required this.ordersLabel,
  });

  final String city;
  final int orders;
  final int revenueFcfa;
  final String ordersLabel;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 16, color: AppColors.inkMuted),
              const SizedBox(width: 6),
              Text(city, style: AppText.cardTitle),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$orders $ordersLabel', style: AppText.label),
                    const SizedBox(height: 2),
                    Text(fcfa(revenueFcfa), style: AppText.price),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
