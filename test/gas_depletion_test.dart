import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/usage_survey.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/usage_survey_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _clock = DateTime(2026, 11, 27, 9);

UsageSurvey _survey({
  DateTime? refill,
  double sizeKg = 12.5,
  int household = 4,
  CookingFrequency frequency = CookingFrequency.regular,
}) =>
    UsageSurvey(
      frequency: frequency,
      sizeKg: sizeKg,
      householdSize: household,
      lastRefillAt: refill ?? _clock,
    );

Future<AppState> _stateWith(UsageSurvey? survey) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(clock: () => _clock);
  if (survey != null) await state.saveUsageSurvey(survey);
  return state;
}

Future<void> _pumpHome(
  WidgetTester tester,
  AppState state, {
  Size size = const Size(360, 800),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: HomeScreen()),
      ),
    ),
  );
}

void main() {
  group('depletion estimate', () {
    test('a fresh refill starts full and declines with the calendar', () {
      final fresh = GasDepletion.estimate(_survey(), _clock);
      expect(fresh.fraction, 1);
      expect(fresh.percent, 100);
      expect(fresh.daysLeft, closeTo(12.5 / 0.42, 0.01));
      expect(fresh.level, GasLevel.healthy);
      expect(fresh.projection.first, 1);

      final later = GasDepletion.estimate(
        _survey(refill: _clock.subtract(const Duration(days: 21))),
        _clock,
      );
      expect(later.fraction, lessThan(0.4));
      expect(later.fraction, greaterThan(0.2));
      expect(later.level, GasLevel.warning);
    });

    test('an empty cylinder clamps to zero instead of going negative', () {
      final empty = GasDepletion.estimate(
        _survey(
          refill: _clock.subtract(const Duration(days: 60)),
          sizeKg: 6,
          household: 6,
          frequency: CookingFrequency.heavy,
        ),
        _clock,
      );
      expect(empty.fraction, 0);
      expect(empty.daysLeft, 0);
      expect(empty.isLow, isTrue);
      expect(empty.projection.every((value) => value == 0), isTrue);
    });
  });

  testWidgets('opted-in Home shows the animated gauge and decline curve',
      (tester) async {
    final state = await _stateWith(_survey());
    await _pumpHome(tester, state);

    // First frame: the reveal starts from zero, so the numbers animate up.
    await tester.pump();
    expect(find.byKey(const ValueKey('smart-gas-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('smart-gas-gauge')), findsOneWidget);
    expect(find.byKey(const ValueKey('smart-gas-sparkline')), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('days left'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('smart-gas-low-badge')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('low gas shows the urgent badge and 0% without overflow',
      (tester) async {
    final state = await _stateWith(
      _survey(
        refill: _clock.subtract(const Duration(days: 40)),
        sizeKg: 6,
        household: 6,
        frequency: CookingFrequency.heavy,
      ),
    );
    await _pumpHome(tester, state, size: const Size(360, 740));
    // The badge pulses forever, so pump frames instead of settling.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.byKey(const ValueKey('smart-gas-low-badge')), findsOneWidget);
    expect(find.text('Running low'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Dispose the pulsing ticker before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('skipping the survey removes the gauge from Home entirely',
      (tester) async {
    final state = await _stateWith(null);
    await _pumpHome(tester, state);
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.byKey(const ValueKey('smart-gas-card')), findsNothing);
    expect(find.byKey(const ValueKey('smart-gas-gauge')), findsNothing);
    expect(find.byKey(const ValueKey('smart-gas-sparkline')), findsNothing);
    // The plain reorder card remains, so nothing else is lost.
    expect(find.text('Running low?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card speaks French and still fits a 360 px screen',
      (tester) async {
    final state = await _stateWith(_survey());
    await _pumpHome(tester, state, size: const Size(360, 780));
    state.setLanguage(AppLanguage.fr);
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.text('Gaz intelligent'), findsOneWidget);
    expect(find.text('jours restants'), findsOneWidget);
    expect(find.text('Recharger'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the survey saves answers and lights the gauge up',
      (tester) async {
    final state = await _stateWith(null);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UsageSurveyScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('survey-cooking-heavy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('survey-size-6')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('survey-household-plus')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('survey-save')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('survey-save')));
    await tester.pumpAndSettle();

    final saved = state.usageSurvey;
    expect(saved, isNotNull);
    expect(saved!.frequency, CookingFrequency.heavy);
    expect(saved.sizeKg, 6);
    expect(saved.householdSize, 5);
    expect(state.gasDepletion, isNotNull);
    expect(tester.takeException(), isNull);
  });

  test('placing a refill resets the burn cycle', () async {
    final state = await _stateWith(
      _survey(refill: _clock.subtract(const Duration(days: 20))),
    );
    expect(state.gasDepletion!.fraction, lessThan(0.7));

    final order = await state.placeOrder();

    expect(state.usageSurvey!.lastRefillAt, order.createdAt);
    expect(state.usageSurvey!.sizeKg, order.sizeKg);
    expect(state.gasDepletion!.fraction, greaterThan(0.95));
  });
}
