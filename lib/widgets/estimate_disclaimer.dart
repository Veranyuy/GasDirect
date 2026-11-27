import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The estimate terms, written once so the survey and the Home gauge can never
/// drift apart. [compact] is used for the in-flow notice; the sheet uses the
/// larger type.
class EstimateDisclaimer extends StatelessWidget {
  const EstimateDisclaimer({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: compact ? 22 : 26,
              height: compact ? 22 : 26,
              decoration: const BoxDecoration(
                color: AppColors.flameSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.info_outline_rounded,
                size: compact ? 13 : 15,
                color: AppColors.flame,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.estimateDisclaimerTitle,
                style: TextStyle(
                  fontSize: compact ? 12.5 : 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 8 : 12),
        Text(
          t.estimateDisclaimerBody,
          style: TextStyle(
            fontSize: compact ? 10.5 : 12.5,
            height: 1.45,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// Read-anytime version of the estimate terms, opened from the survey header
/// and the info reference on the Home gauge.
class EstimateDisclaimerSheet extends StatelessWidget {
  const EstimateDisclaimerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.white,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const EstimateDisclaimerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // A long French notice on a short phone still scrolls inside the sheet.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
          child: Column(
            key: const ValueKey('estimate-disclaimer-sheet'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const EstimateDisclaimer(),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t.done),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
