import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/rider_service.dart';
import '../l10n/gaz_strings.dart';
import '../models/cash_reconciliation.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// The rider's end-of-day handover: the cash they owe for delivered cash
/// orders, and the single confirmation that settles the day with the depot.
///
/// The amount defaults to the cash due because most riders hand over exactly
/// that; anything else is recorded as a variance the depot can follow up.
class CashHandoverCard extends StatefulWidget {
  const CashHandoverCard({super.key, required this.day, this.onChanged});

  final RiderCashDay day;

  /// Called after a handover is confirmed so the caller can reload its day.
  final VoidCallback? onChanged;

  @override
  State<CashHandoverCard> createState() => _CashHandoverCardState();
}

class _CashHandoverCardState extends State<CashHandoverCard> {
  bool _busy = false;

  Future<void> _confirm() async {
    final state = GazScope.of(context);
    final draft = await showDialog<_HandoverDraft>(
      context: context,
      builder: (_) =>
          _HandoverDialog(dueFcfa: widget.day.cashDueFcfa, strings: state.t),
    );
    if (draft == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await state.riderConfirmCashHandover(
        amountFcfa: draft.amountFcfa,
        note: draft.note,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(state.t.riderCashDone);
      widget.onChanged?.call();
    } on RiderException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(switch (error.failure) {
        RiderFailure.rejected => state.t.riderCashAlready,
        RiderFailure.invalid => state.t.riderCashInvalidAmount,
        RiderFailure.notSignedIn ||
        RiderFailure.notApproved ||
        RiderFailure.alreadyRegistered ||
        RiderFailure.unavailable => state.t.riderCashFailed,
      });
    } catch (error) {
      debugPrint('GazDirect: cash handover failed ($error)');
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(state.t.riderCashFailed);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.day.isEmpty) return const SizedBox.shrink();
    final t = GazScope.of(context).t;
    final day = widget.day;
    final handover = day.handover;

    final color = switch (day.varianceState) {
      CashVarianceState.balanced => AppColors.cashGreenDeep,
      CashVarianceState.short => const Color(0xFFB3261E),
      CashVarianceState.over => const Color(0xFF8A5A00),
      CashVarianceState.unconfirmed => AppColors.inkMuted,
    };
    final background = switch (day.varianceState) {
      CashVarianceState.balanced => AppColors.cashGreen,
      CashVarianceState.short => const Color(0xFFFDE7E5),
      CashVarianceState.over => const Color(0xFFFFF4D6),
      CashVarianceState.unconfirmed => AppColors.canvas,
    };
    final chip = switch (day.varianceState) {
      CashVarianceState.balanced => t.riderCashBalanced,
      CashVarianceState.short => t.riderCashShort(fcfa(-day.varianceFcfa)),
      CashVarianceState.over => t.riderCashOver(fcfa(day.varianceFcfa)),
      CashVarianceState.unconfirmed => t.riderCashAwaiting,
    };

    return Container(
      key: const ValueKey('cash-handover-card'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 18,
                color: AppColors.inkMuted,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(t.riderCashTitle, style: AppText.cardTitle)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  chip,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t.riderCashHint,
            style: AppText.label.copyWith(fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _CashFigure(
                  label: t.riderCashDue,
                  value: fcfa(day.cashDueFcfa),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CashFigure(
                  label: t.riderCashHanded,
                  value: day.isConfirmed ? fcfa(day.handedOverFcfa) : '—',
                ),
              ),
            ],
          ),
          if (day.dueDrifted) ...[
            const SizedBox(height: 8),
            Row(
              key: const ValueKey('cash-due-drift'),
              children: [
                const Icon(
                  Icons.compare_arrows_rounded,
                  size: 15,
                  color: AppColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t.riderCashDueChanged(
                      fcfa(day.confirmedDueFcfa),
                      fcfa(day.cashDueFcfa),
                    ),
                    style: AppText.label.copyWith(fontSize: 10.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          if (handover != null && handover.isAdjusted) ...[
            const SizedBox(height: 8),
            Row(
              key: const ValueKey('cash-handover-corrected'),
              children: [
                const Icon(
                  Icons.edit_note_rounded,
                  size: 15,
                  color: AppColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t.riderCashAdjusted(
                      fcfa(handover.amountFcfa),
                      fcfa(day.handedOverFcfa),
                      handover.adjustments.last.reason,
                      handover.adjustments.last.by,
                    ),
                    style: AppText.label.copyWith(fontSize: 10.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (day.isConfirmed)
            Row(
              children: [
                Icon(
                  day.isSettled
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    chip,
                    style: AppText.label.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            )
          else
            SizedBox(
              height: 46,
              child: FilledButton(
                key: const ValueKey('cash-handover-open'),
                onPressed: _busy ? null : _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(t.riderCashConfirm),
              ),
            ),
        ],
      ),
    );
  }
}

class _CashFigure extends StatelessWidget {
  const _CashFigure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label.copyWith(fontSize: 10.5)),
          const SizedBox(height: 3),
          Text(value, style: AppText.price.copyWith(fontSize: 16)),
        ],
      ),
    );
  }
}

class _HandoverDraft {
  const _HandoverDraft(this.amountFcfa, this.note);

  final int amountFcfa;
  final String note;
}

class _HandoverDialog extends StatefulWidget {
  const _HandoverDialog({required this.dueFcfa, required this.strings});

  final int dueFcfa;
  final GazStrings strings;

  @override
  State<_HandoverDialog> createState() => _HandoverDialogState();
}

class _HandoverDialogState extends State<_HandoverDialog> {
  late final TextEditingController _amount;
  final TextEditingController _note = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: '${widget.dueFcfa}');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (amount == null) {
      setState(() => _error = widget.strings.riderCashInvalidAmount);
      return;
    }
    Navigator.of(context).pop(_HandoverDraft(amount, _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(strings.riderCashTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.riderCashDialogBody,
              style: AppText.label.copyWith(height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('cash-handover-amount'),
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.riderCashAmount,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('cash-handover-note'),
              controller: _note,
              maxLength: 120,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.riderCashNote,
                isDense: true,
                counterText: '',
              ),
            ),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB3261E),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            strings.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('cash-handover-submit'),
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.riderCashConfirm),
        ),
      ],
    );
  }
}
