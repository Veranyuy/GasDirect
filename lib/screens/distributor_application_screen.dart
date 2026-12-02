import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/distributor_service.dart';
import '../data/location_service.dart';
import '../data/reverse_geocoder.dart';
import '../l10n/gaz_strings.dart';
import '../l10n/legal_strings.dart';
import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../models/distributor_setup.dart';
import '../models/location.dart';
import '../models/shop_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../utils/pinned_address.dart';
import '../widgets/city_picker_field.dart';
import '../widgets/depot_location_field.dart';
import '../widgets/depot_photo_field.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/legal_links.dart';

/// The brands and cylinder sizes the wizard offers, so a depot can set up its
/// catalogue in seconds instead of typing it.
const List<String> _brands = ['Tradex', 'Total', 'SCTM', 'Bocom'];
const List<double> _sizes = [6, 12.5, 35];

/// The gas parts the wizard offers on its optional step.
const List<String> _presets = [
  'regulator',
  'hose',
  'burner',
  'clamps',
  'seals',
  'leak-spray',
];

/// A key fragment for a brand or a size: `Tradex` → `tradex`, `12.5` → `12-5`.
String _slug(Object value) =>
    value.toString().replaceAll('.', '-').replaceAll(' ', '-').toLowerCase();

/// "12.5 kg" from 12.5; 6 → "6 kg".
String _sizeLabel(double size) {
  final text = size == size.roundToDouble()
      ? size.toStringAsFixed(0)
      : size.toStringAsFixed(1);
  return '$text kg';
}

/// "Register as a Gas Distributor": a four-step wizard that sets up the whole
/// storefront — profile and exact GPS spot, cylinders and refill prices, any gas
/// equipment, and the delivery zones — before the platform owner reviews it.
///
/// The application still lands `pending` and every row it creates belongs to the
/// signed-in account; only the database decides the verdict and the commission.
class DistributorApplicationScreen extends StatefulWidget {
  const DistributorApplicationScreen({
    super.key,
    required this.initialCity,
    this.pickPhoto,
    this.locationService,
    this.reverseGeocoder,
  });

  final String initialCity;

  /// Injected by tests so picking never opens the system gallery.
  final DepotPhotoPicker? pickPhoto;

  /// Injected by tests so "Use current location" never asks for a real fix.
  final LocationService? locationService;

  /// Names the town and neighbourhood of the fix; injected by tests.
  final ReverseGeocoder? reverseGeocoder;

  @override
  State<DistributorApplicationScreen> createState() =>
      _DistributorApplicationScreenState();
}

