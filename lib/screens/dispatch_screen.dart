import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/order_feed.dart';
import '../l10n/gaz_strings.dart';
import '../models/order.dart';
import '../models/rider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/gaz_top_bar.dart';

/// Opens the hidden ops console after the 4-digit dispatch PIN (2370).
Future<void> openDispatchConsole(BuildContext context) async {
  final state = GazScope.of(context);
  HapticFeedback.mediumImpact();

  if (!state.dispatchUnlocked) {
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => const _DispatchPinDialog(),
    );
    if (pin == null || !context.mounted) return;

    final unlocked = await state.unlockDispatch(pin);
    if (!context.mounted) return;
    if (!unlocked) {
      final t = state.t;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              switch (state.dispatchError) {
                'locked' => t.dispatchPinLocked,
                'offline' => t.dispatchOffline,
                _ => t.dispatchPinError,
              },
            ),
          ),
        );
      return;
    }
  }

  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const DispatchScreen()),
  );
}

class _DispatchPinDialog extends StatefulWidget {
  const _DispatchPinDialog();

  @override
  State<_DispatchPinDialog> createState() => _DispatchPinDialogState();
}

class _DispatchPinDialogState extends State<_DispatchPinDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _controller.text.trim();
    if (pin.length < 4) return;
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
              Icons.admin_panel_settings_outlined,
              size: 18,
              color: AppColors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t.dispatchAccess,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.dispatchPinPrompt, style: AppText.label),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('dispatch-pin'),
            controller: _controller,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              hintText: t.dispatchPinHint,
              counterText: '',
              hintStyle: const TextStyle(
                fontSize: 13,
                letterSpacing: 0,
                fontWeight: FontWeight.w500,
                color: AppColors.inkFaint,
              ),
              filled: true,
              fillColor: AppColors.canvas,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: AppColors.flame,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.inkMuted),
          child: Text(t.dispatchCancel),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
          child: Text(t.dispatchUnlock),
        ),
      ],
    );
  }
}

/// Rider / ops console: advance orders through the five dispatch steps and
/// nudge the rider's GPS pin. All writes carry the dispatch token.
class DispatchScreen extends StatefulWidget {
  const DispatchScreen({super.key});

  @override
  State<DispatchScreen> createState() => _DispatchScreenState();
}

