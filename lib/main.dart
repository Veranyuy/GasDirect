import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/guest_session.dart';
import 'config/supabase_config.dart';
import 'data/dispatch_service.dart';
import 'data/gas_repository.dart';
import 'data/order_feed.dart';
import 'data/payment_service.dart';
import 'data/supabase_gas_repository.dart';
import 'l10n/gaz_strings.dart';
import 'l10n/language_store.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  } catch (error) {
    debugPrint('GazDirect: Supabase unavailable ($error)');
  }

  final language = await LanguageStore.load();
  runApp(
    GazDirectApp(
      repository: repository,
      feed: feed,
      dispatch: dispatch,
      payments: payments,
      language: language,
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
    this.language = AppLanguage.en,
  });

  final GasRepository? repository;
  final OrderFeed? feed;
  final DispatchGateway? dispatch;
  final PaymentGateway? payments;
  final AppLanguage language;

  @override
  State<GazDirectApp> createState() => _GazDirectAppState();
}

class _GazDirectAppState extends State<GazDirectApp> {
  late final AppState _state = AppState(
    repository: widget.repository,
    feed: widget.feed,
    dispatch: widget.dispatch,
    payments: widget.payments,
    language: widget.language,
  );

  @override
  void dispose() {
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
        home: const SplashScreen(),
        builder: (context, child) =>
            _DeviceFrame(child: child ?? const SizedBox()),
      ),
    );
  }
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
