import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'distributor/portal_catalogue_tab.dart';
import 'distributor/portal_orders_tab.dart';
import 'distributor/portal_riders_tab.dart';
import 'distributor/portal_zones_tab.dart';

/// The self-service portal for an approved depot owner.
///
/// Four sections, all scoped to the owner's own depot by the database: live
/// orders and dispatch, the gas and shop catalogue, delivery zones and fees,
/// and the depot's riders with its cash-on-delivery earnings.
class DistributorPortalScreen extends StatefulWidget {
  const DistributorPortalScreen({super.key, required this.distributor});

  final Distributor distributor;

  @override
  State<DistributorPortalScreen> createState() =>
      _DistributorPortalScreenState();
}

class _DistributorPortalScreenState extends State<DistributorPortalScreen> {
  int _index = 0;
  bool _toggling = false;

  Future<void> _toggleOpen(bool isOpen) async {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    setState(() => _toggling = true);
    try {
      await state.setDistributorOpen(isOpen);
      _toast(strings.depotToggled);
    } catch (_) {
      _toast(strings.depotToggleFailed);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final depot = state.myDistributor ?? widget.distributor;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    final sections = <Widget>[
      PortalOrdersTab(depot: depot),
      PortalCatalogueTab(depot: depot),
      PortalZonesTab(depot: depot),
      PortalRidersTab(depot: depot),
    ];

    final destinations = <({IconData icon, IconData selected, String label})>[
      (
        icon: Icons.receipt_long_outlined,
        selected: Icons.receipt_long_rounded,
        label: strings.tabPortalOrders,
      ),
      (
        icon: Icons.propane_tank_outlined,
        selected: Icons.propane_tank_rounded,
        label: strings.tabPortalCatalogue,
      ),
      (
        icon: Icons.map_outlined,
        selected: Icons.map_rounded,
        label: strings.tabPortalZones,
      ),
      (
        icon: Icons.two_wheeler_outlined,
        selected: Icons.two_wheeler_rounded,
        label: strings.tabPortalRiders,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.flame,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.storefront_rounded,
                size: 18,
                color: AppColors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    depot.businessName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle.copyWith(fontSize: 14.5),
                  ),
                  Text(
                    '${depot.locationLabel} · '
                    '${depot.isOpen ? strings.depotIsOpen : strings.depotIsClosed}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Switch(
              key: const ValueKey('portal-open-switch'),
              value: depot.isOpen,
              onChanged: _toggling || !depot.isApproved
                  ? null
                  : (value) => _toggleOpen(value),
              activeThumbColor: AppColors.flame,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!depot.isApproved)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF4D6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                strings.portalNotApproved,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B4600),
                ),
              ),
            ),
          Expanded(
            child: wide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _index,
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: AppColors.white,
                        onDestinationSelected: (index) =>
                            setState(() => _index = index),
                        destinations: [
                          for (final item in destinations)
                            NavigationRailDestination(
                              icon: Icon(item.icon),
                              selectedIcon:
                                  Icon(item.selected, color: AppColors.flame),
                              label: Text(item.label),
                            ),
                        ],
                      ),
                      const VerticalDivider(width: 1, color: AppColors.line),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: IndexedStack(
                              index: _index,
                              children: sections,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : IndexedStack(index: _index, children: sections),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              backgroundColor: AppColors.white,
              surfaceTintColor: Colors.transparent,
              height: 64,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (index) => setState(() => _index = index),
              destinations: [
                for (final item in destinations)
                  NavigationDestination(
                    icon: Icon(item.icon, size: 22),
                    selectedIcon: Icon(item.selected, size: 22),
                    label: item.label,
                  ),
              ],
            ),
    );
  }
}
