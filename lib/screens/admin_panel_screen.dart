import 'package:flutter/material.dart';

import '../l10n/admin_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'admin/admin_analytics_tab.dart';
import 'admin/admin_catalogue_tab.dart';
import 'admin/admin_distributors_tab.dart';
import 'admin/admin_orders_tab.dart';
import 'admin/admin_riders_tab.dart';
import 'admin/admin_sales_tab.dart';
import 'admin/admin_support_tab.dart';
import 'admin/admin_team_tab.dart';
import 'admin/admin_zones_tab.dart';
import 'admin_sign_in_screen.dart';

/// The five-section admin console. Only reachable while `isAdmin` is true;
/// every read and write underneath is still gated by database RLS.
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Re-check membership: a team member revoked while the panel is open loses
    // it on the next open rather than at token expiry.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) GazScope.of(context).refreshAdminSession();
    });
  }

  Future<void> _signOut() async {
    final state = GazScope.of(context);
    await state.adminSignOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);
    final identity = state.adminIdentity;
    if (identity == null) return _SessionEnded(strings: s);

    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final extended = width >= 1200;

    const sections = [
      AdminOrdersTab(),
      AdminDistributorsTab(),
      AdminAnalyticsTab(),
      AdminRidersTab(),
      AdminCatalogueTab(),
      AdminZonesTab(),
      AdminSalesTab(),
      AdminTeamTab(),
      AdminSupportTab(),
    ];

    final destinations = <({IconData icon, IconData selected, String label})>[
      (
        icon: Icons.receipt_long_outlined,
        selected: Icons.receipt_long_rounded,
        label: s.tabOrders
      ),
      (
        icon: Icons.storefront_outlined,
        selected: Icons.storefront_rounded,
        label: s.tabDistributors,
      ),
      (
        icon: Icons.insights_outlined,
        selected: Icons.insights_rounded,
        label: s.tabAnalytics,
      ),
      (
        icon: Icons.two_wheeler_outlined,
        selected: Icons.two_wheeler_rounded,
        label: s.tabRiders
      ),
      (
        icon: Icons.propane_tank_outlined,
        selected: Icons.propane_tank_rounded,
        label: s.tabStock
      ),
      (
        icon: Icons.map_outlined,
        selected: Icons.map_rounded,
        label: s.tabZones
      ),
      (
        icon: Icons.point_of_sale_outlined,
        selected: Icons.point_of_sale_rounded,
        label: s.tabSales
      ),
      (
        icon: Icons.group_outlined,
        selected: Icons.group_rounded,
        label: s.tabTeam
      ),
      (
        icon: Icons.support_agent_outlined,
        selected: Icons.support_agent_rounded,
        label: s.tabSupport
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
                color: AppColors.ink,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shield_outlined,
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
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle.copyWith(fontSize: 15),
                  ),
                  Text(
                    identity.email,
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
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              key: const ValueKey('admin-sign-out'),
              onPressed: _signOut,
              tooltip: s.signOut,
              icon: const Icon(Icons.logout_rounded, size: 20),
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  extended: extended,
                  backgroundColor: AppColors.white,
                  labelType: extended
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  onDestinationSelected: (index) =>
                      setState(() => _index = index),
                  leading: const SizedBox(height: 12),
                  destinations: [
                    for (final item in destinations)
                      NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selected, color: AppColors.flame),
                        label: Text(item.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1, color: AppColors.line),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: IndexedStack(index: _index, children: sections),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _AdminTabStrip(
                  index: _index,
                  labels: [for (final item in destinations) item.label],
                  onChanged: (index) => setState(() => _index = index),
                ),
                const Divider(height: 1, color: AppColors.line),
                Expanded(
                  child: IndexedStack(index: _index, children: sections),
                ),
              ],
            ),
    );
  }
}

/// Scrollable section strip for narrow screens: eight sections no longer fit
/// a bottom navigation bar.
class _AdminTabStrip extends StatelessWidget {
  const _AdminTabStrip({
    required this.index,
    required this.labels,
    required this.onChanged,
  });

  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final selected = i == index;
          return ChoiceChip(
            key: ValueKey('admin-section-$i'),
            label: Text(labels[i]),
            selected: selected,
            onSelected: (_) => onChanged(i),
            backgroundColor: AppColors.canvas,
            selectedColor: AppColors.ink,
            side: const BorderSide(color: AppColors.line),
            labelStyle: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.white : AppColors.ink,
            ),
          );
        },
      ),
    );
  }
}

/// Shown when the session ends or admin access is revoked while open.
class _SessionEnded extends StatelessWidget {
  const _SessionEnded({required this.strings});

  final AdminStrings strings;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 34,
                    color: AppColors.inkMuted,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.sessionExpired,
                    textAlign: TextAlign.center,
                    style: AppText.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.sessionExpiredBody,
                    textAlign: TextAlign.center,
                    style: AppText.label.copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          settings: const RouteSettings(name: '/admin'),
                          builder: (_) => const AdminSignInScreen(),
                        ),
                      ),
                      child: Text(strings.signIn),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await state.adminSignOut();
                      if (context.mounted) {
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
                      }
                    },
                    child: Text(strings.backToApp),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
