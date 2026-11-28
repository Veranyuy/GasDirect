import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/market_strings.dart';
import '../../models/delivery_zone.dart';
import '../../models/distributor.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/market_ui.dart';

/// Neighbourhoods the depot delivers to, each with its own fee.
class PortalZonesTab extends StatefulWidget {
  const PortalZonesTab({super.key, required this.depot});

  final Distributor depot;

  @override
  State<PortalZonesTab> createState() => _PortalZonesTabState();
}

class _PortalZonesTabState extends State<PortalZonesTab> {
  List<DeliveryZone> _zones = const [];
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
      final zones =
          await GazScope.of(context).distributorApi.zones(widget.depot.id);
      if (!mounted) return;
      setState(() {
        _zones = zones;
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

  Future<void> _edit([DeliveryZone? zone]) async {
    final draft = await showDialog<_ZoneDraft>(
      context: context,
      builder: (_) => _ZoneDialog(zone: zone, strings: _strings),
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.saveZone(
            id: zone?.id,
            distributorId: widget.depot.id,
            city: widget.depot.city,
            neighborhood: draft.neighborhood,
            feeFcfa: draft.fee,
          );
      _toast(_strings.zoneSaved);
      await _load();
    } catch (_) {
      _toast(_strings.saveFailed);
    }
  }

  Future<void> _delete(DeliveryZone zone) async {
    final strings = _strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(strings.delete),
        content: Text(strings.deleteZoneBody(zone.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              GazScope.of(context).t.dispatchCancel,
              style: const TextStyle(color: AppColors.inkMuted),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB3261E),
            ),
            child: Text(strings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.deleteZone(zone.id);
      await _load();
    } catch (_) {
      _toast(strings.saveFailed);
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
    final strings = _strings;
    if (_loading) return const MarketLoading();
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.saveFailed, style: AppText.label),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _load, child: Text(strings.save)),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
      children: [
        MarketSectionTitle(
          title: '${strings.tabPortalZones} · ${widget.depot.city}',
          trailing: TextButton.icon(
            key: const ValueKey('portal-add-zone'),
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: Text(strings.addZone),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.flame,
              textStyle: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (_zones.isEmpty)
          MarketCard(child: MarketEmpty(message: strings.noZones))
        else
          for (final zone in _zones)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MarketCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            zone.neighborhood,
                            style: AppText.cardTitle.copyWith(fontSize: 13),
                          ),
                          Text(
                            '${strings.deliveryFee}: ${fcfa(zone.feeFcfa)} FCFA',
                            style: AppText.label.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey('portal-edit-zone-${zone.id}'),
                      onPressed: () => _edit(zone),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      color: AppColors.inkMuted,
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      key: ValueKey('portal-delete-zone-${zone.id}'),
                      onPressed: () => _delete(zone),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      color: AppColors.inkMuted,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _ZoneDraft {
  const _ZoneDraft({required this.neighborhood, required this.fee});

  final String neighborhood;
  final int fee;
}

class _ZoneDialog extends StatefulWidget {
  const _ZoneDialog({required this.strings, this.zone});

  final MarketStrings strings;
  final DeliveryZone? zone;

  @override
  State<_ZoneDialog> createState() => _ZoneDialogState();
}

class _ZoneDialogState extends State<_ZoneDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.zone?.neighborhood ?? '');
  late final TextEditingController _fee =
      TextEditingController(text: '${widget.zone?.feeFcfa ?? 1000}');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _fee.dispose();
    super.dispose();
  }

  void _save() {
    final fee = int.tryParse(_fee.text.trim());
    if (_name.text.trim().isEmpty || fee == null || fee < 0) {
      setState(() => _error = widget.strings.invalidValue);
      return;
    }
    Navigator.of(context).pop(
      _ZoneDraft(neighborhood: _name.text, fee: fee),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(strings.addZone),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('zone-name'),
            controller: _name,
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
            decoration: InputDecoration(
              labelText: strings.zoneName,
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('zone-fee'),
            controller: _fee,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
            decoration: InputDecoration(
              labelText: strings.deliveryFee,
              isDense: true,
            ),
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            GazScope.of(context).t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('save-zone'),
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.save),
        ),
      ],
    );
  }
}
