import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/admin_sales.dart';
import '../../models/cash_reconciliation.dart';
import '../../models/order.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/admin/admin_ui.dart';
import '../../widgets/cash_adjustment_dialog.dart';
import '../../widgets/cash_day_picker.dart';

/// Today's trading figures, derived from the same order rows the queue shows.
class AdminSalesTab extends StatefulWidget {
  const AdminSalesTab({super.key});

  @override
  State<AdminSalesTab> createState() => _AdminSalesTabState();
}

class _AdminSalesTabState extends State<AdminSalesTab> {
  List<Order> _orders = const [];
  CashReconciliation? _cash;

  /// Earlier days, across depots, whose cash is still to confirm.
  List<OpenCashDay> _openDays = const [];

  /// The business day the cash section shows; null is the server's today.
  DateTime? _day;

  /// The server's today, kept apart from [_day] so the KPI cards do not move
  /// when the cash section is pointed at an earlier day.
  DateTime? _today;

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
      // The cash report owns the day it shows: the server's Douala day, or the
      // earlier day being reviewed. The order list stays on today's window —
      // the KPI cards say "today" — and reads it from the server's day, not
      // the phone's midnight.
      final cash = await gateway.cashDay(day: _day);
      if (_day == null) _today = cash.day;
      final openDays = await gateway.openCashDays();
      final orders = await gateway.fetchOrders(
        since: businessDayWindow(_today ?? cash.day).start,
      );
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _cash = cash;
        _openDays = openDays;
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

  /// Reviews an earlier business day, so a receipt filed yesterday can still be
  /// read and corrected from its own row.
  Future<void> _pickDay() async {
    final today = businessDayOf(DateTime.now());
    final picked = await showCashDayPicker(
      context: context,
      initialDay: _cash?.day ?? today,
    );
    if (picked == null || !mounted) return;
    await _reviewDay(picked);
  }

  /// Points the cash section at [day] and reloads it, so an open day can be
  /// opened with one tap from the backlog.
  Future<void> _reviewDay(DateTime day) async {
    final today = businessDayOf(DateTime.now());
    setState(() => _day = isSameCashDay(day, today) ? null : cashDayOf(day));
    await _load();
  }

  /// Lists the earlier days whose cash is still to be confirmed.
  Future<void> _showOpenDays() async {
    final s = AdminStrings(GazScope.of(context).language);
    final picked = await showOpenCashDaysDialog(
      context: context,
      days: _openDays,
      title: s.cashOpenDaysTitle,
      help: s.cashOpenDaysHelp,
      line: (day) => s.cashOpenDayLine(fcfa(day.cashDueFcfa), day.ridersPending),
      closeLabel: s.cancel,
    );
    if (picked == null || !mounted) return;
    await _reviewDay(picked);
  }

