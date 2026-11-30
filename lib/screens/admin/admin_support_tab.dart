import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../l10n/gaz_strings.dart';
import '../../models/support_ticket.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';

/// Customer order reports. Admins read every ticket and move it through
/// `open → in_review → resolved`; the customer sees the reply in Support.
class AdminSupportTab extends StatefulWidget {
  const AdminSupportTab({super.key});

  @override
  State<AdminSupportTab> createState() => _AdminSupportTabState();
}

class _AdminSupportTabState extends State<AdminSupportTab> {
  List<SupportTicket> _tickets = const [];
  bool _loading = true;
  bool _started = false;
  String? _error;
  String? _busyId;

  /// `all`, `open` or `resolved`.
  String _filter = 'open';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final gateway = GazScope.of(context).support;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tickets = await gateway.allTickets();
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: support queue unavailable ($error)');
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

  List<SupportTicket> get _visible => switch (_filter) {
    'open' => [
      for (final ticket in _tickets)
        if (!ticket.status.isResolved) ticket,
    ],
    'resolved' => [
      for (final ticket in _tickets)
        if (ticket.status.isResolved) ticket,
    ],
    _ => _tickets,
  };

  Future<void> _update(
    SupportTicket ticket,
    SupportTicketStatus status, {
    String? note,
  }) async {
    if (_busyId != null) return;
    final s = AdminStrings(GazScope.of(context).language);
    setState(() => _busyId = ticket.id);
    try {
      final updated = await GazScope.of(context).support
          .updateStatus(ticket.id, status, note: note);
      if (!mounted) return;
      final next = List.of(_tickets);
      final index = next.indexWhere((row) => row.id == ticket.id);
      if (index >= 0) next[index] = updated;
      setState(() {
        _tickets = next;
        _busyId = null;
      });
      _snack(s.supportUpdated);
    } catch (error) {
      debugPrint('GazDirect: support update failed ($error)');
      if (!mounted) return;
      setState(() => _busyId = null);
      _snack(s.supportUpdateFailed);
    }
  }

  Future<void> _resolve(SupportTicket ticket) async {
    final s = AdminStrings(GazScope.of(context).language);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ResolveDialog(strings: s),
    );
    if (note == null || !mounted) return;
    await _update(
      ticket,
      SupportTicketStatus.resolved,
      note: note.isEmpty ? null : note,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);
    final g = GazStrings(state.language);
    final visible = _visible;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        AdminSectionHeader(
          title: s.supportTitle,
          trailing: IconButton(
            key: const ValueKey('admin-support-refresh'),
            onPressed: _loading ? null : _load,
            tooltip: s.refresh,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            color: AppColors.inkMuted,
          ),
        ),
        Text(s.supportIntro, style: AppText.label),
        const SizedBox(height: 10),
        Row(
          children: [
            _FilterChip(
              chipKey: 'admin-support-filter-open',
              label: s.supportFilterOpen,
              selected: _filter == 'open',
              onTap: () => setState(() => _filter = 'open'),
            ),
            const SizedBox(width: 8),
            _FilterChip(
              chipKey: 'admin-support-filter-all',
              label: s.supportFilterAll,
              selected: _filter == 'all',
              onTap: () => setState(() => _filter = 'all'),
            ),
            const SizedBox(width: 8),
            _FilterChip(
              chipKey: 'admin-support-filter-resolved',
              label: s.supportFilterResolved,
              selected: _filter == 'resolved',
              onTap: () => setState(() => _filter = 'resolved'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_loading)
          const AdminLoading()
        else if (_error != null)
          AdminErrorView(
            message: s.supportQueueFailed,
            retryLabel: s.retry,
            onRetry: _load,
          )
        else if (visible.isEmpty)
          AdminCard(child: Text(s.supportEmpty, style: AppText.label))
        else
          for (final ticket in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TicketCard(
                ticket: ticket,
                categoryLabel: g.supportCategoryLabel(ticket.category),
                statusLabel: g.supportTicketStatusLabel(ticket.status),
                strings: s,
                busy: _busyId == ticket.id,
                onReview: ticket.status == SupportTicketStatus.open
                    ? () => _update(ticket, SupportTicketStatus.inReview)
                    : null,
                onResolve: ticket.status.isResolved
                    ? null
                    : () => _resolve(ticket),
                onReopen: ticket.status.isResolved
                    ? () => _update(ticket, SupportTicketStatus.inReview)
                    : null,
              ),
            ),
      ],
    );
  }
}

