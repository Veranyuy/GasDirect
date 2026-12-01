import 'package:flutter/material.dart';

import '../l10n/legal_strings.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/payment_phone.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/legal_links.dart';
import '../widgets/slide_to_order.dart';
import 'support_screen.dart';
import 'payment_screen.dart';
import 'tracking_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final TextEditingController _phone = TextEditingController();
  bool _placing = false;
  bool _phoneReady = false;
  String? _phoneError;
  String? _orderError;

  /// Rebuilds the slide control after a rejected attempt so it can be retried.
  int _slideAttempt = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phoneReady) return;
    _phoneReady = true;
    // Pre-fill the wallet number saved at the previous checkout.
    _phone.text = GazScope.of(context).paymentPhone;
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _placeOrder() async {
    if (_placing) return;
    final state = GazScope.of(context);
    final t = state.t;

    // Every order needs a phone number: wallets use the wallet number, cash
    // uses the contact number that order recovery matches on.
    if (state.paymentMethod.isMobileMoney) {
      if (!PaymentPhone.isValid(_phone.text, state.paymentMethod)) {
        setState(() {
          _phoneError = t.paymentPhoneInvalid(state.paymentMethod);
          _slideAttempt++;
        });
        return;
      }
    } else if (_phone.text.trim().isEmpty) {
      setState(() {
        _phoneError = t.contactPhoneRequired;
        _slideAttempt++;
      });
      return;
    } else if (!PaymentPhone.isCameroonNumber(_phone.text)) {
      setState(() {
        _phoneError = t.contactPhoneInvalid;
        _slideAttempt++;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _placing = true;
      _phoneError = null;
      _orderError = null;
    });

    try {
      final Order order = await state.placeOrder();
      if (!mounted) return;
      final route = order.paymentMethod.isMobileMoney
          ? MaterialPageRoute<void>(
              builder: (_) => PaymentScreen(order: order),
            )
          : MaterialPageRoute<void>(
              builder: (_) => TrackingScreen(order: order),
            );
      await Navigator.of(context).push(route);
    } catch (error) {
      debugPrint('GazDirect: order placement failed ($error)');
      // The stock trigger rejects the order when another customer bought the
      // last unit first; say so instead of a generic failure, and re-read the
      // shelf so the cart matches what the depot really has.
      final soldOut =
          error.toString().toLowerCase().contains('insufficient stock');
      if (soldOut) await state.refreshShopItems();
      if (!mounted) return;
      setState(
        () => _orderError = soldOut ? t.checkoutOutOfStock : t.checkoutFailed,
      );
    } finally {
      if (mounted) {
        setState(() {
          _placing = false;
          _slideAttempt++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    // No depot in this city prices the address: block the review instead of
    // billing it with the previous city's delivery zone.
    if (!state.canOrderHere ||
        (!state.accessoriesOnly && state.products.isEmpty)) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GazTopBar(
                title: t.orderReview,
                trailing: IconButton(
                  key: const ValueKey('checkout-support'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SupportScreen(),
                    ),
                  ),
                  tooltip: t.supportLink,
                  icon: const Icon(
                    Icons.support_agent_rounded,
                    size: 21,
                  ),
                  color: AppColors.inkMuted,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: const [_CheckoutUnavailable()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(
              title: t.orderReview,
              trailing: IconButton(
                key: const ValueKey('checkout-support'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SupportScreen(),
                  ),
                ),
                tooltip: t.supportLink,
                icon: const Icon(Icons.support_agent_rounded, size: 21),
                color: AppColors.inkMuted,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _OrderCard(
                    items: [
                      if (!state.accessoriesOnly)
                        _OrderLine(
                          label: t.item,
                          value:
                              '${state.selectedProduct.title} x ${state.quantity}',
                          amount: state.gasSubtotalFcfa,
                        ),
                      for (final line in state.cartLines)
                        _OrderLine(
                          label: t.extrasLabel,
                          value: '${t.accessoryName(line)} ×${line.quantity}',
                          amount: line.totalFcfa,
                        ),
                      _OrderLine(
                        label: t.subtotalLine,
                        amount: state.subtotalFcfa,
                      ),
                      _OrderLine(
                        label: t.deliveryFee,
                        value:
                            '${state.selectedZone.name.split(',').first} ${t.zone}',
                        amount: state.deliveryFeeFcfa,
                      ),
                    ],
                    total: state.totalFcfa,
                    totalLabel: t.total,
                  ),
                  const SizedBox(height: 24),
                  Text(t.paymentMethods, style: AppText.sectionTitle),
                  const SizedBox(height: 3),
                  Text(t.selectPayment, style: AppText.label),
                  const SizedBox(height: 12),
                  for (final method in PaymentMethod.values)
                    if (!method.isMobileMoney || state.mobileMoneyEnabled) ...[
                      _PaymentPill(
                        method: method,
                        label: t.paymentLabel(method),
                        selected: state.paymentMethod == method,
                        onTap: () {
                          state.selectPaymentMethod(method);
                          if (_phoneError != null) {
                            setState(() => _phoneError = null);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (!state.mobileMoneyEnabled)
                    _MobileMoneyComingSoon(
                      title: t.mobileMoneyComingSoon,
                      body: t.mobileMoneyComingSoonBody,
                    ),
                  if (state.paymentMethod.isMobileMoney) ...[
                    const SizedBox(height: 2),
                    _PhoneField(
                      controller: _phone,
                      label: t.paymentPhone,
                      helper: t.paymentPhoneHelper,
                      hint: t.paymentPhoneHint,
                      error: _phoneError,
                      fieldKey: 'payment-phone',
                      onChanged: (value) {
                        state.setPaymentPhone(value);
                        if (_phoneError != null) {
                          setState(() => _phoneError = null);
                        }
                      },
                    ),
                  ] else ...[
                    const SizedBox(height: 2),
                    _PhoneField(
                      controller: _phone,
                      label: t.contactPhone,
                      helper: t.contactPhoneHelper,
                      hint: t.paymentPhoneHint,
                      error: _phoneError,
                      fieldKey: 'contact-phone',
                      onChanged: (value) {
                        state.setPaymentPhone(value);
                        if (_phoneError != null) {
                          setState(() => _phoneError = null);
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 22),
                  // The order itself accepts the marketplace terms and the
                  // cancellation rules, both readable before the slide.
                  LegalConsentLinks(
                    keyPrefix: 'checkout-legal',
                    intro: LegalStrings(state.language).consentCheckout,
                  ),
                ],
              ),
            ),
            Container(
              color: AppColors.white,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.accessoriesOnly)
                      _SwapNotice(
                        title: t.accessoriesOnlyTitle,
                        message: t.accessoriesOnlyNotice,
                      )
                    else
                      _SwapNotice(
                        title: t.swapNoticeTitle,
                        message: t.swapNotice(
                          state.selectedProduct.brand,
                          state.selectedProduct.sizeLabel,
                        ),
                      ),
                    // Placement failures (e.g. the last unit sold out) sit
                    // next to the slide control.
                    if (_orderError != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _orderError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB3261E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SlideToOrder(
                      key: ValueKey('slide-to-order-$_slideAttempt'),
                      label: state.accessoriesOnly
                          ? t.slideToOrderExtras
                          : t.slideToOrder,
                      onCompleted: _placeOrder,
                    ),
                    const SizedBox(height: 6),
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

/// Shown when the selected city has no depot that can deliver the order.
class _CheckoutUnavailable extends StatelessWidget {
  const _CheckoutUnavailable();

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      key: const ValueKey('checkout-unavailable'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.storefront_outlined,
            size: 30,
            color: AppColors.inkMuted,
          ),
          const SizedBox(height: 12),
          Text(
            t.checkoutUnavailableTitle,
            textAlign: TextAlign.center,
            style: AppText.cardTitle,
          ),
          const SizedBox(height: 6),
          Text(
            t.checkoutUnavailableBody,
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _OrderLine {
  const _OrderLine({
    required this.label,
    required this.amount,
    this.value = '',
  });

  final String label;
  final String value;
  final int amount;
}

/// Reassures the customer that the delivery is a same-brand 1-to-1 swap.
class _SwapNotice extends StatelessWidget {
  const _SwapNotice({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.flameSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFC7B3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.swap_horiz_rounded, size: 18, color: AppColors.flame),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.flame,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.items,
    required this.total,
    required this.totalLabel,
  });

  final List<_OrderLine> items;
  final int total;
  final String totalLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.label, style: AppText.label),
                        if (item.value.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.value,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    fcfa(item.amount),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 20, thickness: 1),
          Row(
            children: [
              Expanded(
                child: Text(
                  totalLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                fcfa(total),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentPill extends StatelessWidget {
  const _PaymentPill({
    required this.method,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final PaymentMethod method;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: method.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? (method == PaymentMethod.mtnMomo
                        ? const Color(0xFF121417)
                        : method.border)
                    : Colors.transparent,
                width: selected ? 1.6 : 0,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: method == PaymentMethod.mtnMomo
                        ? const Color(0xFF2B2200)
                        : Colors.white.withValues(alpha: 0.22),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: method.accent,
                    ),
                  ),
                ),
                _SelectionDot(selected: selected, color: method.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Mobile money wallet number, pre-filled when one was saved before.
/// Cash-only launch: keeps the wallets visible as a roadmap item without
/// letting a customer pick a payment path the app will not execute.
class _MobileMoneyComingSoon extends StatelessWidget {
  const _MobileMoneyComingSoon({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lock_clock_outlined,
            size: 18,
            color: AppColors.inkMuted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: AppText.label.copyWith(height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.label,
    required this.helper,
    required this.hint,
    required this.error,
    required this.onChanged,
    this.fieldKey = 'payment-phone',
  });

  final TextEditingController controller;
  final String label;
  final String helper;
  final String hint;
  final String? error;
  final ValueChanged<String> onChanged;
  final String fieldKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: error == null ? AppColors.line : const Color(0xFFE0B4AF),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.cardTitle),
          const SizedBox(height: 2),
          Text(helper, style: AppText.label),
          const SizedBox(height: 8),
          TextField(
            key: ValueKey(fieldKey),
            controller: controller,
            keyboardType: TextInputType.phone,
            onChanged: onChanged,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              hintText: hint,
              errorText: error,
              isDense: true,
              filled: true,
              fillColor: AppColors.canvas,
              prefixIcon: const Icon(
                Icons.phone_iphone_rounded,
                size: 19,
                color: AppColors.inkMuted,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionDot extends StatelessWidget {
  const _SelectionDot({required this.selected, required this.color});

  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.ink : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.ink : color.withValues(alpha: 0.35),
          width: 1.4,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 15, color: AppColors.white)
          : null,
    );
  }
}
