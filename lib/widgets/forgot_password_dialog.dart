import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Asks for the account email and sends the reset link. Pops `true` once the
/// server accepted the request, so the caller can say where to look for it.
class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key, required this.initialEmail});

  final String initialEmail;

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail);

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  static bool _looksLikeEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

  Future<void> _send() async {
    if (_busy) return;
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);
    final email = _email.text.trim();
    if (!_looksLikeEmail(email)) {
      setState(() => _error = t.emailInvalid);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.requestPasswordReset(
        email,
        redirectTo: passwordResetRedirect(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthFailureException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.authError(error.failure);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.errorGeneric;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AuthStrings(GazScope.of(context).language);
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: Text(t.forgotPasswordTitle, style: AppText.cardTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.forgotPasswordBody, style: AppText.label.copyWith(height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('reset-email'),
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _send(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              labelText: t.emailLabel,
              hintText: t.emailHint,
              isDense: true,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              key: const ValueKey('reset-email-error'),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF8C2020),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const ValueKey('reset-send'),
          onPressed: _busy ? null : _send,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.white,
                  ),
                )
              : Text(t.sendResetLink),
        ),
      ],
    );
  }
}
