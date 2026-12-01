import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/firebase_push_service.dart';
import 'package:gazdirect/data/push_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/usage_survey.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/push_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records what the app asked the push channel to do.
class _FakePushGateway implements PushGateway {
  final List<String> asked = [];
  final List<({String locale, bool force})> synced = [];
  final StreamController<PushTap> _taps =
      StreamController<PushTap>.broadcast();

  @override
  bool get isReady => true;

  @override
  Stream<PushTap> get taps => _taps.stream;

  @override
  Future<void> ensureRegistered({required String locale}) async {
    asked.add(locale);
  }

  @override
  Future<void> sync({required String locale, bool force = false}) async {
    synced.add((locale: locale, force: force));
  }

  @override
  Future<void> dispose() async {}
}

class _FakeTokenGateway implements PushTokenGateway {
  final List<Map<String, String>> saved = [];
  final List<String> removed = [];

  @override
  Future<void> save({
    required String token,
    required String platform,
    required String locale,
  }) async {
    saved.add({'token': token, 'platform': platform, 'locale': locale});
  }

  @override
  Future<void> remove(String token) async {
    removed.add(token);
  }
}

/// Lets a fire-and-forget registration settle.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

Future<void> _pumpTap(
  WidgetTester tester,
  AppState state,
  PushTap tap,
) async {
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openPushTarget(context, state, tap),
              child: const Text('open notification'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open notification'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('token registration', () {
    test('writes once, then again on rotation or a language change', () async {
      final tokens = _FakeTokenGateway();
      var token = 'fcm-token-1';
      final sync = PushTokenSync(
        gateway: tokens,
        readToken: () async => token,
        platform: 'android',
      );

      expect(await sync.sync('en'), isTrue);
      expect(tokens.saved, [
        {'token': 'fcm-token-1', 'platform': 'android', 'locale': 'en'},
      ]);
      expect(sync.registeredToken, 'fcm-token-1');

      // Nothing moved: no second write.
      expect(await sync.sync('en'), isTrue);
      expect(tokens.saved.length, 1);

      // The customer switched the app to French.
      expect(await sync.sync('fr'), isTrue);
      expect(tokens.saved.last['locale'], 'fr');
      expect(tokens.saved.length, 2);

      // FCM rotated the token.
      token = 'fcm-token-2';
      expect(await sync.sync('fr'), isTrue);
      expect(tokens.saved.last['token'], 'fcm-token-2');
      expect(tokens.saved.length, 3);

      // A new identity must claim the token again.
      sync.forget();
      expect(await sync.sync('fr'), isTrue);
      expect(tokens.saved.length, 4);
    });

    test('a build without a token never writes one', () async {
      final tokens = _FakeTokenGateway();
      final sync = PushTokenSync(
        gateway: tokens,
        readToken: () async => null,
        platform: 'web',
      );

      expect(await sync.sync('en'), isFalse);
      expect(tokens.saved, isEmpty);
    });
  });

  group('unconfigured Firebase', () {
    test('falls back to the disabled gateway instead of throwing', () async {
      final gateway = await FirebasePushGateway.create(
        initialize: () async =>
            throw StateError('google-services.json is missing'),
      );

      expect(gateway.isReady, isFalse);
      // Every call is a quiet no-op, so ordering still works.
      await gateway.ensureRegistered(locale: 'en');
      await gateway.sync(locale: 'fr', force: true);
      expect(await gateway.taps.isEmpty, isTrue);
      await gateway.dispose();
    });
  });

  group('app moments', () {
    test('a placed order is the moment permission is asked', () async {
      final push = _FakePushGateway();
      final state = AppState(demoMode: true, push: push);

      await state.placeOrder();
      await _flush();

      expect(push.asked, ['en']);
    });

    test('enabling refill reminders also asks, once the order is placed',
        () async {
      final push = _FakePushGateway();
      final state = AppState(demoMode: true, push: push);

      await state.saveUsageSurvey(
        UsageSurvey(
          frequency: CookingFrequency.regular,
          sizeKg: 12.5,
          householdSize: 4,
          lastRefillAt: DateTime(2026, 11, 1),
        ),
      );
      await _flush();

      expect(push.asked, ['en']);
    });

    test('switching to French re-registers the token in French', () async {
      final push = _FakePushGateway();
      final state = AppState(demoMode: true, push: push);

      state.setLanguage(AppLanguage.fr);
      await _flush();

      expect(push.synced.last.locale, 'fr');
    });

    test('a disabled channel never breaks ordering', () async {
      final state = AppState(demoMode: true);
      expect(state.push.isReady, isFalse);

      final order = await state.placeOrder();
      await _flush();
      expect(order.id, isNotEmpty);
    });
  });

  group('notification taps', () {
    testWidgets('open the order tracking screen', (tester) async {
      final state = AppState(demoMode: true, push: _FakePushGateway());
      await state.refreshOrders();
      final order = state.orderById('GD-2418');
      expect(order, isNotNull);

      await _pumpTap(tester, state, const PushTap(orderId: 'GD-2418'));

      expect(order, isNotNull);
      expect(find.byType(TrackingScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refill nudge opens the prefilled checkout',
        (tester) async {
      final state = AppState(demoMode: true, push: _FakePushGateway());
      await state.refreshOrders();

      await _pumpTap(
        tester,
        state,
        const PushTap(orderId: 'GD-2377', refill: true),
      );

      expect(find.byType(CheckoutScreen), findsOneWidget);
    });

    testWidgets('an unknown order stays on the current screen', (tester) async {
      final state = AppState(demoMode: true, push: _FakePushGateway());
      await state.refreshOrders();

      await _pumpTap(tester, state, const PushTap(orderId: 'GD-NOPE'));

      expect(find.byType(TrackingScreen), findsNothing);
      expect(find.text('open notification'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
