import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/guest_session.dart';
import 'config/supabase_config.dart';
import 'data/admin_service.dart';
import 'data/auth_service.dart';
import 'data/dispatch_service.dart';
import 'data/distributor_service.dart';
import 'data/error_reporting.dart';
import 'data/firebase_push_service.dart';
import 'data/gas_repository.dart';
import 'data/location_service.dart';
import 'data/order_feed.dart';
import 'data/payment_service.dart';
import 'data/push_service.dart';
import 'data/rider_service.dart';
import 'data/supabase_gas_repository.dart';
import 'data/supabase_push_tokens.dart';
import 'data/support_service.dart';
import 'screens/admin_sign_in_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'utils/push_navigation.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Installed before anything else so a startup failure is still reported; the
  // sinks are attached once Supabase (and optionally Sentry) is known.
  final errors = ErrorReporter()..install();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  // Release builds never fall back to demo fixtures. If Supabase cannot be
  // reached, AppState resolves into the saved-snapshot offline state instead.
  GasRepository repository = kDebugMode
      ? const MockGasRepository()
      : const UnavailableGasRepository();
  OrderFeed feed = const SilentOrderFeed();
  DispatchGateway dispatch = kDebugMode
      ? MockDispatchGateway()
      : const UnavailableDispatchGateway();
  PaymentGateway payments = kDebugMode
      ? MockPaymentGateway()
      : const OfflinePaymentGateway();
  AdminGateway admin = kDebugMode
      ? MockAdminGateway()
      : const UnavailableAdminGateway();
  AuthGateway auth = const OfflineAuthGateway();
  RiderGateway riders = const UnavailableRiderGateway();
  DistributorGateway market = const UnavailableDistributorGateway();
  SupportGateway support = const UnavailableSupportGateway();
  var supabaseReady = false;
  try {
    final guestId = await GuestSession.loadOrCreateId();
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
      headers: {GuestSession.headerName: guestId},
    );
    repository = SupabaseGasRepository(guestId: guestId);
    feed = SupabaseOrderFeed();
    dispatch = SupabaseDispatchGateway();
    payments = SupabasePaymentGateway(guestId: guestId);
    admin = SupabaseAdminGateway();
    auth = SupabaseAuthGateway();
    riders = SupabaseRiderGateway();
    market = SupabaseDistributorGateway();
    support = SupabaseSupportGateway();
    supabaseReady = true;
  } catch (error) {
    debugPrint('GazDirect: Supabase unavailable ($error)');
  }

  if (supabaseReady) {
    errors.addSink(SupabaseErrorSink(Supabase.instance.client));
  }
  final sentry = SentryErrorSink.fromEnvironment();
  if (sentry != null) errors.addSink(sentry);

  // Push is optional: without Firebase config (or without Supabase to store
  // the token) this is the disabled gateway and the app is unchanged.
  final PushGateway push = supabaseReady
      ? await FirebasePushGateway.create(tokens: SupabasePushTokenGateway())
      : const DisabledPushGateway();

  runApp(
    GazDirectApp(
      repository: repository,
      feed: feed,
      dispatch: dispatch,
      payments: payments,
      admin: admin,
      auth: auth,
      riders: riders,
      market: market,
      support: support,
      push: push,
      locationService: const GeolocatorLocationService(),
    ),
  );
}

class GazDirectApp extends StatefulWidget {
  const GazDirectApp({
    super.key,
    this.repository,
    this.feed,
    this.dispatch,
    this.payments,
    this.admin,
    this.auth,
    this.riders,
    this.market,
    this.support,
    this.push,
    this.locationService,
  });

  final GasRepository? repository;
  final OrderFeed? feed;
  final DispatchGateway? dispatch;
  final PaymentGateway? payments;
  final AdminGateway? admin;
  final AuthGateway? auth;
  final RiderGateway? riders;
  final DistributorGateway? market;
  final SupportGateway? support;
  final PushGateway? push;

  /// Launch-time GPS, supplied by [main]. Tests leave it null, so no screen
  /// waits on a permission prompt it cannot answer.
  final LocationService? locationService;

  @override
  State<GazDirectApp> createState() => _GazDirectAppState();
}

