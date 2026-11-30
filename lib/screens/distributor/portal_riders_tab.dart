import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/market_strings.dart';
import '../../models/cash_reconciliation.dart';
import '../../models/distributor.dart';
import '../../models/rider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/cash_adjustment_dialog.dart';
import '../../widgets/cash_day_picker.dart';
import '../../widgets/market_ui.dart';

/// The depot's riders: approve the applications that chose this distributor,
/// add a phone-call rider, and read the cash-on-delivery figures with the
/// commission owed to the platform.
class PortalRidersTab extends StatefulWidget {
  const PortalRidersTab({super.key, required this.depot});

  final Distributor depot;

  @override
  State<PortalRidersTab> createState() => _PortalRidersTabState();
}

class _PortalRidersTabState extends State<PortalRidersTab> {
  List<Rider> _riders = const [];
  DistributorEarnings _earnings = DistributorEarnings.empty;
  CashReconciliation? _cash;

  /// Earlier days whose cash is still to confirm, so a receipt left over from
  /// a day nobody opened the report on is not lost behind the calendar.
  List<OpenCashDay> _openDays = const [];

  /// The business day the cash section shows; null is the server's today.
  DateTime? _day;

  bool _loading = true;
  bool _failed = false;
  String? _busyRiderId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final api = GazScope.of(context).distributorApi;
      final riders = await api.riders(widget.depot.id);
      final earnings = await api.earnings();
      final cash = await api.cashDay(widget.depot.id, day: _day);
      final openDays = await api.openCashDays(widget.depot.id);
      if (!mounted) return;
      setState(() {
        _riders = riders;
        _earnings = earnings;
        _cash = cash;
        _openDays = openDays;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  MarketStrings get _strings => MarketStrings(GazScope.of(context).language);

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
    final strings = _strings;
    final picked = await showOpenCashDaysDialog(
      context: context,
      days: _openDays,
      title: strings.cashOpenDaysTitle,
      help: strings.cashOpenDaysHelp,
      line: (day) => strings.cashOpenDayLine(
        fcfa(day.cashDueFcfa),
        day.ridersPending,
      ),
      closeLabel: strings.cancel,
    );
    if (picked == null || !mounted) return;
    await _reviewDay(picked);
  }

  Future<void> _setApproval(Rider rider, RiderApproval approval) async {
    setState(() => _busyRiderId = rider.id);
    try {
      await GazScope.of(context)
          .distributorApi
          .setRiderApproval(rider.id, approval);
      _toast(_strings.riderSaved);
      await _load();
    } catch (_) {
      _toast(_strings.saveFailed);
    } finally {
      if (mounted) setState(() => _busyRiderId = null);
    }
  }

  Future<void> _addRider() async {
    final draft = await showDialog<_RiderDraft>(
      context: context,
      builder: (_) => _RiderDialog(strings: _strings),
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.saveRider(
            distributorId: widget.depot.id,
            name: draft.name,
            phone: draft.phone,
            plate: draft.plate,
            city: widget.depot.city,
            usesApp: draft.usesApp,
            approvalStatus: RiderApproval.approved,
          );
      _toast(_strings.riderSaved);
      await _load();
    } catch (_) {
      _toast(_strings.saveFailed);
    }
  }

  /// Fixes a mistyped amount without touching the rider's receipt: the
  /// correction is filed beside it with the reason the depot typed.
  Future<void> _adjustHandover(RiderCashLine line) async {
    final handover = line.handover;
    if (handover == null) return;
    final strings = _strings;
    final draft = await showCashAdjustmentDialog(
      context: context,
      title: strings.cashAdjustTitle,
      body: strings.cashAdjustHelp,
      amountLabel: strings.cashAdjustAmount,
      reasonLabel: strings.cashAdjustReason,
      invalidMessage: strings.cashAdjustInvalid,
      cancelLabel: strings.cancel,
      saveLabel: strings.save,
      amountFcfa: line.handedOverFcfa,
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.adjustCashHandover(
            handoverId: handover.id,
            amountFcfa: draft.amountFcfa,
            reason: draft.reason,
          );
      _toast(strings.cashAdjusted);
      await _load();
    } catch (_) {
      _toast(strings.cashAdjustFailed);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    if (_loading) return const MarketLoading();
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.saveFailed, style: AppText.label),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _load, child: Text(strings.save)),
            ],
          ),
        ),
      );
    }

    final pending = [
      for (final rider in _riders)
        if (!rider.isApproved &&
            rider.approvalStatus == RiderApproval.pending)
          rider,
    ];
    final roster = [
      for (final rider in _riders)
        if (rider.isApproved || rider.approvalStatus == RiderApproval.suspended)
          rider,
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
        children: [
          MarketSectionTitle(title: strings.tabPortalRiders),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: strings.todayCod,
                  value: fcfa(_earnings.todayCashFcfa),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Stat(
                  label: strings.weekCod,
                  value: fcfa(_earnings.weekCashFcfa),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: strings.commissionOwed,
                  value: fcfa(_earnings.todayCommissionFcfa),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Stat(
                  label: strings.commissionWeek,
                  value: fcfa(_earnings.weekCommissionFcfa),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: strings.todayOrders,
                  value: '${_earnings.todayOrders}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Stat(
                  label: strings.pendingOrdersCount,
                  value: '${_earnings.pendingOrders}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          MarketSectionTitle(
            title: strings.cashReconciliation,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_openDays.isNotEmpty)
                  OpenCashDaysButton(
                    key: const ValueKey('portal-cash-open-days'),
                    label: strings.cashOpenDays(_openDays.length),
                    onPressed: _showOpenDays,
                  ),
                CashDayButton(
                  key: const ValueKey('portal-cash-day'),
                  day: _cash?.day ?? businessDayOf(DateTime.now()),
                  onPressed: _pickDay,
                ),
              ],
            ),
          ),
          if (_cash == null || _cash!.isEmpty)
            MarketCard(
              child: MarketEmpty(
                message: strings.noCashOn(
                  cashDayLabel(_cash?.day ?? businessDayOf(DateTime.now())),
                ),
              ),
            )
          else
            MarketCard(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: Column(
                children: [
                  if (_cash!.hasUnassigned)
                    Padding(
                      key: const ValueKey('portal-cash-unassigned'),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${strings.cashNoRider} · '
                              '${_cash!.unassignedOrders}',
                              style: AppText.label.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            fcfa(_cash!.unassignedDueFcfa),
                            style: AppText.price.copyWith(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  for (final line in _cash!.lines)
                    _CashLineRow(
                      line: line,
                      strings: strings,
                      onAdjust: line.isConfirmed
                          ? () => _adjustHandover(line)
                          : null,
                    ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          MarketSectionTitle(title: strings.pendingRiders),
          if (pending.isEmpty)
            MarketCard(child: MarketEmpty(message: strings.noPendingRiders))
          else
            for (final rider in pending)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _RiderRow(
                  rider: rider,
                  strings: strings,
                  busy: _busyRiderId == rider.id,
                  onApprove: () =>
                      _setApproval(rider, RiderApproval.approved),
                  onReject: () => _setApproval(rider, RiderApproval.rejected),
                ),
              ),
          const SizedBox(height: 16),
          MarketSectionTitle(
            title: strings.depotRiders,
            trailing: TextButton.icon(
              key: const ValueKey('portal-add-rider'),
              onPressed: _addRider,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(strings.addPhoneRider),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.flame,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (roster.isEmpty)
            MarketCard(child: MarketEmpty(message: strings.noDepotRiders))
          else
            for (final rider in roster)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _RiderRow(
                  rider: rider,
                  strings: strings,
                  busy: _busyRiderId == rider.id,
                  onApprove: rider.approvalStatus == RiderApproval.suspended
                      ? () => _setApproval(rider, RiderApproval.approved)
                      : null,
                  onSuspend: rider.approvalStatus == RiderApproval.suspended
                      ? null
                      : () => _setApproval(rider, RiderApproval.suspended),
                ),
              ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(fontSize: 10),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: AppText.price.copyWith(fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _CashLineRow extends StatelessWidget {
  const _CashLineRow({
    required this.line,
    required this.strings,
    this.onAdjust,
  });

  final RiderCashLine line;
  final MarketStrings strings;

  /// Opens the correction for a confirmed receipt. Null while the rider is
  /// still to hand over, because there is nothing filed to correct.
  final VoidCallback? onAdjust;

  @override
  Widget build(BuildContext context) {
    final confirmed = line.isConfirmed;
    final handover = line.handover;
    final adjustments =
        handover?.adjustments ?? const <CashHandoverAdjustment>[];
    final variance = line.varianceFcfa;
    final color = !confirmed
        ? AppColors.inkMuted
        : variance == 0
            ? AppColors.cashGreenDeep
            : variance < 0
                ? const Color(0xFFB3261E)
                : const Color(0xFF8A5A00);
    final label = !confirmed
        ? strings.cashAwaiting
        : variance == 0
            ? strings.cashBalanced
            : variance < 0
                ? strings.cashShort(fcfa(-variance))
                : strings.cashOver(fcfa(variance));
    return Padding(
      key: ValueKey('portal-cash-${line.riderId}'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.riderName.isEmpty ? '—' : line.riderName,
                  style: AppText.cardTitle.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 2),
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
                      key: ValueKey('portal-cash-adjust-${line.riderId}'),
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
          MarketChip(
            label: label,
            color: color,
            background: AppColors.canvas,
          ),
        ],
      ),
    );
  }
}

class _RiderRow extends StatelessWidget {
  const _RiderRow({
    required this.rider,
    required this.strings,
    required this.busy,
    this.onApprove,
    this.onReject,
    this.onSuspend,
  });

  final Rider rider;
  final MarketStrings strings;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onSuspend;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.flameSoft,
                child: Text(
                  rider.initials,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.flame,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rider.name,
                      style: AppText.cardTitle.copyWith(fontSize: 12.5),
                    ),
                    Text(
                      '${rider.plateNumber} · +237 ${rider.phone.replaceFirst('+237', '')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              MarketChip(
                label: rider.usesApp
                    ? strings.riderUsesApp
                    : strings.riderPhoneOnly,
                background: AppColors.canvas,
              ),
            ],
          ),
          if (rider.approvalStatus == RiderApproval.pending) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      key: ValueKey('reject-rider-${rider.id}'),
                      onPressed: busy ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: const Color(0xFFB3261E),
                        textStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(strings.reject),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: FilledButton(
                      key: ValueKey('approve-rider-${rider.id}'),
                      onPressed: busy ? null : onApprove,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.flame,
                        padding: EdgeInsets.zero,
                        textStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(strings.approve),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (onSuspend != null ||
              rider.approvalStatus == RiderApproval.suspended) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: ValueKey('suspend-rider-${rider.id}'),
                onPressed: busy
                    ? null
                    : (rider.approvalStatus == RiderApproval.suspended
                        ? () => onApprove?.call()
                        : onSuspend),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkMuted,
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  rider.approvalStatus == RiderApproval.suspended
                      ? strings.reinstate
                      : strings.suspend,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RiderDraft {
  const _RiderDraft({
    required this.name,
    required this.phone,
    required this.plate,
    required this.usesApp,
  });

  final String name;
  final String phone;
  final String plate;
  final bool usesApp;
}

class _RiderDialog extends StatefulWidget {
  const _RiderDialog({required this.strings});

  final MarketStrings strings;

  @override
  State<_RiderDialog> createState() => _RiderDialogState();
}

class _RiderDialogState extends State<_RiderDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _plate = TextEditingController();
  bool _usesApp = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _plate.dispose();
    super.dispose();
  }

  void _save() {
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_name.text.trim().length < 2 ||
        digits.length != 9 ||
        _plate.text.trim().isEmpty) {
      setState(() => _error = widget.strings.invalidValue);
      return;
    }
    Navigator.of(context).pop(
      _RiderDraft(
        name: _name.text,
        phone: digits,
        plate: _plate.text,
        usesApp: _usesApp,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(strings.addPhoneRider),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('rider-name'),
              controller: _name,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.riderName,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('rider-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.riderPhone,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('rider-plate'),
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.riderPlate,
                isDense: true,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _usesApp,
              onChanged: (value) => setState(() => _usesApp = value),
              title: Text(
                _usesApp ? strings.riderUsesApp : strings.riderPhoneOnly,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB3261E),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            GazScope.of(context).t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('save-rider'),
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.save),
        ),
      ],
    );
  }
}
