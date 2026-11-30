import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// What the depot typed to correct a confirmed handover.
class CashAdjustmentDraft {
  const CashAdjustmentDraft({required this.amountFcfa, required this.reason});

  final int amountFcfa;
  final String reason;
}

/// Asks for the amount a handover should hold and why it changed.
///
/// The rider's receipt is never rewritten: the depot files a correction beside
/// it, so the amount it was confirmed at stays on the record.
Future<CashAdjustmentDraft?> showCashAdjustmentDialog({
  required BuildContext context,
  required String title,
  required String body,
  required String amountLabel,
  required String reasonLabel,
  required String invalidMessage,
  required String cancelLabel,
  required String saveLabel,
  required int amountFcfa,
}) {
  return showDialog<CashAdjustmentDraft>(
    context: context,
    builder: (_) => _CashAdjustmentDialog(
      title: title,
      body: body,
      amountLabel: amountLabel,
      reasonLabel: reasonLabel,
      invalidMessage: invalidMessage,
      cancelLabel: cancelLabel,
      saveLabel: saveLabel,
      amountFcfa: amountFcfa,
    ),
  );
}

class _CashAdjustmentDialog extends StatefulWidget {
  const _CashAdjustmentDialog({
    required this.title,
    required this.body,
    required this.amountLabel,
    required this.reasonLabel,
    required this.invalidMessage,
    required this.cancelLabel,
    required this.saveLabel,
    required this.amountFcfa,
  });

  final String title;
  final String body;
  final String amountLabel;
  final String reasonLabel;
  final String invalidMessage;
  final String cancelLabel;
  final String saveLabel;
  final int amountFcfa;

  @override
  State<_CashAdjustmentDialog> createState() => _CashAdjustmentDialogState();
}

class _CashAdjustmentDialogState extends State<_CashAdjustmentDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: '${widget.amountFcfa}',
  );
  final TextEditingController _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final reason = _reason.text.trim();
    // The same rules the database function applies, so a no-op is caught here
    // instead of coming back as a failed save.
    if (amount == null || amount == widget.amountFcfa || reason.length < 4) {
      setState(() => _error = widget.invalidMessage);
      return;
    }
    Navigator.of(context).pop(
      CashAdjustmentDraft(amountFcfa: amount, reason: reason),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.body,
              style: AppText.label.copyWith(height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('cash-adjust-amount'),
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: widget.amountLabel,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('cash-adjust-reason'),
              controller: _reason,
              maxLength: 280,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: widget.reasonLabel,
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
            widget.cancelLabel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('cash-adjust-save'),
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}