class _DistributorApplicationScreenState
    extends State<DistributorApplicationScreen> {
  static const int _stepCount = 4;

  final TextEditingController _business = TextEditingController();
  final TextEditingController _neighborhood = TextEditingController();
  final TextEditingController _landmark = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _registration = TextEditingController();
  late String _city = widget.initialCity;

  /// The cylinder rows, keyed `brand|size`; every preset is offered up front.
  final Map<String, _CylinderDraft> _cylinders = {};

  /// The accessory rows, keyed by preset id, with the photo picked for each.
  final Map<String, _ShopDraft> _shop = {};

  /// At least one zone is always on screen, so the last cannot be removed.
  final List<_ZoneDraft> _zones = [];

  int _step = 0;
  bool _saving = false;
  bool _prefilled = false;
  String? _error;

  /// The depot's pinned GPS fix, saved with the application so customers are
  /// ranked by their distance to the depot itself, not to its zones.
  double? _latitude;
  double? _longitude;

  /// The neighbourhood this screen filled from the fix, so a later geocoded
  /// name may replace its own guess but never the owner's typing.
  String? _pinnedNeighborhood;

  /// The shop-front photo picked on the form; it uploads with the application.
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    for (final brand in _brands) {
      for (final size in _sizes) {
        _cylinders['$brand|$size'] = _CylinderDraft();
      }
    }
    for (final id in _presets) {
      _shop[id] = _ShopDraft(price: _presetPrice(id));
    }
    _zones.add(_ZoneDraft());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final state = GazScope.of(context);
    _phone.text = PaymentPhone.pretty(state.paymentPhone);
    _business.text = state.customerName;
  }

  @override
  void dispose() {
    _business.dispose();
    _neighborhood.dispose();
    _landmark.dispose();
    _phone.dispose();
    _registration.dispose();
    for (final draft in _cylinders.values) {
      draft.dispose();
    }
    for (final draft in _shop.values) {
      draft.price.dispose();
    }
    for (final draft in _zones) {
      draft.dispose();
    }
    super.dispose();
  }

  MarketStrings get _strings => MarketStrings(GazScope.of(context).language);

  int _presetPrice(String id) => switch (id) {
    'regulator' => 2500,
    'hose' => 1500,
    'burner' => 3000,
    'clamps' => 500,
    'seals' => 800,
    _ => 1200,
  };

  String _presetLabel(MarketStrings strings, String id) => switch (id) {
    'regulator' => strings.equipmentRegulator,
    'hose' => strings.equipmentHose,
    'burner' => strings.equipmentBurner,
    'clamps' => strings.equipmentClamps,
    'seals' => strings.equipmentSeals,
    _ => strings.equipmentLeakSpray,
  };

  String get _stepTitle => switch (_step) {
    0 => _strings.stepProfileTitle,
    1 => _strings.stepCylindersTitle,
    2 => _strings.stepShopTitle,
    _ => _strings.stepZonesTitle,
  };

  String get _stepBody => switch (_step) {
    0 => _strings.stepProfileBody,
    1 => _strings.stepCylindersBody,
    2 => _strings.stepShopBody,
    _ => _strings.stepZonesBody,
  };

  /// A positive price typed in [controller], or null when it is missing or
  /// unusable.
  static int? _price(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value != null && value > 0 ? value : null;
  }

  /// A delivery fee typed in [controller]; free delivery is a real fee.
  static int? _fee(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value != null && value >= 0 ? value : null;
  }

  /// Every cylinder that was ticked with a refill price. A ticked row with no
  /// usable price is left out, and the step's count decides whether to
  /// continue.
  List<SetupCylinder> get _selectedCylinders {
    final cylinders = <SetupCylinder>[];
    for (final brand in _brands) {
      for (final size in _sizes) {
        final draft = _cylinders['$brand|$size']!;
        if (!draft.selected) continue;
        final refill = _price(draft.refill);
        if (refill == null) continue;
        cylinders.add(
          SetupCylinder(
            brand: brand,
            sizeKg: size,
            refillPriceFcfa: refill,
            newCylinderPriceFcfa: _price(draft.newCylinder),
          ),
        );
      }
    }
    return cylinders;
  }

  List<SetupShopItem> get _selectedShopItems {
    final items = <SetupShopItem>[];
    for (final id in _presets) {
      final draft = _shop[id]!;
      if (!draft.selected) continue;
      final price = _price(draft.price);
      if (price == null) continue;
      items.add(
        SetupShopItem(
          nameEn: _presetLabel(MarketStrings(AppLanguage.en), id),
          nameFr: _presetLabel(MarketStrings(AppLanguage.fr), id),
          priceFcfa: price,
          photoBytes: draft.photo,
        ),
      );
    }
    return items;
  }

  List<SetupZone> get _readyZones {
    final zones = <SetupZone>[];
    for (final draft in _zones) {
      final neighborhood = draft.neighborhood.text.trim();
      final fee = _fee(draft.fee);
      if (neighborhood.isEmpty || fee == null) continue;
      zones.add(
        SetupZone(
          neighborhood: neighborhood,
          feeFcfa: fee,
          latitude: _latitude,
          longitude: _longitude,
        ),
      );
    }
    return zones;
  }

  /// The reason the current step cannot continue, or null when it can.
  String? get _stepError {
    final strings = _strings;
    if (_step == 0) {
      if (_business.text.trim().length < 2 ||
          _city.trim().isEmpty ||
          _neighborhood.text.trim().isEmpty ||
          !PaymentPhone.isCameroonNumber(PaymentPhone.normalize(_phone.text))) {
        return strings.applicationInvalid;
      }
      return null;
    }
    if (_step == 1) {
      final ticked = _cylinders.values.where((draft) => draft.selected);
      if (ticked.isEmpty) return strings.atLeastOneCylinder;
      // A ticked row still needs a refill price before it may continue.
      return _selectedCylinders.length == ticked.length
          ? null
          : strings.atLeastOneCylinder;
    }
    if (_step == 2) return null;
    if (_zones.every((draft) => draft.neighborhood.text.trim().isEmpty)) {
      return strings.atLeastOneZone;
    }
    return _readyZones.isEmpty ? strings.atLeastOneZone : null;
  }

  void _continue() {
    if (_step == 0) setState(() => _error = _stepError);
    if (_stepError != null) {
      setState(() => _error = _stepError);
      return;
    }
    setState(() {
      _error = null;
      _step = _step < _stepCount - 1 ? _step + 1 : _step;
    });
  }

  void _back() {
    setState(() {
      _error = null;
      if (_step > 0) _step--;
    });
  }

  /// One tap fills the first empty zone with the neighbourhood the customer
  /// already registered, so a depot on the launch city starts in one tap.
  void _useMyNeighborhood() {
    final state = GazScope.of(context);
    final zone = state.zoneName.trim();
    final landmark = state.landmark.trim();
    final neighborhood = zone.isNotEmpty
        ? zone.split(',').first.trim()
        : landmark.isNotEmpty
        ? landmark
        : state.city;
    if (neighborhood.isEmpty) return;
    final draft = _zones.firstWhere(
      (row) => row.neighborhood.text.trim().isEmpty,
      orElse: () => _zones.first,
    );
    setState(() => draft.neighborhood.text = neighborhood);
  }

  void _addZone() {
    setState(() => _zones.add(_ZoneDraft()));
  }

  void _removeZone(int index) {
    if (_zones.length <= 1) return;
    setState(() => _zones.removeAt(index).dispose());
  }

  Future<void> _pickShopPhoto(String id) async {
    final draft = _shop[id]!;
    final picked = await (widget.pickPhoto ?? pickDepotPhoto)();
    if (picked == null || !mounted) return;
    final strings = _strings;
    if (picked.isEmpty || picked.length > kShopImageMaxBytes) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(strings.photoTooLarge)));
      return;
    }
    setState(() => draft.photo = picked);
  }

  /// Pins the depot on the device fix, then names the town and neighbourhood
  /// the fix falls in. Both are only suggestions: the fields stay editable.
  ///
  /// The coordinates are saved and shown the moment the fix lands, before any
  /// lookup; the geocoder then replaces the nearest-town guess with the name
  /// locals use, and a failed lookup simply leaves the guess in place.
  Future<void> _applyPin(LocationFix fix) async {
    final zones = GazScope.of(context).zones;
    final nearest = pinnedAddressFor(
      latitude: fix.latitude,
      longitude: fix.longitude,
      zones: zones,
    );
    setState(() {
      _latitude = fix.latitude;
      _longitude = fix.longitude;
      if (nearest.city != null) _city = nearest.city!;
      _suggestNeighborhood(nearest.neighborhood);
    });

    final place = await (widget.reverseGeocoder ??
            const NominatimReverseGeocoder())
        .lookup(fix.latitude, fix.longitude);
    if (!mounted || place == null) return;

    final resolved = resolvedAddressFor(
      latitude: fix.latitude,
      longitude: fix.longitude,
      zones: zones,
      place: place,
    );
    setState(() {
      if (resolved.city != null) _city = resolved.city!;
      _suggestNeighborhood(resolved.neighborhood);
    });
  }

  /// Names the area only while the field is empty or still holds the previous
  /// automatic guess: text the owner typed is never overwritten.
  void _suggestNeighborhood(String? value) {
    if (value == null) return;
    final current = _neighborhood.text.trim();
    if (current.isNotEmpty && current != _pinnedNeighborhood) return;
    _neighborhood.text = value;
    _pinnedNeighborhood = value;
  }

  Future<void> _submit() async {
    final state = GazScope.of(context);
    final strings = _strings;
    if (_stepError != null) {
      setState(() => _error = _stepError);
      return;
    }
    final setup = DistributorSetup(
      cylinders: _selectedCylinders,
      shopItems: _selectedShopItems,
      zones: _readyZones,
    );
    if (!setup.isReady) {
      setState(() => _error = strings.setupInvalid);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.applyAsDistributor(
        DistributorApplication(
          businessName: _business.text,
          city: _city,
          neighborhood: _neighborhood.text,
          depotAddress: _landmark.text.trim().isEmpty
              ? _neighborhood.text.trim()
              : _landmark.text,
          phone: PaymentPhone.normalize(_phone.text),
          registrationNumber: _registration.text,
          latitude: _latitude,
          longitude: _longitude,
          brandsCarried: [
            for (final cylinder in setup.cylinders) cylinder.brand,
          ],
        ),
        setup: setup,
        photoBytes: _photo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(strings.applicationSent)));
      Navigator.of(context).pop(true);
    } on DistributorException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.failure) {
          DistributorFailure.alreadyRegistered => strings.applicationExists,
          DistributorFailure.invalid => strings.applicationInvalid,
          _ => strings.applicationFailed,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = strings.applicationFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: strings.distributorApplyTitle),
            _Progress(
              step: _step,
              total: _stepCount,
              label: strings.stepOf(_step + 1, _stepCount),
              title: _stepTitle,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_stepBody, style: AppText.label.copyWith(height: 1.4)),
                    const SizedBox(height: 14),
                    ..._stepContent(strings, state),
                    if (_step == 0) ..._legalStep(state),
                    if (_error != null) ..._errorStep(),
                  ],
                ),
              ),
            ),
            _Footer(
              strings: strings,
              step: _step,
              last: _step == _stepCount - 1,
              saving: _saving,
              onBack: _back,
              onNext: _continue,
              onSubmit: _submit,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepContent(MarketStrings strings, AppState state) {
    switch (_step) {
      case 0:
        return _profileStep(strings, state);
      case 1:
        return _cylinderStep(strings);
      case 2:
        return _shopStep(strings);
      default:
        return _zoneStep(strings);
    }
  }

  List<Widget> _profileStep(MarketStrings strings, AppState state) => [
    Container(
      padding: const EdgeInsets.all(12),
      decoration: _fieldDecoration(),
      child: DepotPhotoField(
        strings: strings,
        bytes: _photo,
        enabled: !_saving,
        pickPhoto: widget.pickPhoto,
        onPick: (bytes) => setState(() => _photo = bytes),
        onRemove: () => setState(() => _photo = null),
      ),
    ),
    const SizedBox(height: 14),
    _Label(strings.businessName),
    TextField(
      key: const ValueKey('distributor-business'),
      controller: _business,
      enabled: !_saving,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(hintText: 'Molyko Gas Hub'),
    ),
    const SizedBox(height: 12),
    CityPickerField(
      key: const ValueKey('distributor-city'),
      label: strings.cityLabel,
      value: _city,
      enabled: !_saving,
      onChanged: (city) => setState(() => _city = city),
    ),
    const SizedBox(height: 12),
    DepotLocationField(
      strings: strings,
      enabled: !_saving,
      latitude: _latitude,
      longitude: _longitude,
      city: _city,
      locationService: widget.locationService,
      onPinned: _applyPin,
    ),
    const SizedBox(height: 12),
    _Label(strings.depotNeighborhood),
    TextField(
      key: const ValueKey('distributor-neighborhood'),
      controller: _neighborhood,
      enabled: !_saving,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(hintText: 'Molyko'),
    ),
    const SizedBox(height: 12),
    _Label(strings.depotLandmark),
    TextField(
      key: const ValueKey('distributor-landmark'),
      controller: _landmark,
      enabled: !_saving,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Opposite the market, blue gate',
      ),
    ),
    const SizedBox(height: 12),
    _Label(strings.businessPhone),
    TextField(
      key: const ValueKey('distributor-phone'),
      controller: _phone,
      enabled: !_saving,
      keyboardType: TextInputType.phone,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      decoration: const InputDecoration(hintText: '6XX XX XX XX'),
    ),
    const SizedBox(height: 12),
    _Label(strings.registrationNumber),
    TextField(
      key: const ValueKey('distributor-registration'),
      controller: _registration,
      enabled: !_saving,
      decoration: const InputDecoration(hintText: 'NIU / RCCM'),
    ),
  ];

  List<Widget> _cylinderStep(MarketStrings strings) => [
    for (final brand in _brands) ...[
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(brand, style: AppText.cardTitle.copyWith(fontSize: 13)),
      ),
      for (final size in _sizes)
        _CylinderRow(
          brand: brand,
          size: size,
          draft: _cylinders['$brand|$size']!,
          strings: strings,
          enabled: !_saving,
          onToggle: (selected) =>
              setState(() => _cylinders['$brand|$size']!.selected = selected),
        ),
      const SizedBox(height: 10),
    ],
  ];

  List<Widget> _shopStep(MarketStrings strings) => [
    for (final id in _presets)
      _ShopRow(
        id: id,
        label: _presetLabel(strings, id),
        draft: _shop[id]!,
        strings: strings,
        enabled: !_saving,
        onToggle: (selected) => setState(() => _shop[id]!.selected = selected),
        onPhoto: () => _pickShopPhoto(id),
      ),
  ];

  List<Widget> _zoneStep(MarketStrings strings) => [
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('zone-prefill'),
        onPressed: _saving ? null : _useMyNeighborhood,
        icon: const Icon(Icons.my_location_rounded, size: 16),
        label: Text(strings.zonePrefill),
        style: TextButton.styleFrom(foregroundColor: AppColors.flame),
      ),
    ),
    const SizedBox(height: 4),
    for (var index = 0; index < _zones.length; index++) ...[
      _ZoneRow(
        index: index,
        draft: _zones[index],
        strings: strings,
        enabled: !_saving,
        removable: _zones.length > 1,
        onRemove: () => _removeZone(index),
      ),
      const SizedBox(height: 10),
    ],
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('zone-add'),
        onPressed: _saving ? null : _addZone,
        icon: const Icon(Icons.add_rounded, size: 16),
        label: Text(strings.addZone),
        style: TextButton.styleFrom(foregroundColor: AppColors.flame),
      ),
    ),
  ];

  List<Widget> _legalStep(AppState state) => [
    const SizedBox(height: 18),
    LegalConsentLinks(
      keyPrefix: 'distributor-legal',
      intro: LegalStrings(state.language).consentRegistration,
    ),
  ];

  List<Widget> _errorStep() => [
    const SizedBox(height: 12),
    Text(
      _error!,
      key: const ValueKey('wizard-error'),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Color(0xFFB3261E),
      ),
    ),
  ];

  BoxDecoration _fieldDecoration() => BoxDecoration(
    color: AppColors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: AppColors.line),
  );
}

