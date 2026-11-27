import 'package:flutter/material.dart';

import '../models/usage_survey.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/estimate_disclaimer.dart';

/// Opt-in setup for the smart gas gauge.
///
/// Three questions only — cooking frequency, cylinder size and household size.
/// The refill anchor is taken from the last delivered order (or now on a first
/// setup), so the survey never asks the customer to remember a date.
class UsageSurveyScreen extends StatefulWidget {
  const UsageSurveyScreen({super.key, this.autoPrompt = false});

  /// True when shown by the first-launch prompt, which changes the skip copy
  /// and keeps the back gesture from re-prompting on every launch.
  final bool autoPrompt;

  @override
  State<UsageSurveyScreen> createState() => _UsageSurveyScreenState();
}

class _UsageSurveyScreenState extends State<UsageSurveyScreen> {
  bool _ready = false;
  bool _existing = false;
  CookingFrequency _frequency = CookingFrequency.regular;
  double _sizeKg = 12.5;
  int _household = 4;
  DateTime _anchor = DateTime.now();

  /// The estimate terms must be accepted once; editing an existing survey
  /// keeps the acknowledgment the customer already gave.
  bool _acknowledged = false;
  bool _showAckError = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final state = GazScope.of(context);
    final survey = state.usageSurvey;
    _existing = survey != null;
    if (survey != null) {
      _frequency = survey.frequency;
      _sizeKg = survey.sizeKg;
      _household = survey.householdSize;
      _anchor = survey.lastRefillAt;
      _acknowledged = true;
      return;
    }
    // A first setup borrows the last delivered refill when there is one.
    final refills = state.orders.where((order) => order.quantity > 0);
    final last = refills.isEmpty ? null : refills.first;
    if (last != null) {
      _anchor = last.createdAt;
      if (UsageSurvey.cylinderSizes.contains(last.sizeKg)) {
        _sizeKg = last.sizeKg;
      }
    } else if (state.products.isNotEmpty &&
        UsageSurvey.cylinderSizes.contains(state.selectedProduct.sizeKg)) {
      _sizeKg = state.selectedProduct.sizeKg;
    }
  }

  UsageSurvey get _draft => UsageSurvey(
        frequency: _frequency,
        sizeKg: _sizeKg,
        householdSize: _household,
        lastRefillAt: _anchor,
      );

  Future<void> _save() async {
    if (!_acknowledged) {
      setState(() => _showAckError = true);
      return;
    }
    final state = GazScope.of(context);
    await state.saveUsageSurvey(_draft);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _skip() async {
    final state = GazScope.of(context);
    // Skipping a first setup is remembered; closing an existing survey is not.
    if (!_existing) await state.dismissUsageSurveyPrompt();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _turnOff() async {
    final state = GazScope.of(context);
    await state.clearUsageSurvey();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final estimate = GasDepletion.estimate(_draft, DateTime.now());

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Row(
              children: [
                if (!widget.autoPrompt)
                  IconButton(
                    key: const ValueKey('survey-back'),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 38,
                      height: 38,
                    ),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: AppColors.ink,
                      size: 21,
                    ),
                  )
                else
                  const SizedBox(width: 4),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t.surveyTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.screenTitle,
                  ),
                ),
                IconButton(
                  key: const ValueKey('survey-disclaimer-info'),
                  onPressed: () => EstimateDisclaimerSheet.show(context),
                  tooltip: t.estimateDisclaimerReview,
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints.tightFor(width: 34, height: 34),
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    size: 19,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              t.surveyIntro,
              style: AppText.label.copyWith(height: 1.45),
            ),
            const SizedBox(height: 16),
            _Section(
              title: t.surveyCooking,
              child: Column(
                children: [
                  _FrequencyTile(
                    frequency: CookingFrequency.light,
                    title: t.surveyCookingLight,
                    body: t.surveyCookingLightBody,
                    selected: _frequency == CookingFrequency.light,
                    onTap: () => setState(
                      () => _frequency = CookingFrequency.light,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _FrequencyTile(
                    frequency: CookingFrequency.regular,
                    title: t.surveyCookingRegular,
                    body: t.surveyCookingRegularBody,
                    selected: _frequency == CookingFrequency.regular,
                    onTap: () => setState(
                      () => _frequency = CookingFrequency.regular,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _FrequencyTile(
                    frequency: CookingFrequency.heavy,
                    title: t.surveyCookingHeavy,
                    body: t.surveyCookingHeavyBody,
                    selected: _frequency == CookingFrequency.heavy,
                    onTap: () => setState(
                      () => _frequency = CookingFrequency.heavy,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: t.surveyCylinder,
              child: Row(
                children: [
                  for (final size in UsageSurvey.cylinderSizes) ...[
                    Expanded(
                      child: _SizeChoice(
                        size: size,
                        selected: _sizeKg == size,
                        onTap: () => setState(() => _sizeKg = size),
                      ),
                    ),
                    if (size != UsageSurvey.cylinderSizes.last)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: t.surveyHousehold,
              child: Row(
                children: [
                  _StepButton(
                    key: const ValueKey('survey-household-minus'),
                    icon: Icons.remove_rounded,
                    onTap: _household > 1
                        ? () => setState(() => _household--)
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      t.surveyHouseholdValue(_household),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  _StepButton(
                    key: const ValueKey('survey-household-plus'),
                    icon: Icons.add_rounded,
                    onTap: _household < 12
                        ? () => setState(() => _household++)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.auto_graph_rounded,
                    size: 18,
                    color: AppColors.flame,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.surveyEstimate(estimate.daysLeft.round()),
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _DisclaimerNotice(
              acknowledged: _acknowledged,
              highlight: _showAckError,
              onChanged: (value) => setState(() {
                _acknowledged = value;
                if (value) _showAckError = false;
              }),
            ),
            if (_showAckError) ...[
              const SizedBox(height: 8),
              Row(
                key: const ValueKey('survey-disclaimer-error'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: Color(0xFFB3261E),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      t.estimateDisclaimerRequired,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB3261E),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 52,
              child: FilledButton(
                key: const ValueKey('survey-save'),
                onPressed: _save,
                child: Text(t.surveySave),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              key: const ValueKey('survey-skip'),
              onPressed: _skip,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkMuted,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(t.surveySkip),
            ),
            if (_existing)
              TextButton(
                key: const ValueKey('survey-turn-off'),
                onPressed: _turnOff,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFB3261E),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(t.surveyTurnOff),
              ),
          ],
        ),
      ),
    );
  }
}

class _DisclaimerNotice extends StatelessWidget {
  const _DisclaimerNotice({
    required this.acknowledged,
    required this.highlight,
    required this.onChanged,
  });

  final bool acknowledged;
  final bool highlight;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      key: const ValueKey('survey-disclaimer'),
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlight ? const Color(0xFFE3A8A2) : AppColors.line,
          width: highlight ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EstimateDisclaimer(compact: true),
          const SizedBox(height: 4),
          InkWell(
            key: const ValueKey('survey-disclaimer-ack'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => onChanged(!acknowledged),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                      key: const ValueKey('survey-disclaimer-check'),
                      value: acknowledged,
                      onChanged: (value) => onChanged(value ?? false),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      activeColor: AppColors.flame,
                      side: BorderSide(
                        color: highlight
                            ? const Color(0xFFB3261E)
                            : AppColors.inkFaint,
                        width: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      t.estimateDisclaimerAck,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.cardTitle.copyWith(fontSize: 13.5)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _FrequencyTile extends StatelessWidget {
  const _FrequencyTile({
    required this.frequency,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
  });

  final CookingFrequency frequency;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.flameSoft : AppColors.canvas,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        key: ValueKey('survey-cooking-${frequency.id}'),
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? AppColors.flame : AppColors.line,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 17,
                color: selected ? AppColors.flame : AppColors.inkFaint,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      body,
                      style: const TextStyle(
                        fontSize: 10.5,
                        height: 1.3,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SizeChoice extends StatelessWidget {
  const _SizeChoice({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = size == size.roundToDouble()
        ? size.toStringAsFixed(0)
        : size.toStringAsFixed(1);
    return Material(
      color: selected ? AppColors.ink : AppColors.canvas,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('survey-size-$label'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Text(
            '$label kg',
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.white : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color:
          enabled ? AppColors.canvas : AppColors.canvas.withValues(alpha: 0.5),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.line),
          ),
          child: Icon(
            icon,
            size: 18,
            color: enabled ? AppColors.ink : AppColors.inkFaint,
          ),
        ),
      ),
    );
  }
}
