import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/admin_sales.dart';
import '../../models/cash_reconciliation.dart';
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
  CashReconciliation? _cash;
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
      final today = DateTime(now.year, now.month, now.day);
      final orders = await gateway.fetchOrders(since: today);
      final cash = await gateway.cashDay(day: today);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _cash = cash;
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
            AdminSectionHeader(title: s.cashTitle),
            Text(
              s.cashSubtitle,
              style: AppText.label.copyWith(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 10),
            if (_cash == null || _cash!.isEmpty)
              AdminEmptyView(
                message: s.cashNoActivity,
                icon: Icons.payments_outlined,
              )
            else ...[
              AdminCard(
                child: Row(
                  children: [
                    Expanded(
                      child: _CashTotal(
                        label: s.cashTotalDue,
                        value: fcfa(_cash!.totalDueFcfa),
                      ),
                    ),
                    Expanded(
                      child: _CashTotal(
                        label: s.cashTotalHanded,
                        value: fcfa(_cash!.totalHandedOverFcfa),
                      ),
                    ),
                    Expanded(
                      child: _CashTotal(
                        label: s.cashVariance,
                        value: fcfa(_cash!.totalVarianceFcfa),
                        color: _varianceColor(_cash!.totalVarianceFcfa),
                      ),
                    ),
                  ],
                ),
              ),
              if (_cash!.hasUnassigned)
                Padding(
                  key: const ValueKey('admin-cash-unassigned'),
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(
                    '${s.cashNoRider} · ${fcfa(_cash!.unassignedDueFcfa)}',
                    style: AppText.label.copyWith(
                      color: const Color(0xFF8A5A00),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              for (final entry in _cash!.byDepot.entries) ...[
                AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key.isEmpty ? s.cashUnassigned : entry.key,
                        style: AppText.cardTitle,
                      ),
                      const SizedBox(height: 6),
                      for (final line in entry.value)
                        _AdminCashLine(line: line, strings: s),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
            const SizedBox(height: 10),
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

Color _varianceColor(int varianceFcfa) => varianceFcfa == 0
    ? AppColors.cashGreenDeep
    : varianceFcfa < 0
        ? const Color(0xFFB3261E)
        : const Color(0xFF8A5A00);

String _cashLabel(AdminStrings strings, RiderCashLine line) {
  if (!line.isConfirmed) return strings.cashAwaiting;
  final variance = line.varianceFcfa;
  if (variance == 0) return strings.cashBalanced;
  return variance < 0
      ? strings.cashShort(fcfa(-variance))
      : strings.cashOver(fcfa(variance));
}

class _CashTotal extends StatelessWidget {
  const _CashTotal({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label.copyWith(fontSize: 10.5)),
        const SizedBox(height: 3),
        Text(
          value,
          style: AppText.price.copyWith(fontSize: 15, color: color),
        ),
      ],
    );
  }
}

class _AdminCashLine extends StatelessWidget {
  const _AdminCashLine({required this.line, required this.strings});

  final RiderCashLine line;
  final AdminStrings strings;

  @override
  Widget build(BuildContext context) {
    final color = !line.isConfirmed
        ? AppColors.inkMuted
        : _varianceColor(line.varianceFcfa);
    return Padding(
      key: ValueKey('admin-cash-${line.riderId}'),
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.riderName.isEmpty ? line.riderId : line.riderName,
                  style: AppText.label.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${strings.cashDue} ${fcfa(line.cashDueFcfa)} · '
                  '${strings.cashHanded} ${fcfa(line.handedOverFcfa)}',
                  style: AppText.label.copyWith(fontSize: 10.5),
                ),
              ],
            ),
          ),
          Text(
            _cashLabel(strings, line),
            style: AppText.label.copyWith(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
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
