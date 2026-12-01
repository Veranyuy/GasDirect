import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/market_strings.dart';
import '../../models/delivery_zone.dart';
import '../../models/distributor.dart';
import '../../models/gas_product.dart';
import '../../models/shop_item.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';
import 'admin_distributor_details.dart';

/// Platform console: approve, reject or suspend depot applications in all four
/// cities and set each depot's commission. The super admin never dispatches a
/// delivery here — that belongs to the distributor.
class AdminDistributorsTab extends StatefulWidget {
  const AdminDistributorsTab({super.key});

  @override
  State<AdminDistributorsTab> createState() => _AdminDistributorsTabState();
}

class _AdminDistributorsTabState extends State<AdminDistributorsTab> {
  List<Distributor> _distributors = const [];
  String _city = 'All Cities';
  bool _loading = true;
  bool _failed = false;
  String? _busyId;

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
      final rows = await GazScope.of(context).distributorApi.all();
      if (!mounted) return;
      setState(() {
        _distributors = rows;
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

  List<Distributor> get _filtered => [
    for (final depot in _distributors)
      if (_city == 'All Cities' || depot.city == _city) depot,
  ];

  Future<void> _setApproval(
    Distributor depot,
    DistributorApproval status,
  ) async {
    final strings = _strings;
    final state = GazScope.of(context);
    setState(() => _busyId = depot.id);
    try {
      await state.distributorApi.setApproval(depot.id, status);
      // The verdict goes live for customers immediately, not after their next
      // launch: the app-wide depot list is re-read before the tab reloads.
      await state.refreshDistributor();
      _toast(strings.approvalUpdated);
      await _load();
    } catch (_) {
      _toast(strings.updateFailed);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _editCommission(Distributor depot) async {
    final strings = _strings;
    final controller = TextEditingController(
      text: '${(depot.commissionRate * 100).round()}',
    );
    final percent = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(strings.commissionRate),
        content: TextField(
          key: const ValueKey('commission-input'),
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: strings.commissionRate,
            suffixText: '%',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              GazScope.of(context).t.dispatchCancel,
              style: const TextStyle(color: AppColors.inkMuted),
            ),
          ),
          FilledButton(
            key: const ValueKey('commission-save'),
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 0 || value > 50) {
                Navigator.of(dialogContext).pop(-1);
                return;
              }
              Navigator.of(dialogContext).pop(value);
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
            child: Text(strings.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (percent == null || !mounted) return;
    if (percent < 0) {
      _toast(strings.commissionInvalid);
      return;
    }
    setState(() => _busyId = depot.id);
    try {
      await GazScope.of(context).distributorApi
          .setCommission(depot.id, percent / 100);
      _toast(strings.commissionUpdated);
      await _load();
    } catch (_) {
      _toast(strings.updateFailed);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// Everything the depot submitted — its priced cylinders, any gas equipment
  /// and its delivery zones — plus the owner behind it and the verdict and
  /// Featured controls, in one sheet opened before approving or rejecting.
  Future<void> _openDetails(Distributor depot) async {
    final api = GazScope.of(context).distributorApi;
    var emails = const <String, String>{};
    var cylinders = const <GasProduct>[];
    var shopItems = const <ShopItem>[];
    var zones = const <DeliveryZone>[];
    try {
      emails = await api.ownerEmails();
    } catch (_) {
      // The sheet opens without the owner's email.
    }
    try {
      cylinders = await api.products(depot.id);
    } catch (_) {
      // Not readable for this depot; the section shows nothing submitted.
    }
    try {
      shopItems = await api.shopItems(depot.id);
    } catch (_) {
      // Not readable for this depot; the section shows nothing submitted.
    }
    try {
      zones = await api.zones(depot.id);
    } catch (_) {
      // Not readable for this depot; the section shows nothing submitted.
    }
    if (!mounted) return;
    await showDistributorDetails(
      context,
      depot: depot,
      ownerEmail: emails[depot.id],
      cylinders: cylinders,
      shopItems: shopItems,
      zones: zones,
      onChanged: (updated) async {
        if (!mounted) return;
        await GazScope.of(context).refreshDistributor();
        if (mounted) await _load();
      },
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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

    final rows = _filtered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
      children: [
        AdminSectionHeader(title: strings.distributorsTitle),
        AdminCityFilter(
          city: _city,
          strings: strings,
          onChanged: (value) => setState(() => _city = value),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          AdminCard(
            child: AdminEmptyView(
              message: strings.noDistributors,
              icon: Icons.storefront_outlined,
            ),
          )
        else
          for (final depot in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DistributorCard(
                depot: depot,
                strings: strings,
                busy: _busyId == depot.id,
                onApprove: () =>
                    _setApproval(depot, DistributorApproval.approved),
                onReject: () =>
                    _setApproval(depot, DistributorApproval.rejected),
                onSuspend: () =>
                    _setApproval(depot, DistributorApproval.suspended),
                onCommission: () => _editCommission(depot),
                onDetails: () => _openDetails(depot),
              ),
            ),
      ],
    );
  }
}

/// Shared city filter chip row (All Cities + the curated Cameroonian cities).
class AdminCityFilter extends StatelessWidget {
  const AdminCityFilter({
    super.key,
    required this.city,
    required this.strings,
    required this.onChanged,
  });

  final String city;
  final MarketStrings strings;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = ['All Cities', ...kCameroonCities];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final option = options[index];
          final selected = option == city;
          return ChoiceChip(
            key: ValueKey('admin-city-$option'),
            label: Text(option == 'All Cities' ? strings.allCities : option),
            selected: selected,
            onSelected: (_) => onChanged(option),
            backgroundColor: AppColors.white,
            selectedColor: AppColors.ink,
            side: const BorderSide(color: AppColors.line),
            labelStyle: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.white : AppColors.ink,
            ),
          );
        },
      ),
    );
  }
}

class _DistributorCard extends StatelessWidget {
  const _DistributorCard({
    required this.depot,
    required this.strings,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onSuspend,
    required this.onCommission,
    required this.onDetails,
  });

  final Distributor depot;
  final MarketStrings strings;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onSuspend;
  final VoidCallback onCommission;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final tone = switch (depot.approvalStatus) {
      DistributorApproval.approved => const Color(0xFF0F6B39),
      DistributorApproval.rejected => const Color(0xFFB3261E),
      _ => const Color(0xFF8A5A00),
    };

    return GestureDetector(
      key: ValueKey('admin-depot-${depot.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: busy ? null : onDetails,
      child: AdminCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    depot.businessName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle.copyWith(fontSize: 14),
                  ),
                ),
                AdminChip(
                  label: depot.approvalStatus.id.toUpperCase(),
                  color: tone,
                  background: tone.withValues(alpha: 0.12),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '${depot.locationLabel} · ${depot.phone}',
              style: AppText.label.copyWith(fontSize: 11),
            ),
            if (depot.brandsCarried.isNotEmpty)
              Text(
                '${strings.brandsLabel}: ${depot.brandsCarried.join(', ')}',
                style: AppText.label.copyWith(fontSize: 11),
              ),
            if ((depot.registrationNumber ?? '').isNotEmpty)
              Text(
                '${strings.registrationLabel}: ${depot.registrationNumber}',
                style: AppText.label.copyWith(fontSize: 11),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  strings.commissionRate,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
                const SizedBox(width: 6),
                TextButton(
                  key: ValueKey('commission-${depot.id}'),
                  onPressed: busy ? null : onCommission,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: Text(strings.commissionPercent(depot.commissionRate)),
                ),
                const Spacer(),
                Text(
                  depot.isOpen ? strings.openNow : strings.closedNow,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (depot.approvalStatus != DistributorApproval.approved)
                  _Action(
                    label: strings.approveAction,
                    keyName: 'approve-${depot.id}',
                    primary: true,
                    onPressed: busy ? null : onApprove,
                  ),
                if (depot.approvalStatus == DistributorApproval.pending)
                  _Action(
                    label: strings.reject,
                    keyName: 'reject-${depot.id}',
                    onPressed: busy ? null : onReject,
                  ),
                if (depot.approvalStatus == DistributorApproval.approved)
                  _Action(
                    label: strings.suspend,
                    keyName: 'suspend-${depot.id}',
                    onPressed: busy ? null : onSuspend,
                  ),
                _Action(
                  label: strings.viewDetails,
                  keyName: 'view-details-${depot.id}',
                  onPressed: busy ? null : onDetails,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.keyName,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final String keyName;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final child = Text(label, style: const TextStyle(fontSize: 11.5));
    return SizedBox(
      height: 32,
      child: primary
          ? FilledButton(
              key: ValueKey(keyName),
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: child,
            )
          : OutlinedButton(
              key: ValueKey(keyName),
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: AppColors.ink,
              ),
              child: child,
            ),
    );
  }
}