class _DispatchScreenState extends State<DispatchScreen> {
  List<Order> _orders = const [];
  List<Rider> _riders = const [];
  Rider? _rider;
  bool _loading = true;
  bool _busy = false;
  bool _started = false;
  String? _error;
  StreamSubscription<IncomingOrder>? _incoming;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final state = GazScope.of(context);
    _incoming = state.incomingDispatchOrders.listen(
      (_) => _load(silent: true),
      onError: (Object error) =>
          debugPrint('GazDirect: dispatch stream error ($error)'),
    );
    _load();
  }

  @override
  void dispose() {
    _incoming?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final state = GazScope.of(context);
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final orders = await state.dispatchActiveOrders();
      final riders = await state.dispatchRiders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _riders = riders;
        _rider = riders.isEmpty ? null : riders.first;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _advance(Order order) async {
    final state = GazScope.of(context);
    setState(() => _busy = true);
    try {
      var updated = order;
      final rider = _rider;
      if (updated.rider == null && rider != null) {
        updated = await state.dispatchAssignRider(updated, rider);
      }
      updated = await state.dispatchAdvance(updated);
      if (!mounted) return;
      setState(() {
        _merge(updated);
        _busy = false;
      });
      _snack(state.t.dispatchUpdated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  Future<void> _assignRider(Order order) async {
    final state = GazScope.of(context);
    final rider = await _chooseRider(state);
    if (rider == null) return;
    setState(() {
      _rider = rider;
      _busy = true;
    });
    try {
      final updated = await state.dispatchAssignRider(order, rider);
      if (!mounted) return;
      setState(() {
        _merge(updated);
        _busy = false;
      });
      _snack(state.t.dispatchUpdated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  /// One rider assigns directly; several open a picker so dispatch is not
  /// limited to the first row in the table.
  Future<Rider?> _chooseRider(AppState state) async {
    if (_riders.isEmpty) {
      _snack(state.t.dispatchNoRiders);
      return null;
    }
    if (_riders.length == 1) return _riders.first;
    return showModalBottomSheet<Rider>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text(state.t.dispatchChooseRider, style: AppText.sectionTitle),
            ),
            for (final rider in _riders)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.flameSoft,
                  child: Text(
                    rider.initials,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.flame,
                    ),
                  ),
                ),
                title: Text(
                  rider.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${rider.bikePlate} · ${rider.isOnline ? state.t.dispatchRiderOnline : state.t.dispatchRiderOffline}',
                  style: AppText.label,
                ),
                onTap: () => Navigator.of(sheetContext).pop(rider),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _simulateGps(Order order) async {
    final state = GazScope.of(context);
    final rider = _rider;
    if (rider == null) return;
    setState(() => _busy = true);
    try {
      final latitude =
          rider.latitude + (order.latitude - rider.latitude) * 0.28;
      final longitude =
          rider.longitude + (order.longitude - rider.longitude) * 0.28;
      final updated = await state.dispatchMoveRider(
        rider,
        latitude: latitude,
        longitude: longitude,
        isOnline: true,
      );
      if (!mounted) return;
      setState(() {
        _rider = updated;
        _busy = false;
      });
      _snack(state.t.dispatchRiderPing);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  Future<void> _toggleOnline() async {
    final state = GazScope.of(context);
    final rider = _rider;
    if (rider == null) return;
    setState(() => _busy = true);
    try {
      final updated = await state.dispatchMoveRider(
        rider,
        latitude: rider.latitude,
        longitude: rider.longitude,
        isOnline: !rider.isOnline,
      );
      if (!mounted) return;
      setState(() {
        _rider = updated;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(state.t.dispatchUpdateFailed);
    }
  }

  Future<void> _lock() async {
    final state = GazScope.of(context);
    await state.lockDispatch();
    if (mounted) Navigator.of(context).maybePop();
  }

  void _merge(Order updated) {
    final next = List.of(_orders);
    final index = next.indexWhere((order) => order.id == updated.id);
    if (!updated.status.isActive) {
      if (index >= 0) next.removeAt(index);
    } else if (index >= 0) {
      next[index] = updated;
    } else {
      next.insert(0, updated);
    }
    _orders = next;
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
            GazTopBar(
              title: t.dispatchTitle,
              trailing: _OpsBadge(label: t.dispatchLive, onLock: _lock),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.flame,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    _RiderCard(
                      strings: t,
                      rider: _rider,
                      riders: _riders,
                      busy: _busy,
                      onToggleOnline: _toggleOnline,
                      onSelect: (rider) => setState(() => _rider = rider),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.dispatchIncoming,
                            style: AppText.sectionTitle,
                          ),
                        ),
                        if (_orders.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.flameSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${_orders.length}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.flame,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.flame,
                          ),
                        ),
                      )
                    else if (_error != null)
                      _EmptyState(
                        message: t.dispatchLoadFailed,
                        action: t.dispatchRefresh,
                        onAction: _load,
                      )
                    else if (_orders.isEmpty)
                      _EmptyState(
                        message: t.dispatchNoOrders,
                        action: t.dispatchRefresh,
                        onAction: _load,
                      )
                    else
                      for (final order in _orders) ...[
                        _DispatchOrderCard(
                          strings: t,
                          order: order,
                          rider: _rider,
                          busy: _busy,
                          onAdvance: () => _advance(order),
                          onAssign: () => _assignRider(order),
                          onSimulateGps: () => _simulateGps(order),
                        ),
                        const SizedBox(height: 12),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpsBadge extends StatelessWidget {
  const _OpsBadge({required this.label, required this.onLock});

  final String label;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.cashGreen,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.cashGreenDeep,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.cashGreenDeep,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: onLock,
          tooltip: GazScope.of(context).t.dispatchLock,
          icon: const Icon(Icons.lock_outline_rounded, size: 19),
          color: AppColors.inkMuted,
        ),
      ],
    );
  }
}

class _RiderCard extends StatelessWidget {
  const _RiderCard({
    required this.strings,
    required this.rider,
    required this.riders,
    required this.busy,
    required this.onToggleOnline,
    required this.onSelect,
  });

  final GazStrings strings;
  final Rider? rider;
  final List<Rider> riders;
  final bool busy;
  final VoidCallback onToggleOnline;
  final ValueChanged<Rider> onSelect;

  @override
  Widget build(BuildContext context) {
    final assigned = rider;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                child: Text(
                  assigned?.initials ?? '?',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.dispatchRider,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB6BCC5),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      assigned?.name ?? strings.dispatchNoRider,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (assigned != null)
                Text(
                  assigned.bikePlate,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB6BCC5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  assigned == null
                      ? '—'
                      : '${assigned.latitude.toStringAsFixed(4)}, '
                          '${assigned.longitude.toStringAsFixed(4)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (assigned != null)
                GestureDetector(
                  onTap: busy ? null : onToggleOnline,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: assigned.isOnline
                          ? AppColors.cashGreenDeep
                          : Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          assigned.isOnline
                              ? Icons.wifi_tethering_rounded
                              : Icons.wifi_tethering_off_rounded,
                          size: 13,
                          color: AppColors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          assigned.isOnline
                              ? strings.dispatchRiderOnline
                              : strings.dispatchRiderOffline,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (riders.length > 1) ...[
            const SizedBox(height: 12),
            Text(
              strings.dispatchRiders,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB6BCC5),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final option in riders)
                  GestureDetector(
                    onTap: busy ? null : () => onSelect(option),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: option.id == assigned?.id
                            ? AppColors.flame
                            : Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        option.name,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.white,
                        ),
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

class _DispatchOrderCard extends StatelessWidget {
  const _DispatchOrderCard({
    required this.strings,
    required this.order,
    required this.rider,
    required this.busy,
    required this.onAdvance,
    required this.onAssign,
    required this.onSimulateGps,
  });

  final GazStrings strings;
  final Order order;
  final Rider? rider;
  final bool busy;
  final VoidCallback onAdvance;
  final VoidCallback onAssign;
  final VoidCallback onSimulateGps;

  @override
  Widget build(BuildContext context) {
    final next = order.status.next;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.code,
                  style: AppText.cardTitle.copyWith(fontSize: 12.5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.flameSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  strings.statusLabel(order.status),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.flame,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${order.hasGas ? order.itemLabel : strings.extrasOnly} · '
            '${order.zoneName}',
            style: AppText.label.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: 3),
          Text(
            order.landmark,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.label,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(fcfa(order.totalFcfa), style: AppText.price),
              const SizedBox(width: 12),
              if (rider != null)
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Icon(
                        Icons.two_wheeler_rounded,
                        size: 14,
                        color: AppColors.inkMuted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          order.rider?.name ?? strings.dispatchNoRider,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppText.label,
                        ),
                      ),
                    ],
                  ),
                )
              else
                const Spacer(),
            ],
          ),
          const SizedBox(height: 10),
          _MiniProgress(status: order.status),
          const SizedBox(height: 12),
          if (next != null)
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: busy ? null : onAdvance,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  backgroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.arrow_forward_rounded, size: 17),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        strings.dispatchAdvanceTo(strings.stepLabel(next)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (order.rider == null && rider != null) ...[
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: busy ? null : onAssign,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      child: Text(
                        strings.dispatchAssignRider,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onSimulateGps,
                    icon: const Icon(Icons.gps_fixed_rounded, size: 15),
                    label: Text(
                      strings.dispatchSimulateGps,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.flame,
                      side: const BorderSide(color: Color(0xFFFFC7B3)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < OrderStatus.journey.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              height: 4,
              decoration: BoxDecoration(
                color: OrderStatus.journey[i].step <= status.step
                    ? AppColors.flame
                    : AppColors.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.message,
    required this.action,
    required this.onAction,
  });

  final String message;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.inbox_rounded,
            size: 30,
            color: AppColors.inkFaint,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: AppText.label),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onAction,
            child: Text(
              action,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.flame,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
