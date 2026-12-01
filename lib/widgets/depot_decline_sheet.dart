import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/order_decline.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The reason a depot picked, plus the note it wrote for the customer.
class DepotDeclineChoice {
  const DepotDeclineChoice(this.reason, this.note);

  final DepotDeclineReason reason;
  final String note;
}

/// Asks the depot why it is turning an incoming order down. A preset reason is
/// enough; "Other reason" needs a note of its own so the customer is never left
/// with a bare refusal.
Future<DepotDeclineChoice?> showDepotDeclineSheet(BuildContext context) {
  final strings = MarketStrings(GazScope.of(context).language);
  return showModalBottomSheet<DepotDeclineChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _DepotDeclineSheet(strings: strings),
  );
}

class _DepotDeclineSheet extends StatefulWidget {
  const _DepotDeclineSheet({required this.strings});

  final MarketStrings strings;

  @override
  State<_DepotDeclineSheet> createState() => _DepotDeclineSheetState();
}

class _DepotDeclineSheetState extends State<_DepotDeclineSheet> {
  DepotDeclineReason _reason = DepotDeclineReason.outOfStock;
  final TextEditingController _note = TextEditingController();
  bool _noteMissing = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final written = _note.text.trim();
    if (_reason == DepotDeclineReason.other && written.length < 4) {
      setState(() => _noteMissing = true);
      return;
    }
    Navigator.of(context).pop(DepotDeclineChoice(_reason, written));
  }

  String _label(DepotDeclineReason reason) => switch (reason) {
        DepotDeclineReason.outOfStock => widget.strings.declineOutOfStock,
        DepotDeclineReason.closingSoon => widget.strings.declineClosingSoon,
        DepotDeclineReason.noRider => widget.strings.declineNoRider,
        DepotDeclineReason.other => widget.strings.declineOther,
      };

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.declineReasonTitle, style: AppText.sectionTitle),
              const SizedBox(height: 6),
              Text(strings.declineReasonHelp, style: AppText.label),
              const SizedBox(height: 12),
              for (final reason in DepotDeclineReason.values)
                _ReasonTile(
                  key: ValueKey('decline-reason-${reason.code}'),
                  label: _label(reason),
                  selected: _reason == reason,
                  onTap: () => setState(() {
                    _reason = reason;
                    _noteMissing = false;
                  }),
                ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('decline-note'),
                controller: _note,
                maxLength: 280,
                maxLines: 2,
                style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                decoration: InputDecoration(
                  labelText: strings.declineNoteLabel,
                  hintText: strings.declineNoteHint,
                  errorText: _noteMissing ? strings.declineNoteRequired : null,
                ),
                onChanged: (_) {
                  if (_noteMissing) setState(() => _noteMissing = false);
                },
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('decline-cancel'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(strings.cancelShort),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('decline-submit'),
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB42318),
                      ),
                      child: Text(strings.declineSubmit),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReasonTile extends StatelessWidget {
  const _ReasonTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? AppColors.flame : AppColors.white,
                border: Border.all(
                  color: selected ? AppColors.flame : AppColors.line,
                  width: 2,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 13, color: AppColors.white)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
