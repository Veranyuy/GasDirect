import 'package:flutter/material.dart';

import '../models/usage_survey.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Opt-in setup for the smart gas gauge: cooking frequency, cylinder size,
/// household size and the last refill anchor. Skipping leaves no survey
/// behind, which is what keeps the gauge off Home.
class UsageSurveyScreen extends StatefulWidget {
  const UsageSurveyScreen({super.key});

  @override
  State<UsageSurveyScreen> createState() => _UsageSurveyScreenState();
}

class _UsageSurveyScreenState extends State<UsageSurveyScreen> {
  bool _ready = false;
  bool _existing = false;
  CookingFrequency _frequency = CookingFrequency.regular;
  double _sizeKg = 12.5;
  int _household = 4;
  int _daysAgo = 0;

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
      _daysAgo = _daysSince(survey.lastRefillAt);
      return;
    }
    // A first setup borrows the last delivered refill when there is one.
    final refills = state.orders.where((order) => order.quantity > 0);
    final last = refills.isEmpty ? null : refills.first;
    if (last != null) {
      if (UsageSurvey.cylinderSizes.contains(last.sizeKg)) {
        _sizeKg = last.sizeKg;
      }
      _daysAgo = _daysSince(last.createdAt);
    } else if (state.products.isNotEmpty &&
        UsageSurvey.cylinderSizes.contains(state.selectedProduct.sizeKg)) {
      _sizeKg = state.selectedProduct.sizeKg;
    }
  }

  static int _daysSince(DateTime date) {
    final days = DateTime.now().difference(date).inDays;
    return days.clamp(0, 45);
  }

  UsageSurvey get _draft => UsageSurvey(
        frequency: _frequency,
        sizeKg: _sizeKg,
        householdSize: _household,
        lastRefillAt: DateTime.now().subtract(Duration(days: _daysAgo)),
      );

  Future<void> _save() async {
    final state = GazScope.of(context);
    await state.saveUsageSurvey(_draft);
    if (!mounted) return;
    Navigator.of(context).pop(true);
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
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(t.surveyTitle, style: AppText.screenTitle),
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
            const SizedBox(height: 12),
            _Section(
              title: t.surveyLastRefill,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _daysAgo == 0
                        ? t.surveyRefilledToday
                        : t.surveyRefilledDaysAgo(_daysAgo),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: AppColors.flame,
                      inactiveTrackColor: AppColors.line,
                      thumbColor: AppColors.flame,
                      overlayColor: AppColors.flame.withValues(alpha: 0.12),
                      trackHeight: 3,
                    ),
                    child: Slider(
                      key: const ValueKey('survey-refill-slider'),
                      value: _daysAgo.toDouble(),
                      min: 0,
                      max: 45,
                      divisions: 45,
                      label: _daysAgo == 0
                          ? t.surveyRefilledToday
                          : t.surveyRefilledDaysAgo(_daysAgo),
                      onChanged: (value) =>
                          setState(() => _daysAgo = value.round()),
                    ),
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
            const SizedBox(height: 16),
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
              onPressed: () => Navigator.of(context).pop(),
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
      color: enabled ? AppColors.canvas : AppColors.canvas.withValues(alpha: 0.5),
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
