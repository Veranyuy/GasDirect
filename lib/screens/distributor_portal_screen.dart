import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/distributor_service.dart';
import '../data/location_service.dart';
import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../widgets/depot_location_field.dart';
import '../widgets/depot_photo_field.dart';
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
  const DistributorPortalScreen({
    super.key,
    required this.distributor,
    this.locationService,
  });

  final Distributor distributor;

  /// Injected by tests so re-pinning never asks for a real GPS fix.
  final LocationService? locationService;

  @override
  State<DistributorPortalScreen> createState() =>
      _DistributorPortalScreenState();
}

class _DistributorPortalScreenState extends State<DistributorPortalScreen> {
  int _index = 0;
  bool _toggling = false;
  bool _savingProfile = false;

  /// Collects the owner-editable details and sends them through the gateway.
  /// The verdict and the commission are never part of this form.
  Future<void> _editProfile(Distributor depot) async {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final draft = await showDialog<_ProfileDraft>(
      context: context,
      builder: (_) => _ProfileDialog(
        depot: depot,
        strings: strings,
        locationService: widget.locationService,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() => _savingProfile = true);
    try {
      // The photo lands first: a rejected detail change must not cost the owner
      // the picture they just uploaded.
      if (draft.removePhoto) {
        await state.removeDepotPhoto();
      } else if (draft.photoBytes != null) {
        await state.uploadDepotPhoto(draft.photoBytes!);
      }
      await state.updateDistributorProfile(
        businessName: draft.businessName,
        neighborhood: draft.neighborhood,
        depotAddress: draft.depotAddress,
        phone: draft.phone,
        brandsCarried: draft.brands,
        latitude: draft.latitude,
        longitude: draft.longitude,
      );
      _toast(strings.profileSaved);
    } on DistributorException catch (error) {
      _toast(error.failure == DistributorFailure.invalid
          ? strings.invalidValue
          : strings.saveFailed);
    } catch (_) {
      _toast(strings.saveFailed);
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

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
      // Stock moves while the vendor is on another tab: customers order, ops
      // cancels. The catalogue re-reads itself each time it comes back.
      PortalCatalogueTab(depot: depot, active: _index == 1),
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
          IconButton(
            key: const ValueKey('portal-edit-profile'),
            tooltip: strings.editProfile,
            onPressed: _savingProfile ? null : () => _editProfile(depot),
            icon: const Icon(Icons.edit_outlined, size: 20),
            color: AppColors.inkMuted,
          ),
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

/// What the profile form hands back once its fields are valid.
class _ProfileDraft {
  const _ProfileDraft({
    required this.businessName,
    required this.neighborhood,
    required this.depotAddress,
    required this.phone,
    required this.brands,
    this.latitude,
    this.longitude,
    this.photoBytes,
    this.removePhoto = false,
  });

  final String businessName;
  final String neighborhood;
  final String depotAddress;

  /// A newly picked shop-front photo, uploaded before the details are saved.
  final Uint8List? photoBytes;

  /// True when the owner asked to drop the stored photo.
  final bool removePhoto;

  /// Nine digits, no country prefix; the gateway adds `+237`.
  final String phone;
  final List<String> brands;

  /// The corrected pin, or null when the depot has never had one.
  final double? latitude;
  final double? longitude;
}

/// Edits the details an owner may change. The city, the approval verdict and
/// the commission are deliberately absent: the first keeps zones and riders
/// consistent, and the database pins the last two.
class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({
    required this.depot,
    required this.strings,
    this.locationService,
  });

  final Distributor depot;
  final MarketStrings strings;
  final LocationService? locationService;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final TextEditingController _business =
      TextEditingController(text: widget.depot.businessName);
  late final TextEditingController _neighborhood =
      TextEditingController(text: widget.depot.neighborhood);
  late final TextEditingController _landmark =
      TextEditingController(text: widget.depot.depotAddress);
  late final TextEditingController _phone =
      TextEditingController(text: PaymentPhone.pretty(widget.depot.phone));
  late   final TextEditingController _brands =
      TextEditingController(text: widget.depot.brandsCarried.join(', '));
  Uint8List? _photoBytes;
  bool _removedPhoto = false;
  String? _error;

  /// Opens on the stored pin, so saving without re-pinning keeps it.
  double? _latitude;
  double? _longitude;

  @override
  void initState() {
    super.initState();
    _latitude = widget.depot.latitude;
    _longitude = widget.depot.longitude;
  }

  @override
  void dispose() {
    _business.dispose();
    _neighborhood.dispose();
    _landmark.dispose();
    _phone.dispose();
    _brands.dispose();
    super.dispose();
  }

  void _save() {
    final digits = PaymentPhone.normalize(_phone.text);
    final neighborhood = _neighborhood.text.trim();
    final landmark = _landmark.text.trim();
    if (_business.text.trim().length < 2 ||
        neighborhood.isEmpty ||
        !PaymentPhone.isCameroonNumber(digits)) {
      setState(() => _error = widget.strings.invalidValue);
      return;
    }
    Navigator.of(context).pop(
      _ProfileDraft(
        businessName: _business.text.trim(),
        neighborhood: neighborhood,
        depotAddress: landmark.isEmpty ? neighborhood : landmark,
        phone: digits,
        brands: [
          for (final brand in _brands.text.split(','))
            if (brand.trim().isNotEmpty) brand.trim(),
        ],
        latitude: _latitude,
        longitude: _longitude,
        photoBytes: _photoBytes,
        removePhoto: _removedPhoto && _photoBytes == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(strings.editProfile),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DepotPhotoField(
              strings: strings,
              photoUrl: _removedPhoto ? null : widget.depot.logoUrl,
              bytes: _photoBytes,
              onPick: (bytes) => setState(() {
                _photoBytes = bytes;
                _removedPhoto = false;
              }),
              onRemove: () => setState(() {
                _photoBytes = null;
                _removedPhoto = true;
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('profile-business'),
              controller: _business,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.businessName,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('profile-neighborhood'),
              controller: _neighborhood,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.depotNeighborhood,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('profile-landmark'),
              controller: _landmark,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.depotLandmark,
                hintText: 'Opposite the market, blue gate',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            DepotLocationField(
              strings: strings,
              keyPrefix: 'portal',
              latitude: _latitude,
              longitude: _longitude,
              city: widget.depot.city,
              hint: strings.repinLocationHint,
              locationService: widget.locationService,
              previewHeight: 96,
              onPinned: (fix) => setState(() {
                _latitude = fix.latitude;
                _longitude = fix.longitude;
              }),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('profile-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.businessPhone,
                hintText: '6XX XX XX XX',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('profile-brands'),
              controller: _brands,
              style: const TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.brandsCarried,
                hintText: strings.brandsHint,
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              strings.profileRestricted,
              style: AppText.label.copyWith(fontSize: 10.5, height: 1.35),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB3261E),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            GazScope.of(context).t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('profile-save'),
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.save),
        ),
      ],
    );
  }
}