/// "Step 2 of 4" and the step's title above a progress bar.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.step,
    required this.total,
    required this.label,
    required this.title,
  });

  final int step;
  final int total;
  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  key: const ValueKey('wizard-step-title'),
                  style: AppText.sectionTitle.copyWith(fontSize: 15),
                ),
              ),
              Text(
                label,
                key: const ValueKey('wizard-step-label'),
                style: AppText.label.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (step + 1) / total,
              minHeight: 5,
              backgroundColor: AppColors.line,
              color: AppColors.flame,
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.strings,
    required this.step,
    required this.last,
    required this.saving,
    required this.onBack,
    required this.onNext,
    required this.onSubmit,
  });

  final MarketStrings strings;

  /// The step number, so the back button only shows after the first one.
  final int step;
  final bool last;
  final bool saving;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          if (step > 0) ...[
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  key: const ValueKey('wizard-back'),
                  onPressed: saving ? null : onBack,
                  child: Text(strings.backLabel),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: step > 0 ? 2 : 1,
            child: SizedBox(
              height: 48,
              child: FilledButton(
                key: ValueKey(last ? 'submit-distributor' : 'wizard-next'),
                onPressed: saving ? null : (last ? onSubmit : onNext),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.flame,
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.white,
                        ),
                      )
                    : Text(
                        last
                            ? strings.submitApplication
                            : strings.continueLabel,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One cylinder the depot may sell: a checkbox and, once ticked, its refill
/// price and the optional new-cylinder price.
class _CylinderRow extends StatelessWidget {
  const _CylinderRow({
    required this.brand,
    required this.size,
    required this.draft,
    required this.strings,
    required this.enabled,
    required this.onToggle,
  });

  final String brand;
  final double size;
  final _CylinderDraft draft;
  final MarketStrings strings;
  final bool enabled;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final key = '${_slug(brand)}-${_slug(size)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(4, 2, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: draft.selected ? AppColors.flameSoft : AppColors.line,
          width: draft.selected ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Checkbox(
                key: ValueKey('cyl-$key'),
                value: draft.selected,
                activeColor: AppColors.flame,
                onChanged: enabled ? (value) => onToggle(value ?? false) : null,
              ),
              Expanded(
                child: Text(
                  _sizeLabel(size),
                  style: AppText.cardTitle.copyWith(fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (draft.selected) ...[
            const SizedBox(height: 2),
            TextField(
              key: ValueKey('cyl-refill-$key'),
              controller: draft.refill,
              enabled: enabled,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.refillPrice,
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: ValueKey('cyl-new-$key'),
              controller: draft.newCylinder,
              enabled: enabled,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.newCylinderPrice,
                isDense: true,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One optional gas part: a checkbox, its price once ticked and a photo.
class _ShopRow extends StatelessWidget {
  const _ShopRow({
    required this.id,
    required this.label,
    required this.draft,
    required this.strings,
    required this.enabled,
    required this.onToggle,
    required this.onPhoto,
  });

  final String id;
  final String label;
  final _ShopDraft draft;
  final MarketStrings strings;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(4, 2, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: draft.selected ? AppColors.flameSoft : AppColors.line,
          width: draft.selected ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Checkbox(
                key: ValueKey('shop-preset-$id'),
                value: draft.selected,
                activeColor: AppColors.flame,
                onChanged: enabled ? (value) => onToggle(value ?? false) : null,
              ),
              Expanded(
                child: Text(
                  label,
                  style: AppText.cardTitle.copyWith(fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (draft.selected) ...[
            const SizedBox(height: 2),
            TextField(
              key: ValueKey('shop-price-$id'),
              controller: draft.price,
              enabled: enabled,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: strings.itemPrice,
                isDense: true,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (draft.photo != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.image_rounded,
                      size: 18,
                      key: ValueKey('shop-photo-preview-$id'),
                      color: AppColors.flame,
                    ),
                  ),
                TextButton.icon(
                  key: ValueKey('shop-photo-$id'),
                  onPressed: enabled ? onPhoto : null,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 15),
                  label: Text(
                    draft.photo != null
                        ? strings.changePhoto
                        : strings.addPhoto,
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 30),
                    foregroundColor: AppColors.flame,
                    textStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One delivery zone: the neighbourhood and the fee the depot charges there.
class _ZoneRow extends StatelessWidget {
  const _ZoneRow({
    required this.index,
    required this.draft,
    required this.strings,
    required this.enabled,
    required this.removable,
    required this.onRemove,
  });

  final int index;
  final _ZoneDraft draft;
  final MarketStrings strings;
  final bool enabled;
  final bool removable;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: ValueKey('zone-neighborhood-$index'),
            controller: draft.neighborhood,
            enabled: enabled,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 13, color: AppColors.ink),
            decoration: InputDecoration(
              labelText: strings.zoneName,
              isDense: true,
              hintText: 'Molyko',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: ValueKey('zone-fee-$index'),
            controller: draft.fee,
            enabled: enabled,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 13, color: AppColors.ink),
            decoration: InputDecoration(
              labelText: strings.deliveryFee,
              isDense: true,
            ),
          ),
          if (removable)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: ValueKey('zone-remove-$index'),
                onPressed: enabled ? onRemove : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  foregroundColor: const Color(0xFFB3261E),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(strings.removeZone),
              ),
            ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5, left: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}

/// One ticked cylinder's prices, kept with the widget so typing survives a
/// rebuild and the step can be revisited without losing the entry.
class _CylinderDraft {
  bool selected = false;
  final TextEditingController refill = TextEditingController();
  final TextEditingController newCylinder = TextEditingController();

  void dispose() {
    refill.dispose();
    newCylinder.dispose();
  }
}

/// One optional gas part's price and the photo picked for it.
class _ShopDraft {
  _ShopDraft({required int price})
    : price = TextEditingController(text: '$price');

  bool selected = false;
  final TextEditingController price;
  Uint8List? photo;
}

/// One delivery zone's neighbourhood and fee.
class _ZoneDraft {
  final TextEditingController neighborhood = TextEditingController();
  final TextEditingController fee = TextEditingController();

  void dispose() {
    neighborhood.dispose();
    fee.dispose();
  }
}