/// Resolution note dialog. Owns its controller so the text field can finish
/// its closing animation safely.
class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog({required this.strings});

  final AdminStrings strings;

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: Text(s.supportResolveTitle, style: AppText.cardTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.supportResolveBody, style: AppText.label),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('support-resolve-note'),
            controller: _note,
            minLines: 2,
            maxLines: 4,
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
            decoration: InputDecoration(
              hintText: s.supportNoteHint,
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            s.cancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('support-resolve-confirm'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: Text(s.supportResolve),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String chipKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      key: ValueKey(chipKey),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      backgroundColor: AppColors.white,
      selectedColor: AppColors.ink,
      side: const BorderSide(color: AppColors.line),
      labelStyle: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: selected ? AppColors.white : AppColors.ink,
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({
    required this.ticket,
    required this.categoryLabel,
    required this.statusLabel,
    required this.strings,
    required this.busy,
    this.onReview,
    this.onResolve,
    this.onReopen,
  });

  final SupportTicket ticket;
  final String categoryLabel;
  final String statusLabel;
  final AdminStrings strings;
  final bool busy;
  final VoidCallback? onReview;
  final VoidCallback? onResolve;
  final VoidCallback? onReopen;

  @override
  Widget build(BuildContext context) {
    final created = ticket.createdAt;
    final date =
        '${created.day.toString().padLeft(2, '0')}/'
        '${created.month.toString().padLeft(2, '0')}/${created.year}';
    final (ink, tint) = switch (ticket.status) {
      SupportTicketStatus.open => (AppColors.flame, AppColors.flameSoft),
      SupportTicketStatus.inReview => (
        const Color(0xFF9A6A00),
        const Color(0xFFFFF4D6),
      ),
      SupportTicketStatus.resolved => (
        AppColors.cashGreenDeep,
        AppColors.cashGreen,
      ),
    };

    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(categoryLabel, style: AppText.cardTitle)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${strings.supportOrder} ${ticket.orderCode} · $date',
            style: AppText.label.copyWith(fontSize: 11),
          ),
          const SizedBox(height: 6),
          Text(
            '${strings.supportCustomer}: '
            '${ticket.customerName.isEmpty ? '—' : ticket.customerName}'
            '${ticket.customerPhone.isEmpty ? '' : ' · ${ticket.customerPhone}'}',
            style: AppText.label.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: 2),
          Text(
            '${strings.supportDepot}: '
            '${ticket.depotName.isEmpty ? strings.supportNoDepot : ticket.depotName}',
            style: AppText.label.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              ticket.notes,
              style: AppText.label.copyWith(color: AppColors.ink, height: 1.4),
            ),
          ),
          if (ticket.adminNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${strings.supportCustomer} → ${ticket.adminNote}',
              style: AppText.label.copyWith(fontSize: 11),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onReopen != null)
                TextButton(
                  key: ValueKey('support-reopen-${ticket.id}'),
                  onPressed: busy ? null : onReopen,
                  child: Text(strings.supportReopen),
                ),
              if (onReview != null)
                TextButton(
                  key: ValueKey('support-review-${ticket.id}'),
                  onPressed: busy ? null : onReview,
                  child: Text(strings.supportStartReview),
                ),
              if (onResolve != null)
                FilledButton(
                  key: ValueKey('support-resolve-${ticket.id}'),
                  onPressed: busy ? null : onResolve,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.cashGreenDeep,
                  ),
                  child: Text(strings.supportResolve),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
