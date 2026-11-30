import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/support_ticket.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';

/// Opens the "Report a problem" sheet for [order].
///
/// Works for an active or a finished order. The ticket carries the order id,
/// its short code, the depot and the customer's contact number; the database
/// verifies the caller owns the order before storing it.
Future<bool?> showReportOrderIssueSheet(BuildContext context, Order order) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReportOrderIssueSheet(order: order),
    );

class _ReportOrderIssueSheet extends StatefulWidget {
  const _ReportOrderIssueSheet({required this.order});

  final Order order;

  @override
  State<_ReportOrderIssueSheet> createState() => _ReportOrderIssueSheetState();
}

class _ReportOrderIssueSheetState extends State<_ReportOrderIssueSheet> {
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  SupportCategory? _category;
  String? _error;
  bool _busy = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final state = GazScope.of(context);
    // Prefill with the order's contact number so a report always carries a
    // callback, even for a guest who never saved a profile.
    final number = state.paymentPhone.isNotEmpty
        ? state.paymentPhone
        : widget.order.customerPhone;
    _phone.text = PaymentPhone.pretty(number);
  }

  @override
  void dispose() {
    _notes.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final state = GazScope.of(context);
    final t = state.t;
    final messenger = ScaffoldMessenger.of(context);
    final notes = _notes.text.trim();
    final digits = PaymentPhone.normalize(_phone.text);

    if (_category == null) {
      setState(() => _error = t.reportCategoryRequired);
      return;
    }
    if (!PaymentPhone.isCameroonNumber(digits)) {
      setState(() => _error = t.reportContactInvalid);
      return;
    }
    if (notes.isEmpty) {
      setState(() => _error = t.reportNotesRequired);
      return;
    }

    final draft = SupportTicketDraft(
      orderId: widget.order.id,
      orderCode: widget.order.code,
      distributorId: widget.order.distributorId,
      depotName: state.depotNameFor(widget.order.distributorId),
      customerName: state.customerName,
      customerPhone: digits,
      category: _category!,
      notes: notes,
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.submitSupportTicket(draft);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.supportReportSent)));
    } catch (error) {
      debugPrint('GazDirect: report failed ($error)');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.supportReportFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final order = widget.order;
    final depot = state.depotNameFor(order.distributorId);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        key: const ValueKey('report-issue-sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t.reportProblemTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  order.hasGas ? order.itemLabel : t.extrasOnly,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.attach_file_rounded,
                        size: 15,
                        color: AppColors.inkMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t.reportAttachments(order.code, depot),
                          maxLines: 2,
                          style: AppText.label.copyWith(fontSize: 10.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(t.reportCategoryTitle, style: AppText.cardTitle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in SupportCategory.values)
                      ChoiceChip(
                        key: ValueKey('report-category-${category.id}'),
                        label: Text(t.supportCategoryLabel(category)),
                        selected: _category == category,
                        onSelected: (_) {
                          setState(() {
                            _category = category;
                            _error = null;
                          });
                        },
                        backgroundColor: AppColors.canvas,
                        selectedColor: AppColors.flameSoft,
                        side: BorderSide(
                          color: _category == category
                              ? AppColors.flame
                              : AppColors.line,
                        ),
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _category == category
                              ? AppColors.flame
                              : AppColors.ink,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(t.reportNotesTitle, style: AppText.cardTitle),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('report-notes'),
                  controller: _notes,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: t.reportNotesHint,
                    hintStyle: AppText.label,
                    filled: true,
                    fillColor: AppColors.canvas,
                    counterStyle: AppText.label.copyWith(fontSize: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(t.reportContactTitle, style: AppText.cardTitle),
                const SizedBox(height: 2),
                Text(t.reportContactHelper, style: AppText.label),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('report-phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: AppColors.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: t.profilePhoneHint,
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.canvas,
                    prefixIcon: const Icon(
                      Icons.phone_iphone_rounded,
                      size: 19,
                      color: AppColors.inkMuted,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    key: const ValueKey('report-error'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB42318),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    key: const ValueKey('report-submit'),
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : Text(
                            t.reportSubmit,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t.reportProblemIntro,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(fontSize: 10.5, height: 1.35),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
