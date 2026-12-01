import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/market_strings.dart';
import '../../models/delivery_zone.dart';
import '../../models/distributor.dart';
import '../../models/gas_product.dart';
import '../../models/shop_item.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/phone_call.dart';
import '../../utils/whatsapp.dart';
import '../../widgets/admin/admin_ui.dart';
import '../../widgets/depot_market_card.dart' show DepotPhotoTile;

/// Opens the platform console's Distributor Details sheet: everything the depot
/// submitted — its cylinders and prices, any gas equipment and its delivery
/// zones — plus the owner account behind it, the approve / reject / suspend
/// actions and the paid Featured placement.
///
/// The submitted catalogue is read here rather than counted, so the owner can
/// verify every watched item and fee before approving the depot.
Future<void> showDistributorDetails(
  BuildContext context, {
  required Distributor depot,
  String? ownerEmail,
  List<GasProduct> cylinders = const [],
  List<ShopItem> shopItems = const [],
  List<DeliveryZone> zones = const [],
  required Future<void> Function(Distributor updated) onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _DistributorDetailsSheet(
      depot: depot,
      ownerEmail: ownerEmail,
      cylinders: cylinders,
      shopItems: shopItems,
      zones: zones,
      onChanged: onChanged,
    ),
  );
}

class _DistributorDetailsSheet extends StatefulWidget {
  const _DistributorDetailsSheet({
    required this.depot,
    required this.ownerEmail,
    required this.cylinders,
    required this.shopItems,
    required this.zones,
    required this.onChanged,
  });

  final Distributor depot;
  final String? ownerEmail;
  final List<GasProduct> cylinders;
  final List<ShopItem> shopItems;
  final List<DeliveryZone> zones;
  final Future<void> Function(Distributor updated) onChanged;

  @override
  State<_DistributorDetailsSheet> createState() =>
      _DistributorDetailsSheetState();
}

class _DistributorDetailsSheetState extends State<_DistributorDetailsSheet> {
  late Distributor _depot = widget.depot;
  late final TextEditingController _tagline = TextEditingController(
    text: widget.depot.featuredTagline ?? '',
  );
  bool _busy = false;

  @override
  void dispose() {
    _tagline.dispose();
    super.dispose();
  }

