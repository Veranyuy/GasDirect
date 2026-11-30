import 'package:flutter/material.dart';

import '../config/support_config.dart';
import '../models/support_ticket.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/phone_call.dart';
import '../utils/whatsapp.dart';
import '../widgets/gaz_top_bar.dart';

/// Customer-facing support surface: one-tap WhatsApp and a phone call, opening
/// hours, answers for the common order problems, and the customer's own
/// reports. Reached from Profile, Checkout, Order Tracking and Orders.
class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    this.call = callPhone,
    this.openWhatsapp = openWhatsApp,
  });

  /// Injected in widget tests to record the dialled number.
  final PhoneLauncher call;

  /// Injected in widget tests to record the WhatsApp link.
  final WhatsAppLauncher openWhatsapp;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<SupportTicket> _tickets = const [];
  bool _loading = true;
  bool _failed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _loadReports();
  }

  Future<void> _loadReports() async {
    try {
      final tickets = await GazScope.of(context).loadMySupportTickets();
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _loading = false;
        _failed = false;
      });
    } catch (error) {
      if (!mounted) return;
      debugPrint('GazDirect: support reports unavailable ($error)');
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _whatsapp() async {
    final t = GazScope.of(context).t;
    final opened = await widget.openWhatsapp(
      SupportConfig.whatsappUri(message: t.supportWhatsappMessage),
    );
    if (!mounted || opened) return;
    _snack(t.supportWhatsappUnavailable);
  }

  Future<void> _call() async {
    final t = GazScope.of(context).t;
    final result = await widget.call(SupportConfig.phoneNumber);
    if (!mounted) return;
    switch (result) {
      case PhoneCallResult.diallerOpened:
        return;
      case PhoneCallResult.noDialler:
        _snack(t.supportCallNoDialler(SupportConfig.phoneNumber));
      case PhoneCallResult.unavailable:
        _snack(t.supportCallUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;

    return Scaffold(
      key: const ValueKey('support-screen'),
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: t.supportTitle),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.flame,
                onRefresh: _loadReports,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Text(t.supportIntro, style: AppText.label),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _ContactAction(
                            actionKey: 'support-whatsapp',
                            icon: Icons.chat_rounded,
                            title: t.supportWhatsapp,
                            hint: t.supportWhatsappHint,
                            background: const Color(0xFF25D366),
                            foreground: AppColors.white,
                            onTap: _whatsapp,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ContactAction(
                            actionKey: 'support-call',
                            icon: Icons.call_rounded,
                            title: t.supportCall,
                            hint: t.supportCallHint,
                            background: AppColors.ink,
                            foreground: AppColors.white,
                            onTap: _call,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _HoursCard(
                      title: t.supportHoursTitle,
                      hours: t.supportHoursValue,
                      note: t.supportHoursNote,
                    ),
                    const SizedBox(height: 20),
                    Text(t.supportFaqTitle, style: AppText.sectionTitle),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _FaqTile(
                            tileKey: 'support-faq-delayed',
                            title: t.supportFaqDelayedTitle,
                            body: t.supportFaqDelayedBody,
                          ),
                          _FaqTile(
                            tileKey: 'support-faq-wrong',
                            title: t.supportFaqWrongTitle,
                            body: t.supportFaqWrongBody,
                          ),
                          _FaqTile(
                            tileKey: 'support-faq-damaged',
                            title: t.supportFaqDamagedTitle,
                            body: t.supportFaqDamagedBody,
                          ),
                          _FaqTile(
                            tileKey: 'support-faq-cancelled',
                            title: t.supportFaqCancelledTitle,
                            body: t.supportFaqCancelledBody,
                          ),
                          _FaqTile(
                            tileKey: 'support-faq-refund',
                            title: t.supportFaqRefundTitle,
                            body: t.supportFaqRefundBody,
                            last: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.supportReportsTitle,
                            style: AppText.sectionTitle,
                          ),
                        ),
                        if (_failed)
                          TextButton(
                            onPressed: _loadReports,
                            child: Text(t.retry),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.flame,
                            strokeWidth: 2.4,
                          ),
                        ),
                      )
                    else if (_failed)
                      _Note(text: t.supportReportsUnavailable)
                    else if (_tickets.isEmpty)
                      _Note(text: t.supportReportsEmpty)
                    else
                      for (final ticket in _tickets)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ReportTile(ticket: ticket),
                        ),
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

class _ContactAction extends StatelessWidget {
  const _ContactAction({
    required this.actionKey,
    required this.icon,
    required this.title,
    required this.hint,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String actionKey;
  final IconData icon;
  final String title;
  final String hint;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey(actionKey),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: foreground),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: foreground.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoursCard extends StatelessWidget {
  const _HoursCard({
    required this.title,
    required this.hours,
    required this.note,
  });

  final String title;
  final String hours;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.flameSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.schedule_rounded,
              size: 18,
              color: AppColors.flame,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hours,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(note, style: AppText.label.copyWith(height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({
    required this.tileKey,
    required this.title,
    required this.body,
    this.last = false,
  });

  final String tileKey;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: ExpansionTile(
        key: ValueKey(tileKey),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: AppColors.flame,
        collapsedIconColor: AppColors.inkMuted,
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        children: [Text(body, style: AppText.label.copyWith(height: 1.45))],
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.ticket});

  final SupportTicket ticket;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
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

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.supportCategoryLabel(ticket.category),
                  style: AppText.cardTitle,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  t.supportTicketStatusLabel(ticket.status),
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
            '${ticket.orderCode} · $date',
            style: AppText.label.copyWith(fontSize: 11),
          ),
          const SizedBox(height: 6),
          Text(
            ticket.notes,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(color: AppColors.ink, height: 1.35),
          ),
          if (ticket.adminNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.supportTicketAdminNote,
                    style: AppText.label.copyWith(fontSize: 10.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ticket.adminNote,
                    style: AppText.label.copyWith(color: AppColors.ink),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Text(text, style: AppText.label.copyWith(height: 1.4)),
    );
  }
}
