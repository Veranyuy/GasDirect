import 'dart:async';

import 'package:flutter/material.dart';

import '../models/order_alert.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'market_screen.dart';
import 'orders_screen.dart';
import 'profile_screen.dart';
import 'usage_survey_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _index = 0;
  AppState? _state;
  StreamSubscription<OrderAlert>? _alerts;
  AppState? _alertsState;
  int _seenBrowseDepots = 0;
  bool _promptScheduled = false;
  bool _promptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = GazScope.of(context);
    if (!identical(_state, state)) {
      _state?.removeListener(_onStateChanged);
      _state = state;
      _seenBrowseDepots = state.browseDepotsRequest;
      state.addListener(_onStateChanged);
    }
    if (!identical(_alertsState, state)) {
      _alerts?.cancel();
      _alertsState = state;
      _alerts = state.orderAlerts
          .where((alert) => alert.audience == OrderAudience.customer)
          .listen(_showOrderAlert);
    }
    _scheduleSurveyPrompt();
  }

  void _onStateChanged() {
    // A customer recovering from a depot decline lands on the Market tab, where
    // every approved depot is listed nearest-first.
    final state = _state;
    if (state != null && state.browseDepotsRequest != _seenBrowseDepots) {
      _seenBrowseDepots = state.browseDepotsRequest;
      if (mounted && _index != 1) setState(() => _index = 1);
    }
    _scheduleSurveyPrompt();
  }

  /// The customer hears every status change of the order being tracked, with
  /// one tap to open the Orders tab.
  void _showOrderAlert(OrderAlert alert) {
    if (!mounted) return;
    final state = _state;
    if (state == null) return;
    final t = state.t;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(t.orderAlertText(alert)),
          action: SnackBarAction(
            label: t.orderAlertView,
            onPressed: () {
              if (mounted) setState(() => _index = 2);
            },
          ),
        ),
      );
  }

  /// Waits for the splash's load to settle before deciding, so a returning
  /// customer with a saved survey or a skip is never prompted.
  void _scheduleSurveyPrompt() {
    if (_promptScheduled || _promptShown) return;
    final state = _state;
    if (state == null || !state.hasLoaded || !state.shouldPromptUsageSurvey) {
      return;
    }
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _promptScheduled = false;
      _openSurveyPrompt();
    });
  }

  Future<void> _openSurveyPrompt() async {
    if (!mounted || _promptShown) return;
    final state = _state;
    if (state == null || !state.hasLoaded || !state.shouldPromptUsageSurvey) {
      return;
    }
    _promptShown = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const UsageSurveyScreen(autoPrompt: true),
        fullscreenDialog: true,
      ),
    );
    if (!mounted) return;
    // Dismissing with the system back button counts as a skip too.
    final current = _state;
    if (current != null && current.shouldPromptUsageSurvey) {
      await current.dismissUsageSurveyPrompt();
    }
  }

  @override
  void dispose() {
    _alerts?.cancel();
    _state?.removeListener(_onStateChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// A phone that wakes on mobile data may have missed broadcasts while it
  /// slept, so refetch the orders whenever the app comes back to the front.
  /// Stock moves while it sleeps too: customers buy, orders are cancelled.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _state?.refreshOrders();
    _state?.refreshShopItems();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          MarketScreen(),
          OrdersScreen(),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        index: _index,
        onChanged: (index) => setState(() => _index = index),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final items = <({IconData icon, String label})>[
      (icon: Icons.home_rounded, label: t.navHome),
      (icon: Icons.storefront_rounded, label: t.navMarket),
      (icon: Icons.receipt_long_rounded, label: t.navOrders),
      (icon: Icons.person_outline_rounded, label: t.navProfile),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: index == i,
                    label: items[i].label,
                    child: InkWell(
                      onTap: () => onChanged(i),
                      child: SizedBox(
                        height: 62,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              items[i].icon,
                              size: 22,
                              color: index == i
                                  ? AppColors.flame
                                  : AppColors.inkFaint,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              items[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: index == i
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: index == i
                                    ? AppColors.flame
                                    : AppColors.inkFaint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
