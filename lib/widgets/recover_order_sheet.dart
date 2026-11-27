import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';

Future<void> showRecoverOrderSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const RecoverOrderSheet(),
  );
}

/// Pulls an order placed on a previous install by matching the short code and
/// the phone stored on it. The server rebinds it to this install.
class RecoverOrderSheet extends StatefulWidget {
  const RecoverOrderSheet({super.key});

  @override
  State<RecoverOrderSheet> createState() => _RecoverOrderSheetState();
}

class _RecoverOrderSheetState extends State<RecoverOrderSheet> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  bool _prefilled = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    _phone.text = GazScope.of(context).paymentPhone;
  }

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final state = GazScope.of(context);
    final t = state.t;
    final rawCode = _code.text.trim().toUpperCase();
    final code =
        rawCode.startsWith('GD-') ? rawCode : 'GD-$rawCode';
    final phone = PaymentPhone.normalize(_phone.text);
    final validCode = RegExp(r'^GD-[0-9A-F]{6}$').hasMatch(code);

    if (!validCode || phone.length != 9) {
      setState(() => _error = t.recoveryInvalid);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final order = await state.recoverOrder(code: code, phone: phone);
      if (!mounted) return;
      if (order == null) {
        setState(() {
          _busy = false;
          _error = t.recoveryNotFound;
        });
        return;
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.orderRecovered(order.code))));
    } catch (error) {
      debugPrint('GazDirect: order recovery failed ($error)');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.recoveryFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(t.recoverOrder, style: AppText.sectionTitle),
                const SizedBox(height: 4),
                Text(t.recoverOrderBody, style: AppText.label),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('recover-order-code'),
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: AppColors.ink,
                  ),
                  decoration: InputDecoration(
                    labelText: t.orderCode,
                    hintText: t.orderCodeHint,
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.canvas,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('recover-order-phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                  decoration: InputDecoration(
                    labelText: t.recoveryPhone,
                    hintText: t.paymentPhoneHint,
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.canvas,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB3261E),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    key: const ValueKey('recover-order-submit'),
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : Text(
                            t.recoverAction,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
