import 'package:flutter/material.dart';

import '../l10n/gaz_strings.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/order_refresh.dart';
import '../utils/payment_phone.dart';
import '../widgets/gaz_top_bar.dart';
import 'tracking_screen.dart';

/// Mobile money feedback: request sent → processing → paid or failed.
///
/// The order row is re-read from [AppState], so the status also settles from a
/// realtime broadcast (or the sandbox timer) without pulling to refresh.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.order});

  final Order order;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool _starting = false;
  bool _startFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted || _starting) return;
    setState(() {
      _starting = true;
      _startFailed = false;
    });
    try {
      await GazScope.of(context).startPayment(widget.order);
    } catch (error) {
      debugPrint('GazDirect: payment start failed ($error)');
      if (!mounted) return;
      setState(() => _startFailed = true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _openTracking(Order order) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => TrackingScreen(order: order)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final order = state.orderById(widget.order.id) ?? widget.order;
    final status = order.paymentStatus;
    final paid = status == PaymentStatus.paid;
    final failed = status == PaymentStatus.failed || _startFailed;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: t.paymentTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  _AmountCard(order: order, strings: t),
                  const SizedBox(height: 18),
                  _StepRail(status: status, strings: t),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: _result(status, t),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    order.hasGas ? order.itemLabel : t.extrasOnly,
                    textAlign: TextAlign.center,
                    style: AppText.label,
                  ),
                ],
              ),
            ),
            _footer(order, t, paid, failed),
          ],
        ),
      ),
    );
  }

  Widget _result(PaymentStatus status, GazStrings t) {
    if (status == PaymentStatus.paid) {
      return _ResultCard(
        key: const ValueKey('payment-paid'),
        icon: Icons.check_circle_rounded,
        color: AppColors.cashGreenDeep,
        background: AppColors.cashGreen,
        title: t.paymentConfirmedTitle,
        body: t.paymentConfirmedBody,
      );
    }
    if (status == PaymentStatus.failed || _startFailed) {
      return _ResultCard(
        key: const ValueKey('payment-failed'),
        icon: Icons.error_rounded,
        color: const Color(0xFFB42318),
        background: const Color(0xFFFDECEA),
        title: t.paymentFailedTitle,
        body: _startFailed ? t.paymentStartFailed : t.paymentFailedBody,
      );
    }
    return _ProgressCard(
      key: const ValueKey('payment-processing'),
      title: status == PaymentStatus.pending
          ? t.paymentRequestSent
          : t.paymentProcessing,
      body: t.paymentApproveHint,
    );
  }

  Widget _footer(Order order, GazStrings t, bool paid, bool failed) {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: SafeArea(
        top: false,
        child: paid
            ? SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: () => _openTracking(order),
                  child: Text(t.continueToTracking),
                ),
              )
            : failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton(
                          onPressed: _starting ? null : _start,
                          child: Text(t.retryPayment),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _openTracking(order),
                        child: Text(t.continueToTracking),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                t.paymentProcessing,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.inkMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // A settlement broadcast can be missed on mobile data:
                      // let the customer pull the real state.
                      TextButton(
                        onPressed: _starting
                            ? null
                            : () => refreshOrdersWithFeedback(context),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.ink,
                        ),
                        child: Text(t.paymentCheckStatus),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.order, required this.strings});

  final Order order;
  final GazStrings strings;

  @override
  Widget build(BuildContext context) {
    final method = order.paymentMethod;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: method.background,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  method.icon,
                  size: 18,
                  color: method == PaymentMethod.cashOnDelivery
                      ? AppColors.cashGreenDeep
                      : method.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.paymentLabel(method),
                  style: AppText.cardTitle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(strings.amountToPay, style: AppText.label),
          const SizedBox(height: 2),
          Text(
            fcfa(order.totalFcfa),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: AppColors.ink,
            ),
          ),
          if (order.customerPhone.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.phone_iphone_rounded,
                  size: 13,
                  color: AppColors.inkMuted,
                ),
                const SizedBox(width: 5),
                Text(
                  PaymentPhone.pretty(order.customerPhone),
                  style: AppText.label,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    super.key,
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF1D99B)),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: Color(0xFF8A5A00),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6B4600),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Color(0xFF8A5A00),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: color),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: color.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRail extends StatelessWidget {
  const _StepRail({required this.status, required this.strings});

  final PaymentStatus status;
  final GazStrings strings;

  int get _index => switch (status) {
        PaymentStatus.pending => 0,
        PaymentStatus.processing || PaymentStatus.failed => 1,
        PaymentStatus.paid => 2,
      };

  @override
  Widget build(BuildContext context) {
    final labels = [
      strings.paymentRequestSent,
      strings.paymentStepProcessing,
      strings.paymentStepPaid,
    ];
    final failed = status == PaymentStatus.failed;

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                height: 3,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i <= _index
                      ? (failed && i == _index
                          ? const Color(0xFFB42318)
                          : AppColors.flame)
                      : AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _index || status == PaymentStatus.paid
                      ? AppColors.cashGreenDeep
                      : i == _index
                          ? (failed
                              ? const Color(0xFFB42318)
                              : AppColors.flame)
                          : AppColors.white,
                  border: Border.all(
                    color: i <= _index ? Colors.transparent : AppColors.line,
                    width: 2,
                  ),
                ),
                child: i < _index || status == PaymentStatus.paid
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: AppColors.white,
                      )
                    : i == _index
                        ? const SizedBox(
                            width: 6,
                            height: 6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                        : null,
              ),
              const SizedBox(height: 5),
              Text(
                labels[i],
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: i == _index ? FontWeight.w800 : FontWeight.w500,
                  color: i <= _index ? AppColors.ink : AppColors.inkFaint,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
