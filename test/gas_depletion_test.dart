import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/usage_survey.dart';
import 'package:gazdirect/data/usage_survey_store.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/main_shell.dart';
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

Widget _shell(AppState state) => GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const MainShell(),
      ),
    );

Future<void> _pumpShell(WidgetTester tester, AppState state) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_shell(state));
  await tester.pumpAndSettle();
}

/// Scrolls the survey's own list; Home's list sits behind the route.
Future<void> _scrollTo(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(
    find.byKey(ValueKey(key)),
    280,
    scrollable: find.descendant(
      of: find.byType(UsageSurveyScreen),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

/// Accepts the estimate terms, which the survey requires before saving.
Future<void> _acceptDisclaimer(WidgetTester tester) async {
  await _scrollTo(tester, 'survey-disclaimer-ack');
  await tester.tap(find.byKey(const ValueKey('survey-disclaimer-ack')));
  await tester.pump();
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
    // No fallback card either: the cylinders lead the page.
    expect(find.text('Running low?'), findsNothing);
    expect(find.text('Tradex (12.5 KG)'), findsWidgets);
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
    await _acceptDisclaimer(tester);
    await _scrollTo(tester, 'survey-save');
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

  testWidgets('first launch opens the survey and saving activates the gauge',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(clock: () => _clock);
    await state.load();
    await _pumpShell(tester, state);

    // The prompt arrives on its own, before any Home card exists.
    expect(find.text('Gas usage setup'), findsOneWidget);
    expect(find.text('How often do you cook?'), findsOneWidget);
    expect(find.byKey(const ValueKey('smart-gas-card')), findsNothing);

    await _acceptDisclaimer(tester);
    await _scrollTo(tester, 'survey-save');
    await tester.tap(find.byKey(const ValueKey('survey-save')));
    await tester.pumpAndSettle();

    expect(find.text('Gas usage setup'), findsNothing);
    expect(state.usageSurvey, isNotNull);
    expect(find.byKey(const ValueKey('smart-gas-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('smart-gas-gauge')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skipping remembers the choice and shows no Home card',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(clock: () => _clock);
    await state.load();
    await _pumpShell(tester, state);

    expect(find.text('Gas usage setup'), findsOneWidget);
    await _scrollTo(tester, 'survey-skip');
    await tester.tap(find.byKey(const ValueKey('survey-skip')));
    await tester.pumpAndSettle();

    expect(state.usageSurveySkipped, isTrue);
    expect(state.shouldPromptUsageSurvey, isFalse);
    expect(await UsageSurveyStore.loadSkipped(), isTrue);
    expect(find.text('Gas usage setup'), findsNothing);
    expect(find.byKey(const ValueKey('smart-gas-card')), findsNothing);
    expect(find.text('Running low?'), findsNothing);
    expect(find.text('Tradex (12.5 KG)'), findsWidgets);

    // A later launch restores the skip and never prompts again.
    final next = AppState(clock: () => _clock);
    await next.load();
    expect(next.shouldPromptUsageSurvey, isFalse);
    await tester.pumpWidget(_shell(next));
    await tester.pumpAndSettle();
    expect(find.text('Gas usage setup'), findsNothing);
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

  group('estimation terms', () {
    Future<AppState> pumpSurvey(
      WidgetTester tester, {
      Size size = const Size(360, 800),
    }) async {
      final state = await _stateWith(null);
      await tester.binding.setSurfaceSize(size);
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
      return state;
    }

    testWidgets('the survey states the estimate terms in English',
        (tester) async {
      const t = GazStrings(AppLanguage.en);
      await pumpSurvey(tester);
      await _scrollTo(tester, 'survey-disclaimer');

      expect(find.text(t.estimateDisclaimerTitle), findsOneWidget);
      expect(find.text(t.estimateDisclaimerBody), findsOneWidget);
      expect(find.text(t.estimateDisclaimerAck), findsOneWidget);
      // The acknowledge box starts empty, so saving cannot slip through.
      expect(tester.widget<Checkbox>(
        find.byKey(const ValueKey('survey-disclaimer-check')),
      ).value, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the terms and acknowledgment are French at 360 px',
        (tester) async {
      final state =
          await pumpSurvey(tester, size: const Size(360, 760));
      state.setLanguage(AppLanguage.fr);
      await tester.pump();
      await _scrollTo(tester, 'survey-disclaimer');

      const t = GazStrings(AppLanguage.fr);
      expect(find.text(t.estimateDisclaimerTitle), findsOneWidget);
      expect(find.text(t.estimateDisclaimerBody), findsOneWidget);
      expect(find.text(t.estimateDisclaimerAck), findsOneWidget);
      expect(find.text('Estimation indicative'), findsOneWidget);
      expect(
        t.estimateDisclaimerBody.contains('ne garantit'),
        isTrue,
        reason: 'the French notice keeps the no-guarantee wording',
      );
      // Any RenderFlex overflow would surface here as a test exception.
      expect(tester.takeException(), isNull);
    });

    testWidgets('saving is refused until the terms are acknowledged',
        (tester) async {
      final state = await pumpSurvey(tester);
      await _scrollTo(tester, 'survey-save');
      await tester.tap(find.byKey(const ValueKey('survey-save')));
      await tester.pump();

      expect(state.usageSurvey, isNull);
      expect(
        find.byKey(const ValueKey('survey-disclaimer-error')),
        findsOneWidget,
      );
      expect(
        find.text(GazStrings(AppLanguage.en).estimateDisclaimerRequired),
        findsOneWidget,
      );

      await _acceptDisclaimer(tester);
      expect(
        find.byKey(const ValueKey('survey-disclaimer-error')),
        findsNothing,
      );

      await _scrollTo(tester, 'survey-save');
      await tester.tap(find.byKey(const ValueKey('survey-save')));
      await tester.pumpAndSettle();

      expect(state.usageSurvey, isNotNull);
      expect(state.gasDepletion, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the survey header opens the terms at any time',
        (tester) async {
      await pumpSurvey(tester);
      await tester.tap(find.byKey(const ValueKey('survey-disclaimer-info')));
      await tester.pumpAndSettle();

      final sheet = find.byKey(const ValueKey('estimate-disclaimer-sheet'));
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching:
              find.text(GazStrings(AppLanguage.en).estimateDisclaimerBody),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Home gauge links to the same estimate terms',
        (tester) async {
      final state = await _stateWith(_survey());
      await _pumpHome(tester, state);
      await tester.pump(const Duration(milliseconds: 950));

      final info = find.byKey(const ValueKey('smart-gas-estimate-info'));
      expect(info, findsOneWidget);
      await tester.tap(info);
      await tester.pumpAndSettle();

      final sheet = find.byKey(const ValueKey('estimate-disclaimer-sheet'));
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching:
              find.text(GazStrings(AppLanguage.en).estimateDisclaimerBody),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