  MarketStrings get _strings => MarketStrings(GazScope.of(context).language);

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setApproval(DistributorApproval status) async {
    final strings = _strings;
    setState(() => _busy = true);
    try {
      final updated = await GazScope.of(context).distributorApi
          .setApproval(_depot.id, status);
      if (!mounted) return;
      setState(() => _depot = updated);
      _toast(strings.approvalUpdated);
      await widget.onChanged(updated);
    } catch (_) {
      _toast(strings.updateFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveFeatured({bool? featured, String? tagline}) async {
    final strings = _strings;
    final nextTagline = tagline ?? _tagline.text;
    setState(() => _busy = true);
    try {
      final updated = await GazScope.of(context).distributorApi.setFeatured(
        _depot.id,
        featured: featured ?? _depot.isFeatured,
        tagline: nextTagline,
      );
      if (!mounted) return;
      setState(() {
        _depot = updated;
        _tagline.text = updated.featuredTagline ?? '';
      });
      _toast(strings.featuredUpdated);
      await widget.onChanged(updated);
    } catch (_) {
      _toast(strings.updateFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openMaps() async {
    final lat = _depot.latitude;
    final lng = _depot.longitude;
    if (lat == null || lng == null) return;
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) _toast(_depot.locationLabel);
    } catch (_) {
      _toast(_depot.locationLabel);
    }
  }

  Future<void> _call() async {
    final result = await callPhone(_depot.phone);
    if (result == PhoneCallResult.unavailable) _toast(_depot.phone);
  }

  Future<void> _whatsapp() async {
    final digits = _depot.phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final opened = await openWhatsApp(Uri.parse('https://wa.me/$digits'));
    if (!opened) _toast(_depot.phone);
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    final tone = switch (_depot.approvalStatus) {
      DistributorApproval.approved => const Color(0xFF0F6B39),
      DistributorApproval.rejected => const Color(0xFFB3261E),
      _ => const Color(0xFF8A5A00),
    };
    final coordinates = _depot.hasPin
        ? '${_depot.latitude!.toStringAsFixed(5)}, '
              '${_depot.longitude!.toStringAsFixed(5)}'
        : null;

    return SafeArea(
      key: const ValueKey('admin-depot-details'),
      top: false,
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.distributorDetails,
                      style: AppText.sectionTitle.copyWith(fontSize: 17),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('admin-details-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: AppColors.inkMuted,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DepotPhotoTile(depot: _depot, size: 92, radius: 14),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _depot.businessName,
                              style: AppText.sectionTitle.copyWith(
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                AdminChip(
                                  label: _depot.approvalStatus.id.toUpperCase(),
                                  color: tone,
                                  background: tone.withValues(alpha: 0.12),
                                ),
                                if (_depot.isFeatured)
                                  AdminChip(
                                    label: strings.featuredBadge,
                                    color: AppColors.white,
                                    background: AppColors.flame,
                                  ),
                                AdminChip(
                                  label: _depot.isOpen
                                      ? strings.openNow
                                      : strings.closedNow,
                                  color: _depot.isOpen
                                      ? const Color(0xFF0F6B39)
                                      : const Color(0xFF8A5A00),
                                  background: _depot.isOpen
                                      ? const Color(0xFFE4F5EA)
                                      : const Color(0xFFFFF4D6),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AdminCard(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                    child: Column(
                      children: [
                        _DetailRow(
                          label: strings.ownerAccount,
                          value: widget.ownerEmail?.trim().isNotEmpty ?? false
                              ? widget.ownerEmail!.trim()
                              : strings.notProvided,
                        ),
                        _DetailRow(
                          label: strings.userId,
                          value: _depot.ownerUserId ?? strings.notProvided,
                        ),
                        _DetailRow(
                          label: strings.depotLabel,
                          value: _depot.locationLabel,
                        ),
                        _DetailRow(
                          label: strings.depotNeighborhood,
                          value: _depot.neighborhood.trim().isEmpty
                              ? strings.notProvided
                              : _depot.neighborhood,
                        ),
                        _DetailRow(
                          label: strings.depotLandmark,
                          value: _depot.depotAddress.trim().isEmpty
                              ? strings.notProvided
                              : _depot.depotAddress,
                        ),
                        _DetailRow(
                          label: strings.businessPhone,
                          value: _depot.phone,
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              _MiniAction(
                                keyName: 'admin-details-call',
                                label: strings.callOwner,
                                icon: Icons.call_rounded,
                                onPressed: _call,
                              ),
                              _MiniAction(
                                keyName: 'admin-details-whatsapp',
                                label: strings.whatsappShort,
                                icon: Icons.chat_rounded,
                                onPressed: _whatsapp,
                              ),
                            ],
                          ),
                        ),
                        _DetailRow(
                          label: strings.brandsLabel,
                          value: _depot.brandsCarried.isEmpty
                              ? strings.notProvided
                              : _depot.brandsCarried.join(', '),
                        ),
                        _DetailRow(
                          label: strings.registrationLabel,
                          value:
                              _depot.registrationNumber ?? strings.notProvided,
                        ),
                        _DetailRow(
                          label: strings.commissionRate,
                          value: strings.commissionPercent(
                            _depot.commissionRate,
                          ),
                        ),
                        _DetailRow(
                          label: strings.pinnedLocation,
                          value: coordinates ?? strings.notPinned,
                          trailing: coordinates == null
                              ? null
                              : _MiniAction(
                                  keyName: 'admin-details-map',
                                  label: strings.openInMaps,
                                  icon: Icons.map_outlined,
                                  onPressed: _openMaps,
                                ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionTitle(
                          label: strings.cylindersLabel,
                          count: widget.cylinders.length,
                        ),
                        if (widget.cylinders.isEmpty)
                          _EmptyLine(strings.noSubmittedCylinders)
                        else
                          for (final cylinder in widget.cylinders)
                            _SubmittedLine(
                              title:
                                  '${cylinder.brand} • ${cylinder.sizeLabel}',
                              detail:
                                  '${strings.refillPrice}: '
                                  '${cylinder.priceFcfa} FCFA',
                              note: cylinder.newCylinderPriceFcfa == null
                                  ? null
                                  : strings.newCylinderLine(
                                      cylinder.newCylinderPriceFcfa!,
                                    ),
                            ),
                        const SizedBox(height: 6),
                        _SectionTitle(
                          label: strings.depotExtras,
                          count: widget.shopItems.length,
                        ),
                        if (widget.shopItems.isEmpty)
                          _EmptyLine(strings.noShopItems)
                        else
                          for (final item in widget.shopItems)
                            _SubmittedLine(
                              title: item.nameEn,
                              detail: item.nameFr,
                              note: '${item.priceFcfa} FCFA',
                            ),
                        const SizedBox(height: 6),
                        _SectionTitle(
                          label: strings.zonesLabel,
                          count: widget.zones.length,
                        ),
                        if (widget.zones.isEmpty)
                          _EmptyLine(strings.noSubmittedZones)
                        else
                          for (final zone in widget.zones)
                            _SubmittedLine(
                              title: zone.neighborhood,
                              detail: strings.deliveryFeeLabel(zone.feeFcfa),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                strings.featuredOnHome,
                                style: AppText.cardTitle.copyWith(fontSize: 13),
                              ),
                            ),
                            Switch(
                              key: const ValueKey('admin-featured-toggle'),
                              value: _depot.isFeatured,
                              activeTrackColor: AppColors.flameSoft,
                              onChanged: _busy
                                  ? null
                                  : (value) => _saveFeatured(featured: value),
                            ),
                          ],
                        ),
                        Text(
                          strings.featuredHelp,
                          style: AppText.label.copyWith(fontSize: 10.5),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const ValueKey('admin-featured-tagline'),
                          controller: _tagline,
                          enabled: !_busy && _depot.isFeatured,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (value) => _saveFeatured(tagline: value),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.ink,
                          ),
                          decoration: InputDecoration(
                            labelText: strings.featuredPartner,
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_depot.approvalStatus != DistributorApproval.approved)
                        _SheetAction(
                          label: strings.approveAction,
                          keyName: 'admin-details-approve',
                          primary: true,
                          onPressed: _busy
                              ? null
                              : () =>
                                    _setApproval(DistributorApproval.approved),
                        ),
                      if (_depot.approvalStatus == DistributorApproval.pending)
                        _SheetAction(
                          label: strings.reject,
                          keyName: 'admin-details-reject',
                          onPressed: _busy
                              ? null
                              : () =>
                                    _setApproval(DistributorApproval.rejected),
                        ),
                      if (_depot.approvalStatus == DistributorApproval.approved)
                        _SheetAction(
                          label: strings.suspend,
                          keyName: 'admin-details-suspend',
                          onPressed: _busy
                              ? null
                              : () =>
                                    _setApproval(DistributorApproval.suspended),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Cylinders (3)": a section of the submitted catalogue.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$label ($count)',
        style: AppText.cardTitle.copyWith(fontSize: 13),
      ),
    );
  }
}

/// One submitted row: its name, and the price or fee the owner will serve.
class _SubmittedLine extends StatelessWidget {
  const _SubmittedLine({required this.title, required this.detail, this.note});

  final String title;
  final String detail;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          Text(detail, style: AppText.label.copyWith(fontSize: 10.5)),
          if (note != null)
            Text(note!, style: AppText.label.copyWith(fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: AppText.label.copyWith(fontSize: 10.5)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label.copyWith(fontSize: 11)),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              height: 1.3,
            ),
          ),
          if (trailing != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: trailing!),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.keyName,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String keyName;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: OutlinedButton.icon(
        key: ValueKey(keyName),
        onPressed: onPressed,
        icon: Icon(icon, size: 13),
        label: Text(label, style: const TextStyle(fontSize: 10.5)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: AppColors.ink,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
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
    final child = Text(label, style: const TextStyle(fontSize: 12));
    return SizedBox(
      height: 38,
      child: primary
          ? FilledButton(
              key: ValueKey(keyName),
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: child,
            )
          : OutlinedButton(
              key: ValueKey(keyName),
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                foregroundColor: AppColors.ink,
              ),
              child: child,
            ),
    );
  }
}
