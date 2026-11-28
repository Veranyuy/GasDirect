import 'package:flutter/material.dart';

import '../../l10n/market_strings.dart';
import '../../models/distributor.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/admin/admin_ui.dart';
import 'admin_distributors_tab.dart';

/// Platform-wide trading figures: GMV, order volume and commission earned per
/// city and per distributor. Read-only by design — the platform owner never
/// dispatches individual deliveries.
class AdminAnalyticsTab extends StatefulWidget {
  const AdminAnalyticsTab({super.key});

  @override
  State<AdminAnalyticsTab> createState() => _AdminAnalyticsTabState();
}

class _AdminAnalyticsTabState extends State<AdminAnalyticsTab> {
  List<PlatformAnalyticsRow> _rows = const [];
  String _city = 'All Cities';
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final rows = await GazScope.of(context).distributorApi.analytics();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  MarketStrings get _strings => MarketStrings(GazScope.of(context).language);

  List<PlatformAnalyticsRow> get _distributors => [
        for (final row in _rows)
          if (row.isDistributor && (_city == 'All Cities' || row.city == _city))
            row,
      ];

  List<PlatformAnalyticsRow> get _cities => [
        for (final row in _rows)
          if (row.isCity) row,
      ];

  PlatformAnalyticsRow? get _headline {
    for (final row in _rows) {
      if (_city == 'All Cities' && row.isPlatform) return row;
      if (row.isCity && row.city == _city) return row;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    if (_loading) return const AdminLoading();
    if (_failed) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AdminErrorView(
            message: strings.updateFailed,
            retryLabel: strings.save,
            onRetry: _load,
          ),
        ],
      );
    }

    final headline = _headline;
    final distributors = _distributors;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
      children: [
        AdminSectionHeader(title: strings.analyticsTitle),
        AdminCityFilter(
          city: _city,
          strings: strings,
          onChanged: (value) => setState(() => _city = value),
        ),
        const SizedBox(height: 12),
        if (headline == null)
          AdminCard(child: AdminEmptyView(message: strings.noAnalytics))
        else ...[
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: _city == 'All Cities'
                      ? strings.platformTotal
                      : strings.cityFilter,
                  value: _city == 'All Cities' ? strings.allCities : _city,
                  isTitle: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: strings.ordersTotal,
                  value: '${headline.ordersCount}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Metric(
                  label: strings.gmv,
                  value: fcfa(headline.gmvFcfa),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Metric(
                  label: strings.commissionEarned,
                  value: fcfa(headline.commissionFcfa),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          MarketSectionTitleLike(title: strings.perDistributor),
          if (distributors.isEmpty)
            AdminCard(child: AdminEmptyView(message: strings.noAnalytics))
          else
            for (final row in distributors)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AnalyticsRowCard(row: row, strings: strings),
              ),
          if (_city == 'All Cities') ...[
            const SizedBox(height: 16),
            MarketSectionTitleLike(title: strings.perCity),
            for (final row in _cities)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AnalyticsRowCard(row: row, strings: strings),
              ),
          ],
        ],
      ],
    );
  }
}

/// Local section heading, matching the portal's title treatment.
class MarketSectionTitleLike extends StatelessWidget {
  const MarketSectionTitleLike({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Text(
        title,
        style: AppText.sectionTitle.copyWith(fontSize: 14),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.isTitle = false,
  });

  final String label;
  final String value;
  final bool isTitle;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(fontSize: 10),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: isTitle
                ? AppText.cardTitle.copyWith(fontSize: 15)
                : AppText.price.copyWith(fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsRowCard extends StatelessWidget {
  const _AnalyticsRowCard({required this.row, required this.strings});

  final PlatformAnalyticsRow row;
  final MarketStrings strings;

  @override
  Widget build(BuildContext context) {
    final name = row.isDistributor
        ? (row.businessName ?? '')
        : row.isCity
            ? row.city
            : strings.allCities;

    return AdminCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${row.ordersCount} ${strings.ordersTotal} · '
                  '${fcfa(row.gmvFcfa)} FCFA',
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fcfa(row.commissionFcfa),
                style: AppText.price.copyWith(fontSize: 13),
              ),
              Text(
                strings.commissionEarned,
                style: AppText.label.copyWith(fontSize: 9.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
