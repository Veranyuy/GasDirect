import 'package:flutter/material.dart';

import '../data/gas_repository.dart';
import '../models/order.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Asks the customer to score the depot — and the rider, when one carried the
/// order — once the delivery is done.
///
/// The database keeps one review per order; this sheet only collects it and
/// explains a refusal. Call it from any screen that shows a delivered order.
Future<void> showRateOrderSheet(BuildContext context, Order order) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RateOrderSheet(order: order),
  );
}

class _RateOrderSheet extends StatefulWidget {
  const _RateOrderSheet({required this.order});

  final Order order;

  @override
  State<_RateOrderSheet> createState() => _RateOrderSheetState();
}

class _RateOrderSheetState extends State<_RateOrderSheet> {
  final TextEditingController _comment = TextEditingController();
  int _depotRating = 0;
  int _riderRating = 0;
  bool _busy = false;

  /// The order carried no rider, so there is nobody else to score.
  bool get _hasRider => widget.order.riderId != null;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final state = GazScope.of(context);
    final t = state.t;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await state.submitReview(
        widget.order,
        depotRating: _depotRating,
        riderRating: _riderRating == 0 ? null : _riderRating,
        comment: _comment.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.rateThanks)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final already = error is ReviewException && error.alreadyReviewed;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(already ? t.rateAlready : t.rateFailed)),
        );
      // A duplicate can never succeed later, so do not leave the sheet open
      // inviting another tap.
      if (already) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final rider = widget.order.rider;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        key: const ValueKey('rate-order-sheet'),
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
                  t.rateOrderTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.order.code} · ${widget.order.itemLabel}',
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(fontSize: 11.5),
                ),
                const SizedBox(height: 16),
                _Stars(
                  keyPrefix: 'rate-depot',
                  label: t.rateDepot,
                  value: _depotRating,
                  onChanged: (value) => setState(() => _depotRating = value),
                ),
                if (_hasRider) ...[
                  const SizedBox(height: 10),
                  _Stars(
                    keyPrefix: 'rate-rider',
                    label: rider == null || rider.name.isEmpty
                        ? t.rateRider
                        : '${t.rateRider} · ${rider.name}',
                    value: _riderRating,
                    onChanged: (value) => setState(() => _riderRating = value),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('rate-order-comment'),
                  controller: _comment,
                  maxLength: 500,
                  maxLines: 3,
                  minLines: 1,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: t.rateCommentHint,
                    filled: true,
                    fillColor: AppColors.canvas,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    key: const ValueKey('rate-order-submit'),
                    onPressed: _busy || _depotRating == 0 ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.flame,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(t.rateSubmit),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Five tap targets; the label sits on its own line so a rider name can never
/// squeeze the stars off a narrow phone.
class _Stars extends StatelessWidget {
  const _Stars({
    required this.keyPrefix,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String keyPrefix;
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  key: ValueKey('$keyPrefix-$star'),
                  onPressed: () => onChanged(star),
                  tooltip: '$star',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  constraints: const BoxConstraints.tightFor(
                    width: 38,
                    height: 38,
                  ),
                  icon: Icon(
                    star <= value
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 26,
                    color: star <= value
                        ? const Color(0xFFE9A93B)
                        : AppColors.inkMuted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
