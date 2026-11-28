import 'package:flutter/material.dart';

import '../data/rider_service.dart';
import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../widgets/gaz_top_bar.dart';

/// The "Become a Dispatch Rider" form.
///
/// Only a signed-in account reaches it: the application is linked to `auth.uid()`
/// and the database accepts exactly one pending row per account. The verdict is
/// never asked for here — an admin approves or rejects it in the Admin Panel.
class RiderApplicationScreen extends StatefulWidget {
  const RiderApplicationScreen({super.key});

  @override
  State<RiderApplicationScreen> createState() => _RiderApplicationScreenState();
}

class _RiderApplicationScreenState extends State<RiderApplicationScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _plate = TextEditingController();
  final TextEditingController _idNumber = TextEditingController();

  String _city = 'Buea';
  String? _distributorId;
  List<Distributor> _depots = const [];
  bool _depotsLoading = false;
  String _vehicleType = 'motorbike';
  bool _usesApp = true;
  bool _prefilled = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final state = GazScope.of(context);
    _name.text = state.customerName;
    _phone.text = PaymentPhone.pretty(state.paymentPhone);
    _adoptAccountProfile(state);
    _loadDepots(state);
  }

  /// Approved depots in the rider's city: a rider can only join a depot in
  /// their own city, and the database refuses anything else.
  Future<void> _loadDepots(AppState state) async {
    setState(() => _depotsLoading = true);
    final depots = await state.distributorsInCity(_city);
    if (!mounted) return;
    setState(() {
      _depots = depots;
      _depotsLoading = false;
      if (!depots.any((depot) => depot.id == _distributorId)) {
        _distributorId = depots.isEmpty ? null : depots.first.id;
      }
    });
  }

  /// Fills the name and phone the account carries from sign-up when this
  /// device has neither. Anything already in the fields wins.
  Future<void> _adoptAccountProfile(AppState state) async {
    final profile = await state.accountProfile();
    if (!mounted) return;
    if (profile.name.isEmpty && profile.phone.isEmpty) return;
    setState(() {
      if (_name.text.trim().isEmpty && profile.name.isNotEmpty) {
        _name.text = profile.name;
      }
      if (_phone.text.trim().isEmpty && profile.phone.isNotEmpty) {
        _phone.text = PaymentPhone.pretty(profile.phone);
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _plate.dispose();
    _idNumber.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final state = GazScope.of(context);
    final t = state.t;

    if (!state.isSignedIn) {
      setState(() => _error = t.riderSignInRequired);
      return;
    }
    if (_name.text.trim().length < 2 ||
        !PaymentPhone.isCameroonNumber(_phone.text) ||
        _plate.text.trim().isEmpty ||
        _idNumber.text.trim().isEmpty ||
        _distributorId == null) {
      setState(() => _error = t.riderApplicationInvalid);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.applyAsRider(
        RiderApplication(
          fullName: _name.text,
          phone: _phone.text,
          city: _city,
          vehicleType: _vehicleType,
          plateNumber: _plate.text,
          idNumber: _idNumber.text,
          usesApp: _usesApp,
          distributorId: _distributorId ?? '',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.riderApplicationSent)));
      Navigator.of(context).pop(true);
    } on RiderException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (error.failure) {
          RiderFailure.alreadyRegistered => t.riderApplicationExists,
          RiderFailure.notSignedIn => t.riderSignInRequired,
          RiderFailure.invalid => t.riderApplicationInvalid,
          RiderFailure.rejected ||
          RiderFailure.notApproved ||
          RiderFailure.unavailable =>
            t.riderApplicationFailed,
        };
      });
    } catch (error) {
      debugPrint('GazDirect: rider application failed ($error)');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.riderApplicationFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: t.riderApplicationTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Text(t.riderApplicationIntro, style: AppText.label),
                  const SizedBox(height: 16),
                  _Field(
                    fieldKey: const ValueKey('rider-apply-name'),
                    controller: _name,
                    label: t.riderFullName,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                  _Field(
                    fieldKey: const ValueKey('rider-apply-phone'),
                    controller: _phone,
                    label: t.riderPhone,
                    hint: t.profilePhoneHint,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('rider-apply-city'),
                    initialValue: _city,
                    decoration: InputDecoration(
                      labelText: t.riderCity,
                      isDense: true,
                    ),
                    items: [
                      for (final city in kServiceCities)
                        DropdownMenuItem(value: city, child: Text(city)),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value == null || value == _city) return;
                            setState(() {
                              _city = value;
                              _distributorId = null;
                            });
                            _loadDepots(state);
                          },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('rider-apply-depot'),
                    initialValue: _distributorId,
                    decoration: InputDecoration(
                      labelText:
                          MarketStrings(state.language).depotLabel,
                      isDense: true,
                    ),
                    items: [
                      for (final depot in _depots)
                        DropdownMenuItem(
                          value: depot.id,
                          child: Text(
                            depot.businessName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _busy || _depotsLoading
                        ? null
                        : (value) => setState(() => _distributorId = value),
                  ),
                  if (_depots.isEmpty && !_depotsLoading)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 2),
                      child: Text(
                        MarketStrings(state.language).noDepotsIn(_city),
                        style: AppText.label.copyWith(
                          fontSize: 10.5,
                          color: const Color(0xFF8A5A00),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('rider-apply-vehicle'),
                    initialValue: _vehicleType,
                    decoration: InputDecoration(
                      labelText: t.riderVehicle,
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'motorbike',
                        child: Text(t.riderMotorbike),
                      ),
                      DropdownMenuItem(
                        value: 'tricycle',
                        child: Text(t.riderTricycle),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _vehicleType = value);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  _Field(
                    fieldKey: const ValueKey('rider-apply-plate'),
                    controller: _plate,
                    label: t.riderPlate,
                    hint: t.riderPlateHint,
                    textCapitalization: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 12),
                  _Field(
                    fieldKey: const ValueKey('rider-apply-id'),
                    controller: _idNumber,
                    label: t.riderIdNumber,
                    textCapitalization: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 18),
                  Text(t.riderDeviceMode, style: AppText.cardTitle),
                  const SizedBox(height: 8),
                  _DeviceModeOption(
                    optionKey: const ValueKey('rider-apply-uses-app'),
                    selected: _usesApp,
                    icon: Icons.smartphone_rounded,
                    title: t.riderUsesAppLabel,
                    body: t.riderUsesAppHint,
                    onTap: _busy ? null : () => setState(() => _usesApp = true),
                  ),
                  const SizedBox(height: 8),
                  _DeviceModeOption(
                    optionKey: const ValueKey('rider-apply-phone-only'),
                    selected: !_usesApp,
                    icon: Icons.call_rounded,
                    title: t.riderPhoneOnlyLabel,
                    body: t.riderPhoneOnlyHint,
                    onTap: _busy
                        ? null
                        : () => setState(() => _usesApp = false),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      key: const ValueKey('rider-apply-error'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFA32424),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: const ValueKey('rider-apply-submit'),
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ink,
                      ),
                      child: Text(t.riderSubmitApplication),
                    ),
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

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
      ),
    );
  }
}

class _DeviceModeOption extends StatelessWidget {
  const _DeviceModeOption({
    required this.optionKey,
    required this.selected,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final Key optionKey;
  final bool selected;
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: optionKey,
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.flame : AppColors.line,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? AppColors.flame : AppColors.inkMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.cardTitle.copyWith(fontSize: 13),
                    ),
                    Text(
                      body,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 18,
                color: selected ? AppColors.flame : AppColors.inkFaint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