  /// Fixes a mistyped amount without touching the rider's receipt: the
  /// correction is filed beside it with the reason the admin typed.
  Future<void> _adjustHandover(RiderCashLine line) async {
    final handover = line.handover;
    if (handover == null) return;
    final s = AdminStrings(GazScope.of(context).language);
    final draft = await showCashAdjustmentDialog(
      context: context,
      title: s.cashAdjustTitle,
      body: s.cashAdjustHelp,
      amountLabel: s.cashAdjustAmount,
      reasonLabel: s.cashAdjustReason,
      invalidMessage: s.cashAdjustInvalid,
      cancelLabel: s.cancel,
      saveLabel: s.save,
      amountFcfa: line.handedOverFcfa,
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).admin.adjustCashHandover(
            handoverId: handover.id,
            amountFcfa: draft.amountFcfa,
            reason: draft.reason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.cashAdjusted)));
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.cashAdjustFailed)));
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
            AdminSectionHeader(
              title: s.cashTitle,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_openDays.isNotEmpty)
                    OpenCashDaysButton(
                      key: const ValueKey('admin-cash-open-days'),
                      label: s.cashOpenDays(_openDays.length),
                      onPressed: _showOpenDays,
                    ),
                  CashDayButton(
                    key: const ValueKey('admin-cash-day'),
                    day: _cash?.day ?? businessDayOf(DateTime.now()),
                    onPressed: _pickDay,
                  ),
                ],
              ),
            ),
            Text(
              s.cashSubtitle,
              style: AppText.label.copyWith(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 10),
            if (_cash == null || _cash!.isEmpty)
              AdminEmptyView(
                message: s.cashNoActivityOn(
                  cashDayLabel(_cash?.day ?? businessDayOf(DateTime.now())),
                ),
                icon: Icons.payments_outlined,
              )
            else ...[
              // The three figures that subtract: what the receipts were stamped
              // against, what was handed over, and the difference. Pending
              // riders and riderless cash have no receipt to subtract, so they
              // are kept out of this row instead of inflating its due.
              AdminCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _CashTotal(
                            label: s.cashConfirmedDue,
                            value: fcfa(_cash!.confirmedDueFcfa),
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
                    const SizedBox(height: 6),
                    Text(
                      s.cashTotalsEquation,
                      key: const ValueKey('admin-cash-equation'),
                      style: AppText.label.copyWith(
                        fontSize: 10,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (_cash!.pendingDueFcfa > 0 || _cash!.hasUnassigned)
                Padding(
                  key: const ValueKey('admin-cash-open-totals'),
                  padding: const EdgeInsets.only(top: 10),
                  child: AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _CashTotal(
                                label: s.cashPendingDue,
                                value: fcfa(_cash!.pendingDueFcfa),
                              ),
                            ),
                            Expanded(
                              child: _CashTotal(
                                label: s.cashNoRider,
                                value: fcfa(_cash!.unassignedDueFcfa),
                              ),
                            ),
                            Expanded(
                              child: _CashTotal(
                                label: s.cashTotalDue,
                                value: fcfa(_cash!.totalDueFcfa),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.cashNotHandedOver,
                          style: AppText.label.copyWith(
                            fontSize: 10,
                            color: const Color(0xFF8A5A00),
                          ),
                        ),
                      ],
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
                        _AdminCashLine(
                          line: line,
                          strings: s,
                          onAdjust: line.isConfirmed
                              ? () => _adjustHandover(line)
                              : null,
                        ),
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
  const _AdminCashLine({
    required this.line,
    required this.strings,
    this.onAdjust,
  });

  final RiderCashLine line;
  final AdminStrings strings;

  /// Opens the correction for a confirmed receipt. Null while the rider is
  /// still to hand over.
  final VoidCallback? onAdjust;

  @override
  Widget build(BuildContext context) {
    final handover = line.handover;
    final adjustments =
        handover?.adjustments ?? const <CashHandoverAdjustment>[];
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
                if (line.dueDrifted)
                  Text(
                    strings.cashDueChanged(
                      fcfa(line.confirmedDueFcfa),
                      fcfa(line.cashDueFcfa),
                    ),
                    style: AppText.label.copyWith(
                      fontSize: 10,
                      color: const Color(0xFF8A5A00),
                    ),
                  ),
                // Every correction the depot signed, oldest first: its delta
                // against the filed amount, why, and who signed it. Only the
                // newest used to show, which hid how a receipt got to where it
                // is and who to ask about it.
                if (adjustments.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    strings.cashCorrections,
                    style: AppText.label.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  for (final adjustment in adjustments)
                    Text(
                      strings.cashAdjustmentLine(
                        signedFcfa(adjustment.deltaFcfa),
                        adjustment.reason,
                        adjustment.by,
                      ),
                      style: AppText.label.copyWith(
                        fontSize: 10,
                        color: AppColors.inkMuted,
                      ),
                    ),
                ],
                if (onAdjust != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: ValueKey('admin-cash-adjust-${line.riderId}'),
                      onPressed: onAdjust,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 26),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: AppColors.inkMuted,
                        textStyle: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(strings.cashAdjust),
                    ),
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