class _GazDirectAppState extends State<GazDirectApp> {
  late final AppState _state = AppState(
    repository: widget.repository,
    feed: widget.feed,
    dispatch: widget.dispatch,
    payments: widget.payments,
    admin: widget.admin,
    auth: widget.auth,
    riders: widget.riders,
    market: widget.market,
    support: widget.support,
    push: widget.push,
    locationService: widget.locationService,
  );

  /// True while an admin route is on top, so the panel can use the whole
  /// browser window instead of the phone-width frame.
  final ValueNotifier<bool> _fullWidthRoute = ValueNotifier<bool>(false);

  /// Recovery links can arrive before the first frame; the key lets the app
  /// push the set-password screen from outside the widget tree.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<void>? _recoverySub;
  StreamSubscription<PushTap>? _pushSub;

  /// True when a recovery link opened the app, so the set-password screen is
  /// the launch screen instead of something the splash could replace.
  bool _startWithReset = false;

  /// One set-password screen at a time, however the link arrives.
  bool _resetPasswordOpen = false;

  @override
  void initState() {
    super.initState();
    // A link that launched the app may already be exchanged by now.
    _startWithReset = _state.takePendingRecovery();
    if (_startWithReset) unawaited(_state.load());
    // supabase_flutter exchanges a recovery link as soon as its client is
    // ready, so listen here instead of waiting for a screen.
    _recoverySub = _state.passwordRecovery.listen(
      (_) => _openResetPassword(),
      onError: (Object error) =>
          debugPrint('GazDirect: recovery link failed ($error)'),
    );
    // A push tap opens the order's tracking, or refill checkout, over whatever
    // screen is up (including after a cold start from the notification).
    _pushSub = _state.pushTaps.listen(
      _openPushTap,
      onError: (Object error) =>
          debugPrint('GazDirect: push tap failed ($error)'),
    );
  }

  void _openPushTap(PushTap tap) {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    unawaited(openPushTarget(context, _state, tap));
  }

  void _openResetPassword() {
    final navigator = _navigatorKey.currentState;
    if (navigator == null || _resetPasswordOpen) return;
    _resetPasswordOpen = true;
    unawaited(
      navigator
          .push(
            MaterialPageRoute<void>(
              builder: (_) => const ResetPasswordScreen(),
            ),
          )
          .whenComplete(() => _resetPasswordOpen = false),
    );
  }

  @override
  void dispose() {
    _recoverySub?.cancel();
    _pushSub?.cancel();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GazScope(
      state: _state,
      child: MaterialApp(
        title: 'GazDirect',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        navigatorKey: _navigatorKey,
        home: _startWithReset
            ? const ResetPasswordScreen()
            : const SplashScreen(),
        // Deep link for authorized staff; unknown paths keep the customer app.
        routes: {'/admin': (_) => const AdminSignInScreen()},
        navigatorObservers: [_AdminRouteObserver(_fullWidthRoute)],
        builder: (context, child) => ValueListenableBuilder<bool>(
          valueListenable: _fullWidthRoute,
          builder: (context, fullWidth, _) {
            final content = child ?? const SizedBox.shrink();
            return fullWidth ? content : _DeviceFrame(child: content);
          },
        ),
      ),
    );
  }
}

/// Follows the route stack so `/admin` screens can break out of [_DeviceFrame].
class _AdminRouteObserver extends NavigatorObserver {
  _AdminRouteObserver(this._fullWidth);

  final ValueNotifier<bool> _fullWidth;

  void _sync(Route<dynamic>? route) {
    final next = route?.settings.name?.startsWith('/admin') ?? false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_fullWidth.value != next) _fullWidth.value = next;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _sync(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _sync(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _sync(newRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _sync(previousRoute);
}

/// Keeps the phone layout readable on tablets and wide browser previews.
class _DeviceFrame extends StatelessWidget {
  const _DeviceFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 560;
        if (!isWide) return child;

        final height = math.min(constraints.maxHeight - 32, 940.0);
        return ColoredBox(
          color: const Color(0xFFE7E9EC),
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: SizedBox(
                width: 430,
                height: height,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: Size(430, height),
                    padding: const EdgeInsets.only(top: 28, bottom: 12),
                    viewPadding: const EdgeInsets.only(top: 28, bottom: 12),
                    viewInsets: EdgeInsets.zero,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
